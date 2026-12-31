#!/usr/bin/env python3
# Runs on the Mac. What apps and desktop programs import from UIFoundation, and the selectors they name.
# usage: demand.py OUTDIR  -> exports.txt demand.tsv (group, program, kind, name)
import os, re, subprocess, sys
OUT = sys.argv[1]
def run(*a):
    return subprocess.run(a, capture_output=True).stdout.decode('utf-8', 'replace')
UIF = '/System/Library/PrivateFrameworks/UIFoundation.framework/Versions/A/UIFoundation'
AK = '/System/Library/Frameworks/AppKit.framework/Versions/C/AppKit'
S = '/System/Applications/'
C = '/System/Library/CoreServices/'
GROUPS = {
    'apps': [S + n + '.app' for n in ('TextEdit', 'Preview', 'Stickies', 'Calculator', 'Notes', 'Mail', 'Contacts', 'Calendar',
             'Reminders', 'Photos', 'QuickTime Player', 'Font Book', 'Dictionary', 'System Settings', 'App Store', 'Clock', 'Freeform',
             'Utilities/Terminal', 'Utilities/Activity Monitor', 'Utilities/Console', 'Utilities/Disk Utility', 'Utilities/Script Editor',
             'Utilities/System Information', 'Utilities/Screen Sharing', 'Utilities/Print Center', 'Utilities/Grapher')],
    'desktop': [C + n + '.app' for n in ('Finder', 'Dock', 'SystemUIServer', 'ControlCenter', 'Spotlight', 'NotificationCenter',
                'loginwindow', 'WindowManager', 'UserNotificationCenter', 'CoreServicesUIAgent')],
    'appkit': [AK],
}
if os.environ.get('ONLY'):
    GROUPS = {os.environ['ONLY']: GROUPS[os.environ['ONLY']]}
exports = set()
for line in run('dyld_info', '-arch', 'x86_64', '-exports', UIF).splitlines():
    m = re.match(r'\s*(?:0x[0-9A-Fa-f]+|\[re-export\])\s+(\S+)', line)
    if m:
        exports.add(m.group(1))
if not exports:
    sys.exit('no exports')
open(OUT + '/exports.txt', 'w').write('\n'.join(sorted(exports)) + '\n')
MAGIC = (b'\xca\xfe\xba\xbe', b'\xcf\xfa\xed\xfe')
def binaries(root):
    if os.path.isfile(root) or root == AK:
        yield root
        return
    for d, dirs, files in os.walk(root):
        for f in files:
            p = os.path.join(d, f)
            try:
                if not os.path.islink(p) and open(p, 'rb').read(4) in MAGIC:
                    yield p
            except OSError:
                pass
with open(OUT + '/demand.tsv', 'w') as out:
    for group, roots in GROUPS.items():
        for root in roots:
            if root != AK and not os.path.isdir(root):
                print('missing', root)
                continue
            name = os.path.basename(root).replace('.app', '')
            seen = set()
            for p in binaries(root):
                arch = 'x86_64' if p == AK or 'x86_64' in run('lipo', '-archs', p) else 'arm64e'
                for line in run('dyld_info', '-arch', arch, '-imports', p).splitlines():
                    m = re.match(r'\s+(?:0x[0-9A-Fa-f]+\s+)?(_\S+)', line)
                    if m and m.group(1) in exports:
                        seen.add(('imp', m.group(1)))
                if p == AK:
                    text = run('dyld_info', '-arch', arch, '-section', '__TEXT', '__objc_methname', p)
                    for line in text.splitlines():
                        m = re.match(r'\s*0x[0-9A-Fa-f]+:?\s+(\S+)$', line)
                        if m:
                            seen.add(('sel', m.group(1)))
                else:
                    for line in run('otool', '-arch', arch, '-v', '-s', '__TEXT', '__objc_methname', p).splitlines():
                        m = re.match(r'[0-9a-f]{8,}\s+(\S+)$', line)
                        if m:
                            seen.add(('sel', m.group(1)))
            for k, v in sorted(seen):
                out.write('%s\t%s\t%s\t%s\n' % (group, name, k, v))
            print(group, name, sum(k == 'imp' for k, v in seen), sum(k == 'sel' for k, v in seen))
