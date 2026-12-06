# Connected pilot release gate

Version 0.1.0+1 remains the baseline; the separate Maram pilot branch contains payment synchronization work. The Android connected build uses package com.mwaldatk.app.maram and does not replace an installed production app.

Before enabling automatic builds, confirm on the server that moldatk-stage-api.codunia.com points to an isolated synthetic-only database, with valid public HTTPS, proper Auth and RPC deployment, and tenant isolation. Set repository variable MOLDATK_MARAM_SYNTHETIC_CONFIRMED to true only after this confirmation, and repository secret MOLDATK_MARAM_PUBLISHABLE_KEY to the corresponding anon/publishable client key, never service-role. The workflow skips until confirmation; the build script rejects wrong key shapes and fails if Auth preflight does not return the expected health response.

Run the manual connected-device acceptance in maram-two-device-sync-pilot.md and maram-pwa-apk-acceptance.md for each candidate. A successful compilation or health response is not evidence that synchronization or financial operations work. Test only synthetic balances and records. Do not merge or replace the legacy PWA until the Flutter web and pilot branches have been reconciled and the browser uses the same validated endpoint. No production data migration or release signing occurs in this workflow.
