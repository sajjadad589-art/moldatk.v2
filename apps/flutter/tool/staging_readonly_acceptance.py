"""Read-only acceptance for a deliberately provisioned, synthetic-only staging project.

No production access, creation, migrations, real customer data or financial writes.
Credentials are supplied only through environment variables. No tokens are logged.
"""
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime

PRODUCTION = "adluynhkikoodjljoxeu"
UUID_PATTERN = r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}"


class Rejected(Exception):
    pass


def require(condition, label):
    if not condition:
        raise Rejected(label)


def config(env):
    ref = env.get("STAGING_PROJECT_REF", "")
    key = env.get("SUPABASE_PUBLISHABLE_KEY", "")
    require(re.fullmatch(r"[a-z0-9]{20}", ref) and ref != PRODUCTION,
            "Independent staging project required")
    require(re.fullmatch(r"sb_publishable_[A-Za-z0-9_-]+", key),
            "Staging publishable key required")
    require(env.get("MOLDATK_SYNTHETIC_ONLY") == "yes",
            "Explicit synthetic-only staging attestation required")
    return "https://" + ref + ".supabase.co", key


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


class Client:
    def __init__(self, base, key):
        self.base = base
        self.key = key
        self.opener = urllib.request.build_opener(NoRedirect())

    def call(self, path, token=None, body=None):
        headers = {"apikey": self.key, "Accept": "application/json"}
        if token:
            headers["Authorization"] = "Bearer " + token
        data = None
        if body is not None:
            data = json.dumps(body).encode()
            headers["Content-Type"] = "application/json"
        request = urllib.request.Request(self.base + path, data=data, headers=headers)
        try:
            with self.opener.open(request, timeout=20) as response:
                status, raw = response.status, response.read(1048577)
        except urllib.error.HTTPError as response:
            status, raw = response.code, response.read(1048577)
        require(len(raw) <= 1048576, "Oversized response")
        require(status in (200, 201, 400, 401, 403), "Unexpected HTTP status")
        try:
            result = json.loads(raw)
        except (ValueError, UnicodeError):
            raise Rejected("Invalid JSON response") from None
        return status, result


def login(client, identifier, secret):
    status, data = client.call("/functions/v1/moldatk-auth", body={
        "action": "password-login", "identifier": identifier, "secret": secret,
    })
    require(status == 200 and isinstance(data, dict) and data.get("ok") is True,
            "Synthetic login rejected")
    token, account = data.get("accessToken"), data.get("account")
    require(isinstance(token, str) and bool(token) and isinstance(account, dict),
            "Invalid login contract")
    status, identity = client.call("/auth/v1/user", token)
    require(status == 200 and isinstance(identity, dict) and
            identity.get("id") == account.get("userId") and bool(account.get("userId")),
            "Authenticated identity mismatch")
    return token, account


def subscriber_query(generator, subscriber, *, include_line=False):
    query = urllib.parse.urlencode({
        "select": "id,generator_id,line_id" if include_line else "id,generator_id",
        "generator_id": "eq." + generator,
        "id": "eq." + subscriber,
        "limit": "2",
    })
    return "/rest/v1/generator_subscribers?" + query


def access(client, token, expected, active):
    status, data = client.call("/rest/v1/rpc/get_my_subscription_access_state", token, {})
    require(status == 200 and isinstance(data, dict) and data.get("ok") is True
            and isinstance(data.get("generator"), dict)
            and data["generator"].get("id") == expected
            and data.get("accessActive") is active, "Subscription decision mismatch")
    if active:
        try:
            now = datetime.fromisoformat(data["serverNow"].replace("Z", "+00:00"))
            sub = data["subscription"]
            start = datetime.fromisoformat(sub["startsAt"].replace("Z", "+00:00"))
            end = datetime.fromisoformat(sub["endsAt"].replace("Z", "+00:00"))
            require(start <= now < end and now.tzinfo is not None, "Invalid access period")
        except (KeyError, TypeError, ValueError, AttributeError):
            raise Rejected("Invalid access timestamps") from None


def require_denied(status, rows):
    require(status in (401, 403) or (status == 200 and rows == []),
            "Foreign or anonymous row visible")


def collector_config(env, cases):
    """Require explicit synthetic fixtures; no account creation or writes."""
    mode = env.get("MOLDATK_COLLECTOR_CHECK", "no")
    require(mode in ("yes", "no"), "Invalid collector check mode")
    names = ("IDENTIFIER", "SECRET", "ALLOWED_SUBSCRIBER",
             "DENIED_SUBSCRIBER", "ALLOWED_LINE", "DENIED_LINE")
    values = [env.get("MOLDATK_TEST_COLLECTOR_" + name, "") for name in names]
    if mode == "no":
        require(not any(values), "Collector fixtures require explicit check mode")
        return None
    require(all(values), "Complete synthetic collector fixtures required")
    ident, secret, allowed, denied, allowed_line, denied_line = values
    for value in (allowed, denied, allowed_line, denied_line):
        require(re.fullmatch(UUID_PATTERN, value),
                "Invalid collector fixture UUID")
    require(allowed != denied and allowed_line != denied_line,
            "Distinct subscriber and line fixtures required")
    require(ident.strip().casefold() not in
            (cases[0][0].strip().casefold(), cases[1][0].strip().casefold()),
            "Distinct collector required")
    return values


def verify_collector(client, cases, owner_tokens, values):
    ident, secret, allowed, denied, allowed_line, denied_line = values
    gen = cases[0][2]
    # Verify both fixtures really exist under owner A on distinct lines.
    for subscriber, line in ((allowed, allowed_line), (denied, denied_line)):
        status, rows = client.call(subscriber_query(gen, subscriber, include_line=True),
                                   owner_tokens[0][0])
        require(status == 200 and rows == [
            {"id": subscriber, "generator_id": gen, "line_id": line}
        ], "Collector fixture row or line mismatch")
    token, account = login(client, ident, secret)
    require(account.get("role") == "collector" and account.get("generatorId") == gen
            and all(account.get("userId") != prior[1] and token != prior[0]
                    for prior in owner_tokens),
            "Collector identity or tenant mismatch")
    access(client, token, gen, True)
    status, rows = client.call(subscriber_query(gen, allowed, include_line=True), token)
    require(status == 200 and rows == [
        {"id": allowed, "generator_id": gen, "line_id": allowed_line}
    ], "Assigned synthetic row not visible")
    require_denied(*client.call(subscriber_query(gen, denied, include_line=True), token))
    require_denied(*client.call(subscriber_query(cases[1][2], cases[1][3]), token))
    print("PASS: collector assigned line, unassigned line and foreign tenant isolation")


def verify(client, env):
    cases = []
    for label in ("A", "B"):
        values = [env.get("MOLDATK_TEST_" + label + "_" + name, "")
                  for name in ("IDENTIFIER", "SECRET", "GENERATOR", "SUBSCRIBER")]
        require(all(values), "Synthetic owner credentials and row IDs required")
        ident, secret, gen, sub = values
        require(re.fullmatch(UUID_PATTERN, gen), "Invalid generator ID")
        require(re.fullmatch(UUID_PATTERN, sub), "Invalid subscriber ID")
        cases.append((ident, secret, gen, sub))
    require(cases[0][2] != cases[1][2], "Two distinct synthetic tenants required")
    require(cases[0][3] != cases[1][3], "Two distinct synthetic subscribers required")
    require(cases[0][0].strip().casefold() != cases[1][0].strip().casefold(),
            "Two distinct owner credentials required")
    collector = collector_config(env, cases)
    owner_tokens = []
    for index, (ident, secret, gen, sub) in enumerate(cases):
        token, account = login(client, ident, secret)
        require(account.get("role") == "generator_admin"
                and account.get("generatorId") == gen, "Owner scope mismatch")
        require(all(account["userId"] != prior[1] and token != prior[0]
                    for prior in owner_tokens), "Owner identity or token reused")
        owner_tokens.append((token, account["userId"]))
        access(client, token, gen, True)
        status, rows = client.call(subscriber_query(gen, sub), token)
        require(status == 200 and rows == [{"id": sub, "generator_id": gen}],
                "Known synthetic row not visible")
        foreign = cases[1 - index]
        require_denied(*client.call(subscriber_query(foreign[2], foreign[3]), token))
        require_denied(*client.call(subscriber_query(gen, sub)))
        print("PASS: owner " + ("A" if index == 0 else "B") +
              " identity, active access, own row, foreign and anonymous denial")
    if collector is not None:
        verify_collector(client, cases, owner_tokens, collector)
    else:
        print("NOT VERIFIED: collector line permissions (fixtures not configured)")
    print("PASS: read-only synthetic staging acceptance (limited scope)")


def main():
    try:
        base, key = config(os.environ)
        verify(Client(base, key), os.environ)
    except Rejected as exc:
        print("FAIL: " + str(exc), file=sys.stderr)
        return 1
    except Exception:
        print("FAIL: staging transport or contract error (details withheld)", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
