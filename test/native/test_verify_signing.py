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
        digest = 'Signer #1 certificate SHA-256 digest: ' + 'a' * 64 + '\nSigner #1 certificate SHA-1 digest: ' + 'b' * 40
        badging = "package: name='com.growhome.sitecam_flutter' versionCode='26' versionName='8.3.3'\n"
        for text, valid in [(badging, True),(badging.replace('com.growhome','wrong'),False),(badging+'application-debuggable\n',False)]:
            with patch.object(v,'sdk_tools',return_value=Path('/mock')), patch.object(v.subprocess,'run',side_effect=[subprocess.CompletedProcess([],0,stdout=digest),subprocess.CompletedProcess([],0,stdout=text)]), patch.dict(os.environ,{'SITECAM_EXPECTED_SHA256':'a'*64}):
                if valid: self.assertEqual(v.verify_apk(Path('mock.apk'))[-2:], ('26','8.3.3'))
                else:
                    with self.assertRaises(ValueError): v.verify_apk(Path('mock.apk'))
if __name__ == '__main__': unittest.main()
