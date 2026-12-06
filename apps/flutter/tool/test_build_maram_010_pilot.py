"""Offline tests: the build never calls Flutter before guarded Maram Health."""
import contextlib
import io
import os
import unittest
from unittest.mock import patch

import build_maram_010_pilot as pilot


class MaramReadPilotTest(unittest.TestCase):
    def run_pilot(self, *args, key="sb_publishable_fixture_only"):
        with patch.dict(os.environ, {pilot.KEY_ENV: key}, clear=True):
            with patch("sys.argv", ["build_maram_010_pilot.py", *args]):
                with contextlib.redirect_stdout(io.StringIO()):
                    pilot.main()

    def test_no_confirmation_never_calls_gateway(self):
        with patch.object(pilot, "require_auth_gateway") as gateway:
            with contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit):
                    self.run_pilot()
            gateway.assert_not_called()

    def test_privileged_or_malformed_keys_stop_before_network(self):
        with patch.object(pilot, "require_auth_gateway") as gateway:
            with contextlib.redirect_stderr(io.StringIO()):
                for key in ("", "sb_secret_fixture", "x.not-a-token.x"):
                    with self.subTest(key=key), self.assertRaises(SystemExit):
                        self.run_pilot("--synthetic-confirmed", key=key)
            gateway.assert_not_called()

    def test_health_failure_never_calls_flutter(self):
        with patch.object(pilot, "require_auth_gateway", side_effect=SystemExit("503")):
            with patch.object(pilot.shutil, "which") as flutter:
                with self.assertRaisesRegex(SystemExit, "503"):
                    self.run_pilot("--synthetic-confirmed")
                flutter.assert_not_called()

    def test_preflight_only_uses_health_without_artifact_or_flutter(self):
        with patch.object(pilot, "require_auth_gateway") as gateway:
            with patch.object(pilot.shutil, "which") as flutter:
                self.run_pilot("--synthetic-confirmed", "--preflight-only")
                gateway.assert_called_once_with("sb_publishable_fixture_only")
                flutter.assert_not_called()


if __name__ == "__main__":
    unittest.main()
