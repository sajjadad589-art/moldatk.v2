# Overnight Flutter work — 11 December 2026
Scope: isolated `codex/moldatk-flutter-next` from `b5e7b3b`; real users, production settings and release tracks untouched.
- Verified baseline: 229 local Flutter tests including rendering (test-only Linux system SQLite setting and synthetic gateway), 9 Python pilot tooling tests. Native screenshot harness did not alter the application source.
- Collector starting page was nearly empty. Added read-only shortcuts to the existing authorized subscriber list and account settings. No access to owner-only balances, reversals, reports, or new financial actions was added.
- Targeted widget checks: 2 passed (collector authorized navigation and owner Settings during quiet 15-second authorization checks), in isolated local Flutter. Physical-device install/upgrade, full payment flow and APK packaging remain unverified.
- Play release requirements captured in [release gate](flutter-play-release-gate.md); not passed yet.
- Hourly milestone ledger (count only verified work): 1 audit baseline = done; 2 collector UI = done; 3 owner regression = done; 4 physical QR/update = open; 5 expanded page/auth regressions = open; 6 synthetic end-to-end payment resilience = open; 7 APK build and verified install = open; 8 device smoke/hand-off = open. 3/8 for this work plan, not a commercial-completion percentage.
