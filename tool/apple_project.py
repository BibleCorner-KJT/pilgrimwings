# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""Tells the iPhone and the Mac project of our own files, what the app may do, and why it asks for something."""
import hashlib, plistlib, re


def key(x):
    return hashlib.sha1(x.encode()).hexdigest()[:24].upper()


def add(project, files, first, sheet):
    """Puts [files] into the project, in the same lists as its own [first] file and its [sheet]."""
    s = open(project).read()

    def after(mark, text):
        nonlocal s
        assert len(re.findall(mark, s)) == 1, mark
        s = re.sub(mark, lambda m: m.group(0) + text, s)

    for f in files:
        code = f.endswith('.swift')
        kind, where = ('sourcecode.swift', 'Sources') if code else ('text.xml', 'Resources')
        ref, use = key('ref ' + f), key('use ' + f)
        after(r'/\* Begin PBXFileReference section \*/\n', f'\t\t{ref} /* {f} */ = {{isa = PBXFileReference; lastKnownFileType = {kind}; path = "Runner/{f}"; sourceTree = SOURCE_ROOT; }};\n')
        after(r'/\* Begin PBXBuildFile section \*/\n', f'\t\t{use} /* {f} in {where} */ = {{isa = PBXBuildFile; fileRef = {ref} /* {f} */; }};\n')
        after(r'/\* Runner \*/ = \{\s*isa = PBXGroup;\s*children = \(\n', f'\t\t\t\t{ref} /* {f} */,\n')
        after(r'[0-9A-F]{24} /\* ' + re.escape(first if code else sheet) + ' in ' + where + r' \*/,\n', f'\t\t\t\t{use} /* {f} in {where} */,\n')
    open(project, 'w').write(s)


BOTH = ['Sounds.swift', 'Words.swift', 'PrivacyInfo.xcprivacy']
add('ios/Runner.xcodeproj/project.pbxproj', ['Native.swift', 'Locked.swift', 'Bell.swift', 'Place.swift', 'Sky.swift'] + BOTH, 'AppDelegate.swift', 'Main.storyboard')
add('macos/Runner.xcodeproj/project.pbxproj', BOTH, 'MainFlutterWindow.swift', 'MainMenu.xib')

I = 'ios/Runner/Info.plist'
p = plistlib.load(open(I, 'rb'))
p.update({
    'CFBundleDisplayName': 'PilgrimWings',
    'CFBundleName': 'PilgrimWings',
    'CFBundleDevelopmentRegion': 'en',
    'CFBundleLocalizations': ['en', 'es', 'fr', 'it', 'de', 'ar', 'el'],
    'NSLocationWhenInUseUsageDescription':
        'To show where you are on the map, on board and in the sky view, only when you tap for it. Your place stays on this phone and is never sent.',
    'NSCameraUsageDescription':
        'To name the planes in the sky, and to read a ticket from a photo. The picture stays on this phone and is never sent.',
    'NSFaceIDUsageDescription': 'To open your trips with your face instead of the PIN.',
    'UIBackgroundModes': ['location'],
    'LSApplicationCategoryType': 'public.app-category.travel',
    'LSSupportsOpeningDocumentsInPlace': False,
    'CFBundleDocumentTypes': [
        {'CFBundleTypeName': 'Ticket', 'CFBundleTypeRole': 'Viewer', 'LSHandlerRank': 'Alternate',
         'LSItemContentTypes': ['com.adobe.pdf', 'public.image', 'public.plain-text']},
    ],
})
plistlib.dump(p, open(I, 'wb'))

I = 'macos/Runner/Info.plist'
p = plistlib.load(open(I, 'rb'))
p.update({
    'CFBundleDisplayName': 'KJT PilgrimWings',
    'CFBundleDevelopmentRegion': 'en',
    'CFBundleLocalizations': ['en', 'es', 'fr', 'it', 'de', 'ar', 'el'],
    'LSApplicationCategoryType': 'public.app-category.travel',
})
plistlib.dump(p, open(I, 'wb'))
# Shut in: the internet, and the files that the person chooses. No camera, no microphone, no place, no contacts.
for f in ('Release', 'DebugProfile'):
    e = f'macos/Runner/{f}.entitlements'
    p = plistlib.load(open(e, 'rb'))
    p.update({'com.apple.security.app-sandbox': True, 'com.apple.security.network.client': True,
              'com.apple.security.files.user-selected.read-write': True})
    plistlib.dump(p, open(e, 'wb'))
