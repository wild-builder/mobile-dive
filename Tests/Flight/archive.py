"""Inspect a local signed .xcarchive or exported .ipa without logging identities."""
# Modified by Wild Builder to check distribution profiles and update continuity.
import argparse, datetime, os
import json, plistlib, subprocess, tempfile, zipfile
from pathlib import Path

if not __debug__:
    raise SystemExit('Run the archive checks without Python optimization.')

APP_ID='application-identifier'
TEAM='com.apple.developer.team-identifier'
KEYS='keychain-access-groups'

def product(path, scratch):
    if path.suffix.lower()=='.ipa':
        with zipfile.ZipFile(path) as ipa:
            ipa.extractall(scratch)
        base=scratch/'Payload'
    else:
        base=path/'Products/Applications'
    apps=list(base.glob('*.app'))
    assert len(apps)==1 and apps[0].name=='MobileDive.app'
    return apps[0]

def run(*args):
    return subprocess.check_output(args,stderr=subprocess.DEVNULL)

def signed_entitlements(path):
    run('codesign','--verify','--deep','--strict',path)
    return plistlib.loads(run('codesign','-d','--entitlements','-','--xml',path))

def check_profile(ent, profile, identifier, strict):
    allowed=profile['Entitlements']
    assert ent[TEAM]==host[TEAM]==allowed[TEAM] and ent[TEAM] in profile['TeamIdentifier']
    prefix=host[APP_ID].split('.')[0]
    assert ent[APP_ID]==prefix+'.'+identifier, 'App ID prefix differs from the host.'
    if not strict and identifier==bundle+'.Controls' and allowed[APP_ID].endswith('.*'):
        # A matching wildcard was permitted for the legacy widget only.
        assert ent[APP_ID].startswith(allowed[APP_ID][:-1])
    else:
        assert ent[APP_ID]==allowed[APP_ID], 'Use an explicit profile with the host App ID prefix.'
    for key in ent.get(KEYS,[]):
        assert any(item in (key,prefix+'.*') for item in allowed.get(KEYS,[])), 'Keychain group not provisioned.'
    if args.testflight:
        assert 'ProvisionedDevices' not in profile and not profile.get('ProvisionsAllDevices'), 'Profile is not for App Store distribution.'
        assert not ent.get('get-task-allow') and not allowed.get('get-task-allow'), 'Debuggable product.'
        assert profile['ExpirationDate'] > datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None), 'Expired distribution profile.'
        if identifier==bundle:
            assert allowed.get('beta-reports-active') is True, 'Expected an App Store distribution profile.'

def verify(b,identifier):
    ent=host if b==root else signed_entitlements(b)
    i=plistlib.loads((b/'Info.plist').read_bytes())
    assert i['CFBundleIdentifier']==identifier
    assert ('NSCameraUsageDescription' in i)==(b==root)
    if int(i['CFBundleVersion'])>=6:
        assert i['UIDeviceFamily']==[1]
        assert not any(path.name in ('BuildManifest.plist', 'Image.dmg', 'DeveloperImage')
                       or path.suffix in ('.trustcache', '.cryptex_info', '.root_hash')
                       for path in b.rglob('*'))
        if b == root:
            exe=(b/i['CFBundleExecutable']).read_bytes()
            assert b'https://gs.apple.com/TSS/controller?action=2' in exe
            assert b'raw.githubusercontent.com/doronz88/DeveloperDiskImage/' in exe
            assert b'--test-missing' not in exe and b'--test-signed-in' not in exe
            assert b'selfcheck.json' not in exe and b'Troubleshooting.md' in exe
            assert set(i['NSBonjourServices'])=={'_remotepairing-pairable-host._tcp','_remotepairing._tcp'}
            assert i['BGTaskSchedulerPermittedIdentifiers']==[identifier+'.pairing.*',identifier+'.mind.*']
    live=b==root and int(i['CFBundleVersion'])>=3
    if live:
        assert i.get('NSMicrophoneUsageDescription')
        assert set(i['UIBackgroundModes'])=={'audio','screen-capture'}
        exe=(b/i['CFBundleExecutable']).read_bytes()
        assert b'local-probe.json' not in exe and b'flight-live.json' in exe
        assert not (root/'DeveloperImage').exists()
    else:
        assert 'NSMicrophoneUsageDescription' not in i
        assert 'UIBackgroundModes' not in i
    libs=run('otool','-L',b/i['CFBundleExecutable'])
    for library in [b'XCTest',b'XCUIAutomation']:
        assert library not in libs, library
    for library in [b'WebRTC.framework',b'ScreenCaptureKit.framework']:
        assert (library in libs)==live, library
    strict=args.testflight or int(i['CFBundleVersion'])>=71
    vpn='com.apple.developer.networking.networkextension'
    if b==widget:
        assert vpn not in ent
        assert i['NSExtension']['NSExtensionPointIdentifier']=='com.apple.widgetkit-extension'
        assert i['DiveControlGroup']==group==ent[APP_ID], 'Controls must share the host status group.'
        assert set(ent.get('keychain-access-groups',[]))<={group}
        if strict:
            assert ent.get(KEYS)==[group], 'Controls must request only its own status group.'
    else:
        assert ent.get(vpn)==['packet-tunnel-provider']
    if b==root:
        assert i['NSSupportsLiveActivities']
        assert group==ent['application-identifier']+'.Controls'
        # New items go to the first group, where the pairing and sign-in already are.
        assert ent['keychain-access-groups']==[ent['application-identifier'],group]
    assert not ent.get('com.apple.security.application-groups')
    profile=plistlib.loads(run('security','cms','-D','-i',b/'embedded.mobileprovision'))
    check_profile(ent,profile,identifier,strict)
    role={root:"voice and control" if live else "visible target",route:"local route",widget:"Control Center"}
    return dict(product=b.name,build=i['CFBundleVersion'],version=i['CFBundleShortVersionString'],
        developerProfile=bool(profile['Entitlements'].get('get-task-allow')),signature="valid",role=role[b])

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('archive',type=Path)
parser.add_argument('--previous-ipa',type=Path,help='Check main identity and keychain groups against a trusted prior IPA.')
parser.add_argument('--testflight',action='store_true',help='Require App Store distribution profiles on the exported product.')
args=parser.parse_args()
if args.testflight and not args.previous_ipa:
    parser.error('Pass --previous-ipa for the TestFlight migration check.')
with tempfile.TemporaryDirectory() as work:
    root=product(args.archive,Path(work)/'candidate')
    assert not list(root.rglob('*.xctest')) and not list(root.rglob('*.dmg'))
    assert not list(root.rglob('*.app')) and not list(root.rglob('*.mobiledevicepairing'))
    assert not [p for p in root.rglob('*') if 'luxtts' in p.name.lower()], 'GPL word list'
    route=root/'PlugIns/MobileDiveRoute.appex'
    widget=root/'PlugIns/DiveControls.appex'
    assert set(root.rglob('*.appex'))=={route,widget}
    group=plistlib.loads((root/'Info.plist').read_bytes()).get('DiveControlGroup')
    bundle=os.environ.get('WB_BUNDLE_ID','io.github.pallavag.skydive.live')
    host=signed_entitlements(root)
    if args.previous_ipa:
        previous=signed_entitlements(product(args.previous_ipa,Path(work)/'previous'))
        assert all(host[k]==previous[k] for k in [TEAM,APP_ID,KEYS]), 'Main identity or keychain order changed.'
    data=[verify(root,bundle),verify(route,bundle+'.route'),verify(widget,bundle+'.Controls')]
    assert all(p['build']==data[0]['build'] and p['version']==data[0]['version'] for p in data)
    live=int(data[0]['build'])>=3
    print(json.dumps({'products':data,'testBundleCount':0,'XCTest':False,'mic':live,'screenCapture':live,
                      'mediaUpload':live,'updateIdentityChecked':bool(args.previous_ipa),
                      'distributionProfilesChecked':args.testflight},indent=2))
