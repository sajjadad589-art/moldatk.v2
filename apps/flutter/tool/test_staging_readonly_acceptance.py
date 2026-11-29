import unittest
from staging_readonly_acceptance import config, require_denied, Rejected, verify


def sample_env():
    env = {"STAGING_PROJECT_REF": "abcdefghijklmnopqrst",
           "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_fixture",
           "MOLDATK_SYNTHETIC_ONLY": "yes"}
    for label, gen in (("A", "11111111-1111-4111-8111-111111111111"),
                       ("B", "22222222-2222-4222-8222-222222222222")):
        env.update({"MOLDATK_TEST_" + label + "_" + k: v for k, v in {
            "IDENTIFIER": label, "SECRET": "fixture", "GENERATOR": gen,
            "SUBSCRIBER": label,
        }.items()})
    return env


class Fixture:
    def __init__(self, leak=False):
        self.leak = leak
        self.env = sample_env()

    def call(self, path, token=None, body=None):
        if path == "/functions/v1/moldatk-auth":
            label = body["identifier"]
            gen = self.env["MOLDATK_TEST_" + label + "_GENERATOR"]
            return 200, {"ok": True, "accessToken": label, "account": {
                "role": "generator_admin", "generatorId": gen, "userId": label}}
        if path == "/auth/v1/user":
            return 200, {"id": token}
        if path.startswith("/rest/v1/rpc/"):
            return 200, {"ok": True, "accessActive": True,
                         "generator": {"id": self.env["MOLDATK_TEST_" + token + "_GENERATOR"]},
                         "serverNow": "2026-11-29T00:00:00Z", "subscription": {
                             "startsAt": "2026-11-01T00:00:00Z",
                             "endsAt": "2026-12-01T00:00:00Z"}}
        if token is None:
            return 200, []
        for label in ("A", "B"):
            gen = self.env["MOLDATK_TEST_" + label + "_GENERATOR"]
            if gen in path and (token == label or self.leak):
                return 200, [{"id": label, "generator_id": gen}]
        return 200, []


class Tests(unittest.TestCase):
    def test_production_blocked(self):
        env = sample_env()
        env["STAGING_PROJECT_REF"] = "adluynhkikoodjljoxeu"
        with self.assertRaises(Rejected):
            config(env)

    def test_service_key_and_missing_attestation_blocked(self):
        env = sample_env()
        env["SUPABASE_PUBLISHABLE_KEY"] = "sb_secret_fixture"
        with self.assertRaises(Rejected):
            config(env)
        env = sample_env()
        del env["MOLDATK_SYNTHETIC_ONLY"]
        with self.assertRaises(Rejected):
            config(env)

    def test_owners_isolated(self):
        verify(Fixture(), sample_env())

    def test_leak_is_failure(self):
        with self.assertRaises(Rejected):
            verify(Fixture(leak=True), sample_env())

    def test_unexpected_response_not_denial(self):
        with self.assertRaises(Rejected):
            require_denied(200, {"error": "unexpected"})
        with self.assertRaises(Rejected):
            require_denied(500, [])


if __name__ == "__main__":
    unittest.main()
