import unittest
from staging_readonly_acceptance import config, require_denied, Rejected, verify


def sample_env():
    env = {"STAGING_PROJECT_REF": "abcdefghijklmnopqrst",
           "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_fixture",
           "MOLDATK_SYNTHETIC_ONLY": "yes"}
    for label, gen, sub in (
        ("A", "11111111-1111-4111-8111-111111111111",
         "77777777-7777-4777-8777-777777777777"),
        ("B", "22222222-2222-4222-8222-222222222222",
         "88888888-8888-4888-8888-888888888888"),
    ):
        env.update({"MOLDATK_TEST_" + label + "_" + k: v for k, v in {
            "IDENTIFIER": label, "SECRET": "fixture", "GENERATOR": gen,
            "SUBSCRIBER": sub,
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
                return 200, [{"id": self.env["MOLDATK_TEST_" + label + "_SUBSCRIBER"],
                              "generator_id": gen}]
        return 200, []


def collector_env():
    env = sample_env()
    env["MOLDATK_COLLECTOR_CHECK"] = "yes"
    env.update({"MOLDATK_TEST_COLLECTOR_" + k: v for k, v in {
        "IDENTIFIER": "C", "SECRET": "fixture",
        "ALLOWED_SUBSCRIBER": "33333333-3333-4333-8333-333333333333",
        "DENIED_SUBSCRIBER": "44444444-4444-4444-8444-444444444444",
        "ALLOWED_LINE": "55555555-5555-4555-8555-555555555555",
        "DENIED_LINE": "66666666-6666-4666-8666-666666666666",
    }.items()})
    return env


class CollectorFixture(Fixture):
    def __init__(self, line_leak=False, missing_row=False):
        super().__init__()
        self.env = collector_env()
        self.line_leak = line_leak
        self.missing_row = missing_row

    def call(self, path, token=None, body=None):
        gen = self.env["MOLDATK_TEST_A_GENERATOR"]
        if path == "/functions/v1/moldatk-auth" and body["identifier"] == "C":
            return 200, {"ok": True, "accessToken": "C", "account": {
                "role": "collector", "generatorId": gen, "userId": "C"}}
        if path.startswith("/rest/v1/rpc/") and token == "C":
            return super().call(path, "A", body)
        for label in ("ALLOWED", "DENIED"):
            subscriber = self.env["MOLDATK_TEST_COLLECTOR_" + label + "_SUBSCRIBER"]
            line = self.env["MOLDATK_TEST_COLLECTOR_" + label + "_LINE"]
            if subscriber in path:
                if self.missing_row and label == "DENIED":
                    return 200, []
                if token == "A" or (token == "C" and
                                    (label == "ALLOWED" or self.line_leak)):
                    return 200, [{"id": subscriber, "generator_id": gen, "line_id": line}]
                return 200, []
        return super().call(path, token, body)


class ReusedIdentityFixture(Fixture):
    def call(self, path, token=None, body=None):
        status, result = super().call(path, token, body)
        if path == "/functions/v1/moldatk-auth" and body["identifier"] == "B":
            result["account"]["userId"] = "A"
        if path == "/auth/v1/user" and token == "B":
            result["id"] = "A"
        return status, result


class NeverCallFixture:
    def call(self, *args, **kwargs):
        raise AssertionError("Invalid fixtures must be rejected before network access")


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

    def test_invalid_fixture_rejected_before_network(self):
        for key, value in (
            ("MOLDATK_TEST_A_GENERATOR", "-" * 36),
            ("MOLDATK_TEST_A_SUBSCRIBER", "not-a-uuid"),
            ("MOLDATK_TEST_B_IDENTIFIER", " a "),
            ("MOLDATK_TEST_B_SUBSCRIBER",
             "77777777-7777-4777-8777-777777777777"),
        ):
            with self.subTest(key=key):
                env = sample_env()
                env[key] = value
                with self.assertRaises(Rejected):
                    verify(NeverCallFixture(), env)

    def test_reused_identity_is_failure(self):
        with self.assertRaises(Rejected):
            verify(ReusedIdentityFixture(), sample_env())

    def test_leak_is_failure(self):
        with self.assertRaises(Rejected):
            verify(Fixture(leak=True), sample_env())

    def test_collector_assigned_and_unassigned_lines(self):
        verify(CollectorFixture(), collector_env())

    def test_collector_line_leak_is_failure(self):
        with self.assertRaises(Rejected):
            verify(CollectorFixture(line_leak=True), collector_env())

    def test_missing_denied_fixture_is_not_proof_of_isolation(self):
        with self.assertRaises(Rejected):
            verify(CollectorFixture(missing_row=True), collector_env())

    def test_partial_collector_configuration_rejected(self):
        env = collector_env()
        del env["MOLDATK_TEST_COLLECTOR_DENIED_LINE"]
        with self.assertRaises(Rejected):
            verify(CollectorFixture(), env)

    def test_unexpected_response_not_denial(self):
        with self.assertRaises(Rejected):
            require_denied(200, {"error": "unexpected"})
        with self.assertRaises(Rejected):
            require_denied(500, [])


if __name__ == "__main__":
    unittest.main()
