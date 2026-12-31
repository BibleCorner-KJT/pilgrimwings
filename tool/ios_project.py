# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""Tells the iPhone project of our own files, and the iPhone why the app asks for something."""
import hashlib, plistlib, re

P = 'ios/Runner.xcodeproj/project.pbxproj'
s = open(P).read()


def key(x):
    return hashlib.sha1(x.encode()).hexdigest()[:24].upper()


def before(mark, text):
    global s
    assert s.count(mark) == 1, mark
    s = s.replace(mark, text + mark)


def within(head, text):
    """Puts a line at the start of the list that follows [head]."""
    global s
    n = len(re.findall(head, s))
    assert n == 1, (head, n)
    s = re.sub(head, lambda m: m.group(0) + text, s)


group = re.search(r'/\* Runner \*/ = \{\s*isa = PBXGroup;\s*children = \(\n', s)
assert group
sources = re.search(r'([0-9A-F]{24}) /\* AppDelegate.swift in Sources \*/,\n', s)
resources = re.search(r'[0-9A-F]{24} /\* Main.storyboard in Resources \*/,\n', s)
assert sources and resources
for f in ('Native.swift', 'Locked.swift', 'Bell.swift', 'Place.swift', 'Sky.swift', 'Sounds.swift', 'PrivacyInfo.xcprivacy'):
    code = f.endswith('.swift')
    kind, where = ('sourcecode.swift', 'Sources') if code else ('text.xml', 'Resources')
    ref, use = key('ref ' + f), key('use ' + f)
    before('/* End PBXFileReference section */', f'\t\t{ref} /* {f} */ = {{isa = PBXFileReference; lastKnownFileType = {kind}; path = {f}; sourceTree = "<group>"; }};\n')
    before('/* End PBXBuildFile section */', f'\t\t{use} /* {f} in {where} */ = {{isa = PBXBuildFile; fileRef = {ref} /* {f} */; }};\n')
    s = s.replace(group.group(0), group.group(0) + f'\t\t\t\t{ref} /* {f} */,\n')
    group = re.search(r'/\* Runner \*/ = \{\s*isa = PBXGroup;\s*children = \(\n', s)
    m = sources.group(0) if code else resources.group(0)
    assert s.count(m) == 1, m
    s = s.replace(m, f'{use} /* {f} in {where} */,\n\t\t\t\t' + m)
open(P, 'w').write(s)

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
