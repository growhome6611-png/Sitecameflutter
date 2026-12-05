"""JDK integration tests for certificate gate; fixture keys are temporary, never release keys."""
import hashlib
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'scripts'))
import verify_signing as v

class SigningTests(unittest.TestCase):
    def test_fingerprint(self):
        self.assertEqual(v.normalize(':'.join(['AB'] * 32)), 'ab' * 32)
        for bad in ('', 'g' * 64, 'ab' * 31):
            with self.assertRaises(ValueError): v.normalize(bad)
        with self.assertRaises(ValueError): v.check_sha('ab' * 32, 'cd' * 32)
    def test_single_signer(self):
        result = 'Signer #1 certificate SHA-256 digest: ' + 'a' * 64 + '\nSigner #1 certificate SHA-1 digest: ' + 'b' * 40 + '\n'
        self.assertEqual(v.parse_signers(result), ('b' * 40, 'a' * 64))
        for bad in ('', result + result, result + result.replace('#1','#2'), result.splitlines()[0]):
            with self.assertRaises(ValueError): v.parse_signers(bad)
    def test_keytool(self):
        with tempfile.TemporaryDirectory() as tmp:
            key = Path(tmp) / 'fixture.p12'
            env = dict(os.environ, SITECAM_STORE_PASSWORD='fixture-password-only', SITECAM_KEY_PASSWORD='fixture-password-only', SITECAM_KEY_ALIAS='fixture')
            subprocess.run(['keytool','-genkeypair','-keystore',str(key),'-storetype','PKCS12','-alias','fixture','-keyalg','RSA','-keysize','2048','-validity','1','-dname','CN=Temporary test','-storepass:env','SITECAM_STORE_PASSWORD'], env=env, check=True, capture_output=True)
            cert = subprocess.run(['keytool','-exportcert','-keystore',str(key),'-alias','fixture','-storepass:env','SITECAM_STORE_PASSWORD'],env=env,check=True,capture_output=True).stdout
            sha256 = hashlib.sha256(cert).hexdigest()
            with patch.dict(os.environ, dict(env, SITECAM_EXPECTED_SHA256=sha256)):
                self.assertEqual(v.verify_key(key), (hashlib.sha1(cert).hexdigest(),sha256))
                with patch.dict(os.environ, {'SITECAM_EXPECTED_SHA256':'0'*64}):
                    with self.assertRaises(ValueError): v.verify_key(key)
                with patch.dict(os.environ, {'SITECAM_STORE_PASSWORD':'wrong'}):
                    with self.assertRaises(subprocess.CalledProcessError): v.verify_key(key)
    def test_apk_metadata_mock(self):
        digest = 'Verifies\nNumber of signers: 1\nSigner #1 certificate SHA-256 digest: ' + 'a' * 64 + '\nSigner #1 certificate SHA-1 digest: ' + 'b' * 40
        badging = "package: name='com.growhome.sitecam_flutter' versionCode='26' versionName='8.3.3'\n"
        for text, valid in [(badging, True),(badging.replace('com.growhome','wrong'),False),(badging+'application-debuggable\n',False)]:
            with patch.object(v,'sdk_tools',return_value=Path('/mock')), patch.object(v.subprocess,'run',side_effect=[subprocess.CompletedProcess([],0,stdout=digest),subprocess.CompletedProcess([],0,stdout=text)]), patch.dict(os.environ,{'SITECAM_EXPECTED_SHA256':'a'*64}):
                if valid: self.assertEqual(v.verify_apk(Path('mock.apk'))[-2:], ('26','8.3.3'))
                else:
                    with self.assertRaises(ValueError): v.verify_apk(Path('mock.apk'))
    def test_pinned_tools(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for version in ('36.0.0', '37.0.0'):
                tools = root / 'build-tools' / version
                tools.mkdir(parents=True)
                for name in ('apksigner', 'aapt'):
                    (tools / name).touch()
            with patch.dict(os.environ, {'ANDROID_SDK_ROOT': str(root)}):
                self.assertEqual(v.sdk_tools().name, '36.0.0')
                (v.sdk_tools() / 'apksigner').unlink()
                with self.assertRaises(ValueError): v.sdk_tools()

    def test_signer_count_and_crypto_failure(self):
        digest = 'Signer #1 certificate SHA-256 digest: ' + 'a' * 64 + '\nSigner #1 certificate SHA-1 digest: ' + 'b' * 40
        with patch.object(v, 'sdk_tools', return_value=Path('/mock')), patch.dict(os.environ, {'SITECAM_EXPECTED_SHA256': 'a'*64}):
            for output in (digest, 'Number of signers: 2\n'+digest, 'Number of signers: 1\n'+digest.replace('Signer #1','V2 Signer:')):
                with patch.object(v.subprocess, 'run', return_value=subprocess.CompletedProcess([], 0, stdout=output)):
                    with self.assertRaises(ValueError): v.verify_apk(Path('mock.apk'))
            with patch.object(v.subprocess, 'run', side_effect=subprocess.CalledProcessError(1, 'apksigner')):
                with self.assertRaises(subprocess.CalledProcessError): v.verify_apk(Path('mock.apk'))

    @unittest.skipUnless(os.environ.get('SITECAM_TEST_ANDROID_TOOLS') == '1', 'Requires Android SDK; enabled in release CI')
    def test_real_signed_apk(self):
        # No user signing secrets. Build and sign a tiny fixture with a disposable key.
        tools = v.sdk_tools()
        sdk = tools.parents[1]
        android_jar = sdk / 'platforms' / 'android-36' / 'android.jar'
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            manifest = root / 'AndroidManifest.xml'
            manifest.write_text('<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.growhome.sitecam_flutter" android:versionCode="26" android:versionName="8.3.3"><uses-sdk android:minSdkVersion="23" android:targetSdkVersion="36"/><application android:label="Signing fixture"/></manifest>', encoding='utf-8')
            unsigned = root / 'unsigned.apk'
            signed = root / 'signed.apk'
            key = root / 'fixture.p12'
            env = dict(os.environ, SITECAM_STORE_PASSWORD='fixture-password-only', SITECAM_KEY_PASSWORD='fixture-password-only', SITECAM_KEY_ALIAS='fixture')
            def run(*args):
                return subprocess.run([str(x) for x in args], env=env, check=True, capture_output=True)
            run(tools/'aapt2', 'link', '-o', unsigned, '--manifest', manifest, '-I', android_jar)
            run('keytool','-genkeypair','-keystore',key,'-storetype','PKCS12','-alias','fixture','-keyalg','RSA','-keysize','2048','-validity','1','-dname','CN=Temporary APK fixture','-storepass:env','SITECAM_STORE_PASSWORD')
            cert = run('keytool','-exportcert','-keystore',key,'-alias','fixture','-storepass:env','SITECAM_STORE_PASSWORD').stdout
            run(tools/'apksigner','sign','--ks',key,'--ks-key-alias','fixture','--ks-pass','env:SITECAM_STORE_PASSWORD','--key-pass','env:SITECAM_KEY_PASSWORD','--v4-signing-enabled','false','--out',signed,unsigned)
            with patch.dict(os.environ, {'SITECAM_EXPECTED_SHA256': hashlib.sha256(cert).hexdigest()}):
                self.assertEqual(v.verify_apk(signed), (hashlib.sha1(cert).hexdigest(),hashlib.sha256(cert).hexdigest(),'26','8.3.3'))
                with self.assertRaises(subprocess.CalledProcessError): v.verify_apk(unsigned)
                with patch.dict(os.environ, {'SITECAM_EXPECTED_SHA256':'0'*64}):
                    with self.assertRaises(ValueError): v.verify_apk(signed)
if __name__ == '__main__': unittest.main()
