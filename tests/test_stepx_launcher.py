"""Offline launcher tests. Run with python3 tests/test_stepx_launcher.py."""

from pathlib import Path
import subprocess
import tempfile
import unittest

LAUNCHER = Path(__file__).resolve().parents[1] / "scripts" / "skyphone-stepx.command"
USB = "DEMO123"
MDNS = "adb-DEMO123-demo._adb-tls-connect._tcp"
WIFI = "192.0.2.7:38123"
OTHER = "192.0.2.8:38124"

ADB = r"""
case "$1" in
  start-server) ;;
  devices)
    echo "List of devices attached"
    for id in $ONLINE; do printf '%s\tdevice\n' "$id"; done
    if test -f "$HOME/connected"; then printf '%s\tdevice\n' "$WIFI"; fi ;;
  -d|-s)
    if test "$1" = -d; then id="$USB"; else id="$2"; shift; fi
    shift
    case " $ONLINE " in
      *" $id "*) ;;
      *) test "$id" = "$WIFI" && test -f "$HOME/connected" || exit 1 ;;
    esac
    case "$*" in
      get-state) echo device ;;
      get-serialno) echo "$id" ;;
      "shell getprop ro.serialno")
        if test "$id" = "$OTHER"; then echo OTHER456; else echo "$USB"; fi ;;
      *) exit 1 ;;
    esac ;;
  mdns)
    if test "$DISCOVER" = yes; then
      printf 'adb-%s-demo\t_adb-tls-connect._tcp\t%s\n' "$USB" "$WIFI"
    fi ;;
  connect) test "$2" = "$WIFI" && touch "$HOME/connected" ;;
  *) exit 1 ;;
esac
"""


class LauncherTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.bin = self.home / ".local/bin"
        self.bin.mkdir(parents=True)
        self.binding = self.home / ".skyphone/stepx-device"
        self.calls = self.home / "calls"
        self.calls.touch()
        for name, body in {
            "adb": ADB,
            "skyphone": 'echo "$*" >> "$HOME/calls"',
            "sleep": "exit 0",
        }.items():
            path = self.bin / name
            path.write_text("#!/bin/sh\n" + body + "\n")
            path.chmod(0o700)

    def launch(self, *flags, online=USB, discover="no", answer="", success=True):
        env = dict(HOME=str(self.home), PATH=f"{self.bin}:/usr/bin:/bin",
                   USB=USB, WIFI=WIFI, OTHER=OTHER, ONLINE=online, DISCOVER=discover)
        result = subprocess.run(
            ["/bin/zsh", "-f", str(LAUNCHER), *flags], env=env, cwd=self.home,
            text=True, input=answer, capture_output=True, timeout=10,
        )
        self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
        return self.calls.read_text().splitlines()

    def bind(self):
        self.assertEqual(self.launch("--bind"), [])
        self.assertEqual(self.binding.read_text().strip(), USB)
        self.assertEqual(self.binding.stat().st_mode & 0o777, 0o600)

    def test_missing_binding_fails_without_login(self):
        self.assertEqual(self.launch("--check", success=False), [])

    def test_unavailable_usb_keeps_existing_binding(self):
        self.bind()
        self.assertEqual(self.launch("--bind", online=WIFI, success=False), [])
        self.assertEqual(self.binding.read_text().strip(), USB)

    def test_no_voice_session_without_enter(self):
        self.bind()
        self.assertEqual(self.launch(online=MDNS, success=False), ["login --status"])

    def test_check_does_not_start_skyphone(self):
        self.bind()
        for online in (USB, MDNS, WIFI):
            self.assertEqual(self.launch("--check", online=online), [])

    def test_wifi_only_rejects_usb_and_unrelated_phone(self):
        self.bind()
        self.assertEqual(self.launch("--check", "--wifi", online=f"{USB} {OTHER}",
                                     success=False), [])

    def test_reconnect_using_advertised_endpoint(self):
        self.bind()
        self.assertEqual(self.launch("--check", online="", discover="yes"), [])
        self.assertTrue((self.home / "connected").exists())

    def test_usb_priority_and_wifi_override(self):
        self.bind()
        online = f"{OTHER} {MDNS} {USB}"
        calls = self.launch(online=online, answer="\n")
        self.assertIn(f"--device {USB}", calls[-1])
        calls = self.launch("--wifi", online=online, answer="\n")
        self.assertIn("login --status", calls)
        self.assertTrue(calls[-1].startswith("run "))
        for option in (f"--device {MDNS}", "--voice", "--mic phone",
                       "--fps 15", "--bitrate 2000000"):
            self.assertIn(option, calls[-1])


if __name__ == "__main__":
    unittest.main()
