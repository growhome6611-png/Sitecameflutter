"""Fail closed on unexpected signing identity; never print private key/passwords."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import subprocess

PACKAGE = 'com.growhome.sitecam_flutter'

def normalize(value, length=64):
    result = value.strip().replace(':', '').lower()
    if not re.fullmatch(r'[0-9a-f]{%d}' % length, result):
        raise ValueError('Invalid certificate fingerprint format')
    return result

def expected():
    return normalize(os.environ.get('SITECAM_EXPECTED_SHA256', ''))

def check_sha(actual, wanted):
    if normalize(actual) != wanted:
        raise ValueError('Signing certificate mismatch. Build refused; check original key and expected SHA-256.')

def verify_key(path):
    if not all(os.environ.get(k) for k in ('SITECAM_STORE_PASSWORD', 'SITECAM_KEY_ALIAS', 'SITECAM_KEY_PASSWORD')):
        raise ValueError('Missing signing secrets')
    cert = subprocess.run(['keytool', '-exportcert', '-keystore', str(path), '-alias', os.environ['SITECAM_KEY_ALIAS'], '-storepass:env', 'SITECAM_STORE_PASSWORD'], check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE).stdout
    sha256 = hashlib.sha256(cert).hexdigest()
    check_sha(sha256, expected())
    return hashlib.sha1(cert).hexdigest(), sha256

def parse_signers(output):
    pattern = r'^Signer #(\d+) certificate SHA-(1|256) digest:\s*([0-9a-fA-F:]+)\s*$'
    signers = {}
    for index, kind, value in re.findall(pattern, output, re.M):
        fields = signers.setdefault(index, {})
        if kind in fields:
            raise ValueError('Duplicate signer digest')
        fields[kind] = normalize(value, 40 if kind == '1' else 64)
    if len(signers) != 1 or set(signers.get('1', {})) != {'1', '256'}:
        raise ValueError('Expected exactly one signer with SHA-1 and SHA-256')
    return signers['1']['1'], signers['1']['256']

def sdk_tools():
    sdk = os.environ.get('ANDROID_SDK_ROOT') or os.environ.get('ANDROID_HOME')
    if not sdk:
        raise ValueError('Android SDK path missing')
    candidates = [p for p in (Path(sdk) / 'build-tools').iterdir() if (p / 'apksigner').is_file() and (p / 'aapt').is_file()]
    if not candidates:
        raise ValueError('Android build-tools with apksigner and aapt missing')
    return max(candidates, key=lambda p: tuple(map(int, re.findall(r'\d+', p.name))))

def verify_apk(path):
    tools = sdk_tools()
    output = subprocess.run([str(tools / 'apksigner'), 'verify', '--print-certs', str(path)], check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True).stdout
    sha1, sha256 = parse_signers(output)
    check_sha(sha256, expected())
    badging = subprocess.run([str(tools / 'aapt'), 'dump', 'badging', str(path)], check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True).stdout
    match = re.search(r"^package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'", badging, re.M)
    if not match or match.group(1) != PACKAGE:
        raise ValueError('Unexpected APK application ID')
    if re.search(r'^application-debuggable\s*$', badging, re.M):
        raise ValueError('Debuggable APK refused')
    return sha1, sha256, match.group(2), match.group(3)

def colon(value):
    return ':'.join(value[i:i+2].upper() for i in range(0, len(value), 2))

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('kind', choices=('key', 'apk'))
    parser.add_argument('path', type=Path)
    parser.add_argument('--report', type=Path)
    args = parser.parse_args()
    try:
        if args.kind == 'key':
            sha1, sha256 = verify_key(args.path)
            text = 'Keystore certificate verified\n'
        else:
            sha1, sha256, code, version = verify_apk(args.path)
            text = f'APK signature verified\nPackage: {PACKAGE}\nVersion: {version} ({code})\n'
        text += f'SHA-1: {colon(sha1)}\nSHA-256: {colon(sha256)}\n'
        print(text, end='')
        if args.report:
            args.report.write_text(text, encoding='utf-8')
    except subprocess.CalledProcessError:
        raise SystemExit('Signing verification command failed. Check key, password, APK or Android tools.') from None
    except (ValueError, OSError) as exc:
        raise SystemExit(str(exc)) from None

if __name__ == '__main__':
    main()
