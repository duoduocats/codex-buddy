#!/usr/bin/env python3
"""Check the actual shipping app, not the developer's home directory."""
from pathlib import Path
import argparse, json, plistlib, re, struct, subprocess, tempfile
parser = argparse.ArgumentParser()
parser.add_argument('app', type=Path)
parser.add_argument('--dmg', type=Path)
args = parser.parse_args()
app = args.app
expected = {
    'Contents/Info.plist', 'Contents/MacOS/CodexBuddy',
    'Contents/Resources/AppIcon.icns', 'Contents/Resources/install-update.sh',
    'Contents/Resources/BuddyHead.png',
    'Contents/Resources/ForecastBuddy.png',
    'Contents/Resources/PanelBuddy.png',
    'Contents/Resources/BuddyMark.png',
    'Contents/Resources/ActivityCalendar.png',
    'Contents/Resources/Assets.car',
    'Contents/Resources/en.lproj/InfoPlist.strings',
    'Contents/Resources/zh-Hans.lproj/InfoPlist.strings',
    'Contents/Resources/LICENSE.txt', 'Contents/Resources/THIRD_PARTY_NOTICES.md', 'Contents/_CodeSignature/CodeResources',
}
files = {str(p.relative_to(app)) for p in app.rglob('*') if p.is_file()}
assert files == expected, 'Unexpected or missing shipping files'
assert not any(p.is_symlink() for p in app.rglob('*')), 'Symlink in app'
size = sum((app / name).stat().st_size for name in files)
assert size < 6_000_000, 'App exceeds 6 MB budget'
info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
# Finder compares the unlocalized display name with the historical bundle filename.
# Only that compatibility value retains a space; every localized presentation is CodexBuddy.
assert info['CFBundleDisplayName'] == 'Codex Buddy' and info['CFBundleName'] == 'CodexBuddy'
assert info.get('LSHasLocalizedDisplayName') is True
for language in ['en','zh-Hans']:
    path=app/'Contents/Resources'/str(language+'.lproj')/'InfoPlist.strings'
    names=json.loads(subprocess.check_output(['plutil','-convert','json','-o','-',str(path)]))
    assert names == {'CFBundleDisplayName':'CodexBuddy','CFBundleName':'CodexBuddy'}, 'Inconsistent localized application name'
assert info['CFBundleIdentifier'] == 'com.duoduocat.codexbuddy', 'Unexpected app identity'
assert info['CFBundleIconName'] == 'AppIcon' and info['CFBundleIconFile'] == 'AppIcon', 'Missing native icon or legacy fallback'
canonical_icon = Path(__file__).resolve().parents[1] / 'Resources/AppIcon.icns'
assert (app / 'Contents/Resources/AppIcon.icns').read_bytes() != canonical_icon.read_bytes(), 'Shipping icon was overwritten by the original flat artwork'
patterns = [
    rb'/(?:Users|home)/[A-Za-z0-9_.-]+/',
    rb'-----BEGIN (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----',
    rb'(?:sk-(?:proj-|svcacct-)?[A-Za-z0-9_-]{35,}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})',
    rb'eyJ[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}',
]
def audit_bytes(data, name):
    assert not any(re.search(pattern, data) for pattern in patterns), 'Sensitive pattern in ' + name

for name in files:
    audit_bytes((app / name).read_bytes(), name)
assets = json.loads(subprocess.check_output(['/usr/bin/assetutil', '--info', str(app / 'Contents/Resources/Assets.car')]))
assert any(a.get('AssetType') == 'IconImageStack' and a.get('Name') == 'AppIcon' for a in assets), 'Missing native layered icon stack'
assert any(a.get('AssetType') == 'IconGroup' and a.get('Name', '').startswith('AppIcon/') for a in assets), 'Missing system glass material group'
for name in ['01-Cat', '02-Dot-1', '03-Dot-2', '04-Dot-3', '05-Dot-4']:
    assert any(a.get('AssetType') == 'Image' and a.get('Name') == 'AppIcon_Assets/' + name for a in assets), 'Missing canonical icon layer: ' + name
subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)], check=True)
architectures = subprocess.check_output(['lipo', '-archs', str(app / 'Contents/MacOS/CodexBuddy')]).decode().strip()
assert architectures == 'arm64', 'Unexpected architecture'
print(f'Package passed: {len(files)} files, {size:,} bytes, arm64, valid signature')
if args.dmg:
    dmg_size = args.dmg.stat().st_size
    assert dmg_size < 5_000_000, 'DMG exceeds 5 MB budget'
    with tempfile.TemporaryDirectory(prefix='codex-buddy-package-audit-') as mount:
        subprocess.run(['hdiutil','attach',str(args.dmg),'-readonly','-nobrowse',
                        '-noautoopen','-mountpoint',mount,'-quiet'],check=True)
        try:
            volume=Path(mount)
            required={'Codex Buddy.app','Applications','安装指南 Installation Guide.pdf',
                      '.background','.DS_Store'}
            system={'.fseventsd','.Trashes','.Spotlight-V100'}
            actual={p.name for p in volume.iterdir()}
            assert required <= actual and actual <= required | system, 'Unexpected DMG contents'
            # Examine extended metadata as well as file bytes. macOS may add its
            # protected provenance marker even when copies exclude xattrs. The
            # public asset is rebuilt on GitHub; no local source URLs are kept.
            metadata_count=0
            for entry in [volume,*volume.rglob('*')]:
                if any(part in system for part in entry.relative_to(volume).parts):
                    continue
                names=subprocess.check_output(['xattr','-s',str(entry)]).decode().splitlines()
                assert set(names) <= {'com.apple.provenance'}, 'Unexpected extended metadata in DMG'
                for name in names:
                    value=bytes.fromhex(subprocess.check_output(['xattr','-spx',name,str(entry)]).decode())
                    audit_bytes(value,'DMG extended metadata')
                    metadata_count+=1
            print(f'DMG extended metadata passed: {metadata_count} system provenance markers, no source URLs')
            assert (volume/'Applications').is_symlink(), 'Missing Applications shortcut'
            assert (volume/'Applications').readlink() == Path('/Applications'), 'Wrong install destination'
            assert {p.name for p in (volume/'.background').iterdir()} == {'install.png'}, 'Unexpected background files'
            mounted_app=volume/'Codex Buddy.app'
            mounted_files={str(p.relative_to(mounted_app)) for p in mounted_app.rglob('*') if p.is_file()}
            assert mounted_files == expected, 'Unexpected app files inside DMG'
            for name in files:
                assert (mounted_app/name).read_bytes() == (app/name).read_bytes(), 'App differs inside DMG: '+name
            guide=volume/'安装指南 Installation Guide.pdf'
            assert guide.stat().st_size < 500_000, 'Guide exceeds 500 KB budget'
            data=guide.read_bytes()
            from pdf_privacy import audit_pdf
            pdf_streams=audit_pdf(data,audit_bytes)
            print(f'Installation PDF passed: {pdf_streams} decoded streams, two searchable language guides')
            background=volume/'.background/install.png'
            assert background.stat().st_size < 500_000, 'Background exceeds 500 KB budget'
            background_data=background.read_bytes()
            audit_bytes(background_data,'Finder background')
            assert background_data[:8] == b'\x89PNG\r\n\x1a\n', 'Background must be PNG'
            assert struct.unpack('>II',background_data[16:24]) == (1440,1080), 'Wrong Retina background dimensions'
            offset=8
            density=None
            while offset+12 <= len(background_data):
                chunk_size=int.from_bytes(background_data[offset:offset+4],'big')
                chunk_type=background_data[offset+4:offset+8]
                if chunk_type == b'pHYs':
                    density=struct.unpack('>IIB',background_data[offset+8:offset+8+chunk_size])
                offset+=chunk_size+12
            assert density == (5669,5669,1), 'Background must display at 144 DPI / 720 x 540 pt'
            audit_bytes((volume/'.DS_Store').read_bytes(),'Finder layout')
            from ds_store import DSStore
            from mac_alias import Alias
            with DSStore.open(str(volume/'.DS_Store'),'r') as store:
                assert store['.']['bwsp']['WindowBounds'] == '{{240, 120}, {720, 600}}', 'Wrong Finder window bounds'
                layout=store['.']['icvp']
                assert layout['backgroundType'] == 2 and layout['iconSize'] == 96.0, 'Wrong Finder layout'
                alias=Alias.from_bytes(layout['backgroundImageAlias'])
                assert alias.volume.name == 'CodexBuddy', 'Background alias uses wrong volume'
                assert alias.target.posix_path == '/.background/install.png', 'Background alias uses wrong path'
                for name,position in [('Codex Buddy.app',(204,220)),('Applications',(516,220)),
                                      ('安装指南 Installation Guide.pdf',(360,428))]:
                    assert store[name]['Iloc'] == position, 'Wrong icon position: '+name
            subprocess.run(['codesign','--verify','--deep','--strict',str(mounted_app)],check=True)
        finally:
            subprocess.run(['hdiutil','detach',mount,'-quiet'],check=True)
    print(f'DMG passed: {dmg_size:,} bytes, app integrity, bilingual PDF, Finder layout, privacy scan')
