# Moldatk 0.1.0 Maram recovery branch
The base is `768ca265fd30af384180b40e6ef5b6c8008d8109`. Do not replace or redesign the reference screens when recovering their live data path. The reference offline dashboard uses a synthetic ledger; it is not currently the same screen as the authenticated staging shell.

This branch adds the existing GitHub Maram staging configuration to the 0.1.0 baseline. Its Android read pilot is a separate debug application, `com.mwaldatk.app.maram010`. It cannot replace an installed reference APK. The builder rejects an unconfirmed database, privileged/invalid client keys, redirects, and an unavailable Auth gateway. No hosted source configuration, data, or files are needed. Do not use it against production.

## Before testing
1. Provision a fresh, isolated synthetic-only Maram database. GitHub's incremental migrations do not bootstrap an empty database alone; do not run review SQL or fixture wrappers blindly.
2. Register the dedicated staging domain and configure HTTPS. Verify Maram authentication and tenant isolation with two synthetic tenants, keeping the existing publication untouched.
3. Supply the staging public key in `MOLDATK_MARAM_PUBLISHABLE_KEY` and run `python3 tool/build_maram_010_pilot.py --synthetic-confirmed` from `apps/flutter` on a machine with the pinned Flutter 3.38.5 and Android SDK.
4. This is an initial gated read pilot, not QR activation or release. Complete the single-use device QR flow, wire the preserved dashboard to the authorized staging service, add persistent browser storage with a real PWA start point, and verify bidirectional sync with offline/reconnect and tenant isolation before enabling writes or signing for release.
