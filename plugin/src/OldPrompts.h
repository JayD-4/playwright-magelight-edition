#pragma once
// =============================================================================
// OldPrompts.h -- find leftover prompt copies from the original Playwright 0.14.0 "Full" install.
//
// That option replaced ten of SkyrimNet's prompts with copies of how they looked in August 2026
// (loose files under SKSE/Plugins/SkyrimNet/prompts/). SkyrimNet 1.4 no longer reads that folder, but its
// "Plugins > Import Old Content" button copies old files into the player's own layer (overlay/), where they
// replace SkyrimNet's current prompts and can break memories and dialogue. This edition needs none of them.
//
// A file counts as a leftover only when it is an unedited copy: its fingerprint (FNV-1a 64 of the text with
// no BOM, LF line ends, trailing spaces cut) equals the original's, or, for event_history, it still calls the
// original's pw_deaf_start hook. A prompt a player edited, or one another plugin ships, never matches.
// The fingerprints come from levchimik's Playwright 0.14.0 (commit d78f3ea).
//
// Magelight Edition 0.14.3.
// =============================================================================

#include <array>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>

namespace PWOldPrompts
{
    struct Known
    {
        const char*   path;   // under <layer>/prompts/, without ".prompt"
        std::uint64_t hash;
    };

    inline constexpr std::array<Known, 10> kKnown{ {
        { "components/context/scene_context", 0x4EDFF2522118789EULL },
        { "components/event_history", 0x4FB6D4136357645BULL },
        { "dialogue_response", 0xD9C06DB22228A95DULL },
        { "gamemaster_action_selector", 0x61552947B9A8130DULL },
        { "player_thoughts", 0x824F76C4E82D0CC2ULL },
        { "submodules/system_head/0010_instructions", 0xD64D3389B85D9077ULL },
        { "submodules/system_head/0100_actor_bios", 0x1A955689998C4C81ULL },
        { "submodules/system_head/0200_scene_context", 0x9D41204EBA18CBB3ULL },
        { "target_selectors/dialogue_speaker_selector", 0x9E47EF90BB4C960CULL },
        { "target_selectors/player_dialogue_target_selector", 0xDE7C673AAEA9DD27ULL },
    } };

    // No BOM, CRLF and CR become LF, trailing spaces and tabs cut from every line, trailing blank space cut.
    inline std::string Normalize(const std::string& a_in)
    {
        std::size_t i = 0;
        if (a_in.size() >= 3 && static_cast<unsigned char>(a_in[0]) == 0xEF &&
            static_cast<unsigned char>(a_in[1]) == 0xBB && static_cast<unsigned char>(a_in[2]) == 0xBF) {
            i = 3;
        }
        std::string out;
        out.reserve(a_in.size());
        std::string line;
        const auto endLine = [&](bool a_newline) {
            const auto e = line.find_last_not_of(" \t");
            out.append(line, 0, e == std::string::npos ? 0 : e + 1);
            if (a_newline) {
                out += '\n';
            }
            line.clear();
        };
        for (; i < a_in.size(); ++i) {
            const char c = a_in[i];
            if (c == '\r') {
                if (i + 1 < a_in.size() && a_in[i + 1] == '\n') {
                    ++i;
                }
                endLine(true);
            } else if (c == '\n') {
                endLine(true);
            } else {
                line += c;
            }
        }
        endLine(false);
        const auto e = out.find_last_not_of(" \t\r\n");
        out.resize(e == std::string::npos ? 0 : e + 1);
        return out;
    }

    inline std::uint64_t Fnv1a64(const std::string& a_s)
    {
        std::uint64_t h = 1469598103934665603ULL;
        for (const unsigned char c : a_s) {
            h ^= c;
            h *= 1099511628211ULL;
        }
        return h;
    }

    inline bool IsLeftover(const Known& a_known, const std::string& a_content)
    {
        if (std::string(a_known.path) == "components/event_history" &&
            a_content.find("pw_deaf_start") != std::string::npos) {
            return true;
        }
        return Fnv1a64(Normalize(a_content)) == a_known.hash;
    }

    // Every leftover under a_root (Data/SKSE/Plugins/SkyrimNet): the player's own layer (overlay/), and any
    // library/ or external/ layer except SkyrimNet's base. Returns "<layer>/prompts/<path>.prompt" paths.
    inline std::vector<std::string> Find(const std::filesystem::path& a_root)
    {
        namespace fs = std::filesystem;
        std::error_code ec;
        std::vector<std::pair<fs::path, std::string>> layers;   // folder, display name
        if (fs::is_directory(a_root / "overlay", ec)) {
            layers.emplace_back(a_root / "overlay", "overlay");
        }
        for (const char* group : { "library", "external" }) {
            const fs::path dir = a_root / group;
            if (!fs::is_directory(dir, ec)) {
                continue;
            }
            for (const auto& entry : fs::directory_iterator(dir, ec)) {
                if (!entry.is_directory(ec)) {
                    continue;
                }
                const std::string name = entry.path().filename().string();
                if (name != "skyrimnet.base") {
                    layers.emplace_back(entry.path(), std::string(group) + "/" + name);
                }
            }
        }
        std::vector<std::string> hits;
        for (const auto& [folder, display] : layers) {
            for (const auto& known : kKnown) {
                const std::string rel = std::string(known.path) + ".prompt";
                const fs::path file = folder / "prompts" / fs::path(rel);
                if (!fs::is_regular_file(file, ec)) {
                    continue;
                }
                std::ifstream f(file, std::ios::binary);
                if (!f) {
                    continue;
                }
                const std::string content((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
                if (IsLeftover(known, content)) {
                    hits.push_back(display + "/prompts/" + rel);
                }
            }
        }
        return hits;
    }
}
