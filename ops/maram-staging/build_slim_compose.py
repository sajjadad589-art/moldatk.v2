#!/usr/bin/env python3
"""Derive the isolated Moldatk staging Compose from its Coolify service template.

Requires PyYAML. Input and output are local admin files; never commit rendered
Compose or environment secrets. This script only writes a new file, never deploys.
"""
import argparse
from pathlib import Path
import yaml

REMOVED = {"supabase-analytics", "supabase-vector", "supabase-supavisor"}
LIMITS_MIB = {
    "supabase-kong": 256, "supabase-studio": 256, "supabase-db": 640,
    "supabase-rest": 96, "supabase-auth": 128, "realtime-dev": 256,
    "supabase-minio": 224, "minio-createbucket": 48, "supabase-storage": 192,
    "imgproxy": 96, "supabase-meta": 96, "supabase-edge-functions": 384,
}
PRIVATE_AUTH = {
    "GOTRUE_DISABLE_SIGNUP": "true",
    "GOTRUE_EXTERNAL_ANONYMOUS_USERS_ENABLED": "false",
}

def patch_env(service, set_values, remove_prefix=()):
    env = service.get("environment", {})
    if isinstance(env, list):
        env = {str(item).partition("=")[0]: (
            str(item).partition("=")[2] if "=" in str(item) else None
        ) for item in env}
    if not isinstance(env, dict):
        raise ValueError("Unsupported environment format")
    env = {k: v for k, v in env.items() if not k.startswith(remove_prefix)}
    service["environment"] = {**env, **set_values}

def build(compose):
    services = compose.get("services", {})
    if set(services) != REMOVED | set(LIMITS_MIB):
        raise ValueError("Unrecognized Coolify service inventory")
    for name in REMOVED:
        del services[name]
    for name, service in services.items():
        if service.get("ports") or service.get("network_mode") == "host":
            raise ValueError(f"Refusing host port/network on {name}")
        dep = service.get("depends_on")
        if isinstance(dep, dict):
            dep = {k: v for k, v in dep.items() if k not in REMOVED}
        elif isinstance(dep, list):
            dep = [k for k in dep if k not in REMOVED]
        elif dep is not None:
            raise ValueError(f"Unsupported dependency format on {name}")
        if dep:
            if not set(dep).issubset(services):
                raise ValueError(f"Unknown dependency on {name}")
            service["depends_on"] = dep
        else:
            service.pop("depends_on", None)
        if "mem_limit" in service and name != "supabase-edge-functions":
            raise ValueError(f"Conflicting existing RAM cap on {name}")
        if "deploy" in service:
            raise ValueError(f"Review existing deploy configuration on {name}")
        service["mem_limit"] = f"{LIMITS_MIB[name]}m"
    patch_env(services["supabase-auth"], PRIVATE_AUTH)
    patch_env(services["supabase-studio"], {"ENABLED_FEATURES_LOGS_ALL": "false"}, ("LOGFLARE_",))
    return compose

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("input", type=Path)
    p.add_argument("output", type=Path)
    a = p.parse_args()
    original = yaml.safe_load(a.input.read_text(encoding="utf-8"))
    data = build(original)
    with a.output.open("x", encoding="utf-8") as f:
        yaml.safe_dump(data, f, sort_keys=False, allow_unicode=True)
    print(f"Prepared {len(data['services'])} services; RAM caps total {sum(LIMITS_MIB.values())} MiB.")
    print("No deployment performed. Review HTTPS/DNS and resolved Compose before launch.")

if __name__ == "__main__":
    main()
