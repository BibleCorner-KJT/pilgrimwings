#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""Fills the public branch "releases" from the finished, signed installers.

release.py <folder with the installers and version.json> <empty output folder> [the branch as it is now]

The names stay the same for every version, so links never break. The format of
latest.json is that of KJT Finance. Stops without writing latest.json when a
file is missing or is not the one the app's own update list names.
"""
import hashlib, json, os, pathlib, shutil, sys

root = pathlib.Path(__file__).resolve().parent.parent
src, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
repo = os.environ.get('GITHUB_REPOSITORY', 'BibleCorner-KJT/pilgrimwings')
base = f'https://raw.githubusercontent.com/{repo}/releases/'
info = json.loads((src / 'version.json').read_text())
v = info['version']
notes = (root / 'release-notes.txt').read_text().strip()
out.mkdir(parents=True, exist_ok=True)


def put(have, name):
    shutil.copyfile(src / have, out / name)
    return {'url': base + name, 'sha256': hashlib.sha256((out / name).read_bytes()).hexdigest()}


# Every file has the name of the app. The same files stay under their first
# names too, because older versions and links use those.
files = {}
for have, kind, end in ((f'safe-travels-{v}.apk', 'android', 'apk'), (f'safe-travels-{v}-linux.flatpak', 'linux', 'flatpak'),
                        (f'safe-travels-{v}-linux-arm.flatpak', 'linux-arm', 'flatpak')):
    put(have, f'safe-travels-{kind}.{end}')
    files[kind] = put(have, f'KJT-PilgrimWings-{kind}.{end}')
apk, pc, arm = files['android'], files['linux'], files['linux-arm']
if apk['sha256'] != info['sha256']:
    sys.exit('The APK is not the one in version.json')
shutil.copyfile(root / 'flatpak/icon-512.png', out / 'icon.png')
latest = {
    'icon': base + 'icon.png',
    'android': {'version': v, **apk, 'notes': notes},
    'linux': {
        'version': v,
        'page': f'https://github.com/{repo}/tree/releases',
        'notes': notes, 'x86_64': pc, 'aarch64': arm,
    },
}
# The apps for the Mac and for Windows. When one could not be built this time, the one from before stays.
before = pathlib.Path(sys.argv[3]) if len(sys.argv) > 3 else None
for kind, end in (('mac', 'dmg'), ('windows', 'exe')):
    have, name = f'pilgrimwings-{kind}-{v}.{end}', f'KJT-PilgrimWings-{kind}.{end}'
    if (src / have).exists():
        latest[kind] = {'version': v, **put(have, name), 'notes': notes}
    elif before and (before / name).exists():
        old = json.loads((before / 'latest.json').read_text()).get(kind)
        if old and old['sha256'] == hashlib.sha256((before / name).read_bytes()).hexdigest():
            shutil.copyfile(before / name, out / name)
            latest[kind] = old
(out / 'latest.json').write_text(json.dumps(latest, indent=2, ensure_ascii=False) + '\n')
print(json.dumps(latest, indent=2))
