"""Build the Playwright - Magelight Edition installer zip from mod/ (the single source of truth).

    python tools/pack.py           check mod/, then write dist/Playwright-Magelight-Edition-<base version>-FOMOD.zip
    python tools/pack.py --check   check only

mod/ is the FOMOD tree: fomod/ (installer config), core/, modules/<option>/, extras/ and examples/. The zip
also carries the DLL's C++ source under source/plugin/ (GPL-3.0). Checks: every file, folder and image the
installer references exists (folders non-empty), no two options install the same file, every JSON file
parses, and the DLL in mod/ matches a fresh build in plugin/build/ when one exists. Zip entries always use
forward slashes; FOMOD installers read backslash entries as flat file names.
"""
import hashlib, json, os, sys, zipfile
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MOD = os.path.join(ROOT, 'mod')
PLUGIN = os.path.join(ROOT, 'plugin')
DIST = os.path.join(ROOT, 'dist')
SOURCE_FILES = ['src/main.cpp', 'src/MagelightHost.h', 'src/OldPrompts.h', 'src/MagelightUI_API.h', 'src/MagelightUI_API.LICENSE.txt',
                'src/pch.h', 'xmake.lua', 'xmake-requires.lock', 'BUILD.md', 'BUILD-MAGELIGHT.md', 'SNPlaywright.ini']
SKIP = {'meta.ini', 'Thumbs.db', 'desktop.ini', '.DS_Store'}


def sha(p):
    return hashlib.sha256(open(p, 'rb').read()).hexdigest()


def check():
    problems = []
    cfg = ET.parse(os.path.join(MOD, 'fomod', 'ModuleConfig.xml')).getroot()
    info = ET.parse(os.path.join(MOD, 'fomod', 'info.xml')).getroot()
    version = (info.findtext('Version') or '').strip()
    if not version:
        problems.append('fomod/info.xml has no <Version>')
    refs = []
    for el in cfg.iter():
        tag = el.tag.split('}')[-1]
        if tag in ('file', 'folder'):
            refs.append((tag, el.get('source')))
        elif tag in ('moduleImage', 'image'):
            refs.append(('file', el.get('path')))
    installs = {}
    for kind, src in refs:
        p = os.path.join(MOD, *src.replace('\\', '/').split('/'))
        if kind == 'file':
            if not os.path.isfile(p):
                problems.append('missing file: ' + src)
            continue
        if not os.path.isdir(p) or not any(fs for _, _, fs in os.walk(p)):
            problems.append('missing or empty folder: ' + src)
            continue
        for d, _, fs in os.walk(p):
            for f in fs:
                rel = os.path.relpath(os.path.join(d, f), p).replace('\\', '/').lower()
                if rel in installs and installs[rel] != src:
                    problems.append('two options install %s (%s, %s)' % (rel, installs[rel], src))
                installs[rel] = src
    for d, _, fs in os.walk(MOD):
        for f in fs:
            if f.endswith('.json'):
                try:
                    json.load(open(os.path.join(d, f), encoding='utf-8'))
                except Exception as e:
                    problems.append('bad JSON %s: %s' % (os.path.relpath(os.path.join(d, f), MOD), e))
    built = os.path.join(PLUGIN, 'build', 'windows', 'x64', 'release', 'SNPlaywright.dll')
    shipped = os.path.join(MOD, 'core', 'SKSE', 'Plugins', 'SNPlaywright.dll')
    if os.path.isfile(built) and os.path.isfile(shipped) and sha(built) != sha(shipped):
        problems.append('mod/core DLL differs from plugin/build - copy the fresh build into mod/ first')
    for f in SOURCE_FILES:
        if not os.path.isfile(os.path.join(PLUGIN, f)):
            problems.append('missing source file plugin/' + f)
    if not os.path.isfile(os.path.join(ROOT, 'LICENSE')):
        problems.append('missing LICENSE (the GPL-3.0 text) at the repo root')
    return version, len(installs), problems


def pack(version):
    os.makedirs(DIST, exist_ok=True)
    out = os.path.join(DIST, 'Playwright-Magelight-Edition-%s-FOMOD.zip' % version.split('-')[0])   # e.g. ...-0.14.0-FOMOD.zip; no spaces (GitHub turns them into dots)
    if os.path.exists(out):
        os.remove(out)
    n = 0
    with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for d, _, fs in os.walk(MOD):
            for f in sorted(fs):
                if f in SKIP or f.endswith(('.swp', '~')):
                    continue
                p = os.path.join(d, f)
                z.write(p, os.path.relpath(p, MOD).replace('\\', '/'))
                n += 1
        for f in SOURCE_FILES:
            z.write(os.path.join(PLUGIN, f), 'source/plugin/' + f)
            n += 1
        z.write(os.path.join(ROOT, 'LICENSE'), 'LICENSE.txt')   # GPL-3.0 text: the DLL links CommonLibSSE NG
        n += 1
    with zipfile.ZipFile(out) as z:
        names = z.namelist()
        assert 'fomod/ModuleConfig.xml' in names and 'fomod/info.xml' in names, 'fomod/ missing at the zip root'
        assert 'LICENSE.txt' in names, 'LICENSE.txt missing at the zip root'
        assert not any('\\' in x for x in names), 'backslash entry names'
        assert z.testzip() is None, 'corrupt entry'
    return out, n


def main():
    version, count, problems = check()
    if problems:
        print('CHECK FAILED:')
        for p in problems:
            print('  -', p)
        sys.exit(1)
    print('mod/ OK: version %s, %d installable files, no overlaps' % (version, count))
    if '--check' in sys.argv[1:]:
        return
    out, n = pack(version)
    print('built %s (%d files, %d KB)' % (out, n, os.path.getsize(out) // 1024))


if __name__ == '__main__':
    main()
