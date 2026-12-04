import base64
import json
import os
import unittest
from unittest.mock import patch

from build_staging import build_defines


class SharedStagingConfigTest(unittest.TestCase):
    host = "moldatk-stage-api.codunia.com"

    def config(self, **values):
        with patch.dict(os.environ, values, clear=True):
            return build_defines()

    def legacy_key(self, role):
        payload = base64.urlsafe_b64encode(
            json.dumps({"role": role}).encode()
        ).decode().rstrip("=")
        return f"e30.{payload}.c2ln"

    def test_self_hosted(self):
        for key in ("sb_publishable_fixture", self.legacy_key("anon")):
            args = self.config(STAGING_API_HOST=self.host, SUPABASE_PUBLISHABLE_KEY=key)
            self.assertIn("--dart-define=ENABLE_SELF_HOSTED_STAGING=true", args)
            self.assertIn(f"--dart-define=SUPABASE_URL=https://{self.host}", args)
            self.assertFalse(any("WRIT" in x or "PRODUCTION" in x for x in args))

    def test_rejects_privileged_key(self):
        for key in (self.legacy_key("service_role"), "sb_secret_fixture", ""):
            with self.assertRaises(SystemExit):
                self.config(STAGING_API_HOST=self.host, SUPABASE_PUBLISHABLE_KEY=key)

    def test_rejects_wrong_host(self):
        for host in ("cloud.codunia.com", self.host + ".evil.example", self.host + ":443", "http://" + self.host):
            with self.assertRaises(SystemExit):
                self.config(STAGING_API_HOST=host, SUPABASE_PUBLISHABLE_KEY="sb_publishable_fixture")

    def test_rejects_ambiguous_target(self):
        with self.assertRaises(SystemExit):
            self.config(STAGING_API_HOST=self.host, STAGING_PROJECT_REF="abcdefghijklmnopqrst",
                        SUPABASE_PUBLISHABLE_KEY="sb_publishable_fixture")

    def test_hosted_compatibility(self):
        args = self.config(STAGING_PROJECT_REF="abcdefghijklmnopqrst",
                           SUPABASE_PUBLISHABLE_KEY="sb_publishable_fixture")
        self.assertIn("--dart-define=SUPABASE_URL=https://abcdefghijklmnopqrst.supabase.co", args)

    def test_rejects_production_ref(self):
        with self.assertRaises(SystemExit):
            self.config(STAGING_PROJECT_REF="adluynhkikoodjljoxeu",
                        SUPABASE_PUBLISHABLE_KEY="sb_publishable_fixture")


if __name__ == "__main__":
    unittest.main()
