#pragma once
// =============================================================================
// MagelightHost.h -- Playwright's UI host on Magelight UI (replaces PrismaUI).
//
// The Playwright DLL was written against PrismaUI's IVPrismaUI1. This adapter
// keeps the same small surface the DLL uses (CreateView, IsValid, InteropCall,
// RegisterJSListener, Focus, Unfocus, HasFocus) and maps it onto Magelight's
// C ABI (MagelightUI_API.h, MagelightApi4), so the rest of main.cpp keeps its
// logic unchanged.
//
// Behavioural differences handled here:
//  * Focus/Unfocus -> RequestUIMode/ReleaseUIMode. Magelight applies a changed
//    pause flag in place when the view already holds UI mode, so no
//    Unfocus->Focus cycle is needed to change pause.
//  * UI mode can end without Playwright asking (the host's toggle key, a load
//    boundary, another mod, a refused request). The DLL must then collapse the
//    panel, so such exits are reported through the "closed by host" callback.
//    An exit that follows our own Unfocus (look mode, FireUnfocused, close) is
//    not reported.
//  * Escape: Magelight leaves UI mode on Escape by default. Playwright's panel
//    never closes on Escape (it only leaves the text box), so the view captures
//    Escape and the page/DLL handle it.
//
// Magelight port, 2026-12. Magelight UI (c) Severause, MIT.
// =============================================================================

#include "MagelightUI_API.h"

#include <atomic>
#include <string>

namespace PWHost
{
    using View = MAGELIGHT_API::ViewId;
    using JsCb = MAGELIGHT_API::JsListenerFn;      // void(*)(const char*), same shape as PrismaUI's
    using ReadyCb = void (*)(View);                // DOM ready (first load or a reload): game thread
    using ClosedCb = void (*)();                   // UI mode left the view without Playwright asking: game thread

    class Host
    {
    public:
        // Resolve Magelight and register the mod. False when Magelight is absent or too old.
        bool Init(const char* a_modId, const char* a_displayName)
        {
            m_api = MAGELIGHT_API::RequestApi4();
            if (!m_api) {
                return false;
            }
            MAGELIGHT_API::ModDesc d{};
            d.size = sizeof(d);
            d.modId = a_modId;
            d.displayName = a_displayName;
            d.modVersion = MAGELIGHT_API::PackVersion(0, 14, 0);
            d.minHostVersion = MAGELIGHT_API::PackVersion(1, 10, 0);   // GetUIModeView, uiModeView capability
            d.callbackThread = MAGELIGHT_API::CallbackThread::GameThread;
            d.onEvent = &Host::OnEvent;
            d.onLog = &Host::OnLog;
            d.user = this;
            d.sessionName = nullptr;   // own persistent storage jar (localStorage for the panel's settings)
            if (m_api->RegisterMod(&d, &m_mod) != MAGELIGHT_API::Result::Ok || !m_mod) {
                m_api = nullptr;
                return false;
            }
            return true;
        }

        std::uint32_t HostVersion() const { return m_api ? m_api->hostVersionNumber : 0; }
        const char*   HostVersionString() const { return (m_api && m_api->hostVersion) ? m_api->hostVersion : "?"; }
        std::string   LastError() const
        {
            const char* e = (m_api && m_mod) ? m_api->GetLastErrorMessage(m_mod) : nullptr;
            return e ? e : "";
        }

        // A fullscreen panel-layer view. Shown while the panel is open, or while the collapsed page still
        // draws something (the Director Mode dot, a kept-open log); hidden otherwise (see Show).
        View CreateView(const char* a_absHtmlPath, ReadyCb a_onReady)
        {
            if (!m_api) {
                return 0;
            }
            m_onReady = a_onReady;
            MAGELIGHT_API::ViewDesc v{};
            v.size = sizeof(v);
            v.name = "panel";
            v.htmlPath = a_absHtmlPath;
            v.anchor = MAGELIGHT_API::Anchor::TopLeft;
            v.fullscreen = true;
            v.clickThrough = false;
            v.startVisible = true;
            v.layer = MAGELIGHT_API::Layer::Panel;
            v.uiScale = 0.0f;
            v.onDomReady = nullptr;   // DOM ready arrives as an event on the game thread (OnEvent)
            View out = 0;
            if (m_api->CreateViewEx(m_mod, &v, &out) != MAGELIGHT_API::Result::Ok) {
                return 0;
            }
            m_view = out;
            return out;
        }

        bool IsValid(View a_view) const { return m_api && a_view && m_api->IsViewValid(a_view); }

        // Show or hide the view. While any view that takes input is shown, Magelight keeps its carrier
        // menu 'MagelightOverlay' open, and mods that pause on unknown menus (QuickLoot IE: "LootMenu
        // disabled because a blocking menu is open") stop working. So the panel is hidden while it is
        // collapsed with nothing to draw. A hidden, loaded page keeps running and still takes calls.
        void Show(View a_view, bool a_show) const
        {
            if (m_api && a_view) {
                m_api->ShowView(a_view, a_show);
            }
        }

        void InteropCall(View a_view, const char* a_fn, const char* a_arg) const
        {
            if (m_api && a_view) {
                m_api->InteropCall(a_view, a_fn, a_arg ? a_arg : "");
            }
        }

        void RegisterJSListener(View a_view, const char* a_name, JsCb a_cb) const
        {
            if (m_api && a_view) {
                m_api->RegisterJSListener(a_view, a_name, a_cb);
            }
        }

        // True while this view holds UI mode (cursor up, keyboard to the page).
        bool HasFocus(View a_view) const
        {
            if (!m_api || !a_view) {
                return false;
            }
            return m_api->GetUIModeView() == a_view;
        }

        // Take UI mode (or re-apply the pause flag in place when the view already holds it).
        bool Focus(View a_view, bool a_pause)
        {
            if (!m_api || !a_view) {
                return false;
            }
            m_wantMode.store(true);
            std::uint32_t flags = a_pause ? MAGELIGHT_API::kUIModeFlagPause : MAGELIGHT_API::kUIModeFlagNone;
            if (m_api->hostVersionNumber >= MAGELIGHT_API::PackVersion(1, 1, 0)) {
                flags |= MAGELIGHT_API::kUIModeFlagReclaim;   // a release of ours still pending: keep the mode
            }
            const auto r = m_api->RequestUIMode(a_view, flags);
            if (r != MAGELIGHT_API::Result::Ok) {
                m_wantMode.store(false);
                return false;
            }
            return true;
        }

        // Give UI mode back. The exit event that follows is ours, so it is not reported as a close.
        void Unfocus(View)
        {
            if (!m_api || !m_mod) {
                return;
            }
            m_wantMode.store(false);
            m_api->ReleaseUIMode(m_mod);
        }

        // The page is a fullscreen transparent overlay whose html/body are pointer-events:none, with the panel,
        // the dot and the windows as pointer-events:auto islands (PrismaUI honoured that by itself). Magelight
        // gives a view the pointer over its whole rectangle unless asked to hit-test the content, which would
        // block every other mod's page below it (SkyrimNet's F12 wheel). Host 1.9.2+.
        bool SetContentHitTest(View a_view) const
        {
            if (!m_api || !a_view || m_api->hostVersionNumber < MAGELIGHT_API::PackVersion(1, 9, 2) ||
                m_api->QueryCapability("hitTest") != 1) {
                return false;
            }
            return m_api->SetViewHitTest(a_view, MAGELIGHT_API::kHitTestContent) == MAGELIGHT_API::Result::Ok;
        }

        void SetEscapeCapture(View a_view, bool a_on) const
        {
            if (m_api && a_view && m_api->hostVersionNumber >= MAGELIGHT_API::PackVersion(0, 28, 0)) {
                m_api->SetEscapeCapture(a_view, a_on);
            }
        }

        // A card in Magelight's mod list (PageUp with no page open, host 1.11.0+).
        bool ListInLauncher(View a_view, const char* a_title, MAGELIGHT_API::LauncherOpenFn a_open)
        {
            if (!m_api || !a_view || m_api->hostVersionNumber < MAGELIGHT_API::PackVersion(1, 11, 0)) {
                return false;
            }
            MAGELIGHT_API::LauncherEntryDesc e{};
            e.size = sizeof(e);
            e.flags = 0;
            e.title = a_title;
            e.iconPath = nullptr;
            e.open = a_open;
            e.user = this;
            return m_api->SetViewLauncherEntry(a_view, &e) == MAGELIGHT_API::Result::Ok;
        }

        void SetClosedCallback(ClosedCb a_cb) { m_onClosed = a_cb; }

    private:
        static void OnLog(int a_level, const char* a_msg, void*)
        {
            if (!a_msg) {
                return;
            }
            if (a_level >= 2) {
                SKSE::log::error("[Magelight] {}", a_msg);
            } else if (a_level == 1) {
                SKSE::log::warn("[Magelight] {}", a_msg);
            } else {
                SKSE::log::info("[Magelight] {}", a_msg);
            }
        }

        static void OnEvent(const MAGELIGHT_API::EventData* a_ev, void* a_user)
        {
            auto* self = static_cast<Host*>(a_user);
            if (!self || !a_ev) {
                return;
            }
            using MAGELIGHT_API::Event;
            switch (a_ev->type) {
            case Event::ViewDomReady:
            case Event::ViewReloaded:
                if (a_ev->view == self->m_view && self->m_onReady) {
                    self->m_onReady(a_ev->view);
                }
                break;
            case Event::ViewLoadFailed:
                SKSE::log::error("Magelight: the Playwright page failed to load: {}", a_ev->detail ? a_ev->detail : "");
                break;
            case Event::UIModeExited:
            case Event::UIModeRefused:
                // Left (or never got) UI mode while Playwright still wanted it: the host closed it.
                if (self->m_wantMode.exchange(false) && self->m_onClosed) {
                    if (a_ev->type == Event::UIModeRefused) {
                        SKSE::log::warn("Magelight refused UI mode: {}", a_ev->detail ? a_ev->detail : "");
                    }
                    self->m_onClosed();
                }
                break;
            case Event::FocusDenied:
                SKSE::log::info("Magelight: another mod ({}) asked for UI mode while Playwright holds it",
                                a_ev->detail ? a_ev->detail : "");
                break;
            case Event::ConsoleMessage:
                if (a_ev->x >= 1 && a_ev->detail) {   // page warnings + errors into SNPlaywright.log
                    SKSE::log::warn("Playwright page (line {}): {}", a_ev->y, a_ev->detail);
                }
                break;
            case Event::RenderDead:
                SKSE::log::error("Magelight disabled its overlay for this session; the Playwright panel is unavailable");
                break;
            default:
                break;
            }
        }

        const MAGELIGHT_API::MagelightApi4* m_api = nullptr;
        MAGELIGHT_API::ModId                m_mod = 0;
        View                                m_view = 0;
        ReadyCb                             m_onReady = nullptr;
        ClosedCb                            m_onClosed = nullptr;
        std::atomic<bool>                   m_wantMode{ false };
    };
}
