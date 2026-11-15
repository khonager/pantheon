"""Exercise update/data-safety decisions with fake Android tools, no real AVD."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

LAUNCHER = Path(__file__).resolve().parents[1] / "pkgs/tipstroke/launcher.sh"


@unittest.skipUnless(os.access('/dev/kvm', os.R_OK | os.W_OK), 'launcher requires KVM')
class LauncherTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.sdk = self.root / 'sdk'
        self.bin = self.root / 'bin'
        self.bin.mkdir()
        self.log = self.root / 'calls'
        self.state = self.root / 'data/tipstroke/unstable'
        self.config = self.state / 'avd/TipStroke_unstable.avd/config.ini'
        self.config.parent.mkdir(parents=True)
        self.config.write_text('image.sysdir.1=/old/store/path\n')
        self.env = dict(os.environ, TIPSTROKE_SDK=str(self.sdk),
                        TIPSTROKE_APK='/nix/store/test-app.apk', TIPSTROKE_CHANNEL='unstable',
                        XDG_DATA_HOME=str(self.root / 'data'), CALLS=str(self.log),
                        PATH=str(self.bin) + ':' + os.environ['PATH'])
        self.tool(self.sdk / 'platform-tools/adb', '''
printf 'adb %s\\n' "$*" >> "$CALLS"
case "$*" in
  *get-state*) echo device ;;
  *'emu avd name'*) echo "${MOCK_AVD:-TipStroke_unstable}" ;;
  *sys.boot_completed*) echo 1 ;;
  *'pm path'*) echo package:/data/app/base.apk ;;
  *'install -r'*) exit "${INSTALL_STATUS:-0}" ;;
esac
''')
        self.tool(self.bin / 'scrcpy', 'printf "scrcpy %s\\n" "$*" >> "$CALLS"\n')
        self.tool(self.bin / 'notify-send', 'exit 0\n')

    def tool(self, path, body):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text('#!/usr/bin/env bash\nset -eu\n' + body)
        path.chmod(0o755)

    def run_app(self, *args, **env):
        return subprocess.run(['bash', str(LAUNCHER), *args], env=dict(self.env, **env),
                              capture_output=True, text=True, timeout=10)

    def test_first_install_then_skip_unchanged(self):
        result = self.run_app()
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn('install -r /nix/store/test-app.apk', self.log.read_text())
        self.assertIn('--flex-display', self.log.read_text())
        self.log.write_text('')
        self.assertEqual(self.run_app().returncode, 0)
        self.assertNotIn('install -r', self.log.read_text())

    def test_failed_update_preserves_old_marker_and_data(self):
        marker = self.state / 'installed-apk'
        marker.write_text('/nix/store/old.apk\n')
        artwork = self.config.parent / 'userdata.img'
        artwork.write_bytes(b'precious drawing')
        self.assertNotEqual(self.run_app(INSTALL_STATUS='1').returncode, 0)
        self.assertEqual(marker.read_text(), '/nix/store/old.apk\n')
        self.assertEqual(artwork.read_bytes(), b'precious drawing')
        self.assertNotIn('scrcpy', self.log.read_text())
        self.assertNotIn('uninstall', self.log.read_text())

    def test_foreign_emulator_is_not_updated_or_stopped(self):
        for args in [(), ('--stop',)]:
            self.log.write_text('')
            self.assertNotEqual(self.run_app(*args, MOCK_AVD='SomeoneElse').returncode, 0)
            self.assertNotIn('install -r', self.log.read_text())
            self.assertNotIn('emu kill', self.log.read_text())

    def test_stop_only_owned_emulator(self):
        self.assertEqual(self.run_app('--stop').returncode, 0)
        self.assertIn('adb -s emulator-5574 emu kill', self.log.read_text())

    def test_help_does_not_touch_android(self):
        self.assertEqual(self.run_app('--help').returncode, 0)
        self.assertFalse(self.log.exists())


if __name__ == '__main__':
    unittest.main()
