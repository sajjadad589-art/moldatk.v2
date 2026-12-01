# Moldatk Flutter V2 release acceptance

This checklist distinguishes implementation from verified production readiness.

| Gate | Current evidence / outstanding acceptance |
|---|---|
| Native build and code quality | CI on the Flutter branch; a green debug build does not validate a signed store release. |
| Authorization and tenant isolation | Session unit tests and isolated Postgres/PostgREST JWT fixture tests; repeat with actual staging Auth, RLS, revoked users, expired subscriptions and collector permissions. |
| Subscriber operations | Verify add, name/phone edit, line move, duplicate handling, service changes, deletion policy and parity with the current app. |
| Financial operations | Verify collection, partial allocation, reversal, interrupted reply/retry, receipt integrity and legacy-client concurrent sync in separate staging. |
| Cashbox / reports | Read-only cashbox and monthly account projection; validate cashbox reset policy, annual report reset markers, all ledger coverage, and historical accounting parity. |
| Device storage | Persistent encrypted SQLite subscriber snapshot with online access checks. Full offline authorization and offline financial capture remain unimplemented; do not advertise them. |
| SUNMI | Debug-only watermarked staging receipts and hardware diagnostic; verify Arabic RTL, paper width, line breaks, service disconnect, retry and actual paper output on supported devices. |
| UI | Grouped responsive operations, light/dark theme; device visual and accessibility acceptance required. |
| Portal and settings | Confirm cancelled-payment visibility, tariff management, remaining administrative workflows and any existing product features before switching clients. |
| Release | Real staging environment, full migration/RLS review, rollback rehearsal, signed AAB, signing identity and version code verification, target SDK and Play Console review. |

## Safe build paths

- Existing CI debug build: development bootstrap, no production credentials.
- Local read-only staging build: `apps/flutter/tool/build_staging.py`. Requires an independently configured staging project and its publishable key.
- Write and printer flags: disabled by default. Only enable for isolated staging after hosted endpoint and hardware acceptance setup.
- Production: not enabled, not deployed. No modification of existing React/Capacitor application or live data is required for this checklist.

## Evidence requirement

Record actual workflow run IDs, staging test cases, hardware model and paper result, and the approved migration/rollback plan. Do not equate unit-test count with production readiness. Do not reuse another product's database or incur hosting charges without approval.

## Verified CI evidence — 2026-11-29

- Flutter run 46277132785 at 2fa684f172e8d216015b9b23bbde99bb1089ce45: analyze, 161 tests, debug APK, committed formatting all passed. Artifact 15316488448.
- Isolated SQL/PostgREST run 46275808255 at d6a4975cc46e54a3fc154df0ef375fe4477e6961: passed, including unpaid tariff repricing and authenticated HTTP replay/isolation tests.
- Same-month repricing with any recorded payments remains intentionally blocked. Full parity and actual payment adjustment/reversal policy are not complete.
- New snapshot regression covers reset during persistence and duplicate subscriber pagination; CI pending for this change. Hosted staging credentials, actual SUNMI paper acceptance and signed production AAB have not been verified. Do not publish based on debug artifacts.

## Isolated build hardening

Generated Android variants use com.mwaldatk.app.dev, and release generation is disabled. CI verifies APK package identity, signature validity and emits a SHA-256 checksum. A manual read-only staging workflow requires a separately provisioned project via repository configuration (MOLDATK_STAGING_PROJECT_REF variable and MOLDATK_STAGING_PUBLISHABLE_KEY secret). It does not deploy SQL or enable writes, production access, or publication. New build verification pending. Real staging and device acceptance remain blocking gates.

## CI evidence update — 2026-11-29

- Run 46278251429 at 85a4883b0804a30e0858cd1562f6ef1778cf8736: full CI success including package identity and APK signature verification.
- Run 46278500978 at a0d5e82f1a2d2a2f756b9517f55f0dafa514438a: analysis, 165 tests, APK build, APK identity/signature and artifact upload passed; committed formatting failed on two constructor layouts in sunmi_printer_discovery_test.dart. Applied the CI formatter's exact correction in the next commit; re-verification required.
- No physical printer output verified. A debug APK is not a signed production AAB. The release gate remains closed.

## Android runtime smoke gate

CI now includes an independent emulator job after successful debug build/formatting. It verifies the downloaded checksum, installs the isolated APK, launches the activity, checks its foreground state and process survival, and collects crash/launch diagnostics. No network credentials, real subscriber data, or physical printing. The first emulator run is pending; emulator boot/runtime acceptance does not replace device or hosted staging tests.

- Run 46299413179: android-debug passed, including formatting, analysis, all 169 tests, APK identity and signature. Emulator downloaded and verified the same APK checksum, but failed before installation because sdkmanager was absent from PATH on ubuntu-26.04. Next revision pins ubuntu-24.04 for the smoke runner and discovers the command-line tools by absolute SDK path; emulator acceptance still pending. Artifact 15325771167 remains a verified debug build only.

- Run 46300872605: debug build passed, SDK discovery fixed, emulator connection timed out before installation (exit 124). Next revision reports emulator acceleration and startup logs directly, checks that the emulator process survives, and bounds the device connection wait. Root cause of startup timeout not confirmed; do not claim runtime acceptance.

- Run 46302145168: isolated SQL suite passed including the paid scope regression. Run 46302145254: debug build, formatting, tests, package signature and artifact 15326233835 verified; emulator acceleration usable but startup failed with unknown AVD name and missing AVD registry file. Next revision explicitly shares ANDROID_USER_HOME and ANDROID_AVD_HOME, sets the AVD data path, and checks registry/config and emulator discovery before launch. Re-verification pending. APK is development-only.

## Verified engineering runtime and mobile download

- Run 46302749039 passed all Flutter checks (174 tests), signed debug package verification and Android API 34 emulator installation/foreground/crash smoke. Universal artifact 15327350504. Run 46303521254 passed isolated SQL, including payment/cashbox provenance. Neither is production acceptance.
- New CI step creates a separate development-only ARM64 phone APK, verifies its package, signature, exact native ABI set, checksum and smaller size. Universal APK remains available for x86 emulator verification and compatibility. ARM64 build and actual phone launch still require verification. No hosted staging or production connection was enabled.

- Run 46303973558: universal engineering APK passed tests, identity and signature; artifact 15326849604. Flutter debug --target-platform android-arm64 retained all three native ABIs, so the strict smaller APK check failed. Separate ARM64 job now derives a copy from the verified universal artifact, removes only non-ARM64 libraries and previous signatures, aligns and re-signs it with a disposable engineering key, and checks retained content byte-for-byte, signature, alignment, identity and size. This different signer requires uninstalling the engineering app before switching builds; never uninstall the production app. Universal emulator smoke is independent of ARM64 packaging. ARM64 device testing and new CI results pending.

## Physical phone evidence and local demonstration

User supplied a photograph of the development bootstrap running on a real Android phone (2026-11-29). Startup is visually confirmed for that installed build; no authenticated operation or SUNMI paper output verified. Added an explicitly labelled, development-only local sample payment screen using the real pure PaymentPlan oldest-first calculation. It contains only hardcoded invoices and in-memory simulated receipts, resets on navigation/restart, has no server, auth, real subscriber access, printing or storage. This is not hosted staging or full application acceptance. New widget tests pending. Staging still requires an independent project and verified endpoints.

- Run 46305477343 passed universal Android runtime smoke and ARM64 packaging. Universal 164052630 bytes; ARM64 87051080 bytes. Run 46306006089 passed analysis and formatting but the new payment demo widget test tapped a control outside the 800x600 test viewport. Corrected the test to scroll and require a hit-testable confirmation, and the demo dismisses the keyboard during preview. Re-verification pending. No hosted staging or financial writes.

## Final-stage read-only staging acceptance utility

Run `python3 apps/flutter/tool/staging_readonly_acceptance.py` only against a separately provisioned synthetic-only project. Set STAGING_PROJECT_REF, SUPABASE_PUBLISHABLE_KEY, MOLDATK_SYNTHETIC_ONLY=yes, and MOLDATK_TEST_A_{IDENTIFIER,SECRET,GENERATOR,SUBSCRIBER}, MOLDATK_TEST_B_{IDENTIFIER,SECRET,GENERATOR,SUBSCRIBER}. Both owners must have distinct tenant IDs and known synthetic subscriber rows. The utility validates owner identity, server subscription dates, own row, foreign row denial and anonymous denial, with no financial writes; it rejects production, secret keys and redirects. Five mock regression cases wired into CI. It is not a migration or full hosted acceptance: collector permissions, revocation, expired accounts, financial write parity, migration/rollback, hardware and production signing remain outstanding. Do not use real credentials or data. Hosted execution requires approved independent project provisioning and synthetic accounts.

## User-selected existing project — limited live read-only preview

User explicitly selected existing molidatk (adluynhkikoodjljoxeu). Metadata-only checks confirmed active project, deployed moldatk-auth v4, authenticated subscription RPC, subscriber SELECT policy scoped by admin/collector line access, and absence of flutter_stage_* RPCs. No live records queried, no schema or financial writes performed. New separate debug-only compile-time preview permits authentication and authorized subscriber list queries through SessionController; it does not render the staging financial UI, does not persist a refresh credential or subscriber cache, and blocks staging RPC transport for the live configuration. It signs out when backgrounded. Normal production configuration remains locked; actual release remains disabled. Only the client publishable key is embedded in the preview workflow. Build and user login/read acceptance pending. The preview does not provide production financial operations or replace hosted synthetic staging acceptance, SUNMI paper testing, or signed release. Existing production app/package stays unchanged.

## Verified engineering acceptance — 2026-11-30

- Android run [46477656347](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46477656347) at `ed28af43cad7b10c088486901629134814dacab0`: 162 Dart files already formatted, static analysis clean, 206 Flutter tests passed. All three jobs passed: universal development APK, isolated ARM64 packaging, Android emulator install/launch and crash diagnostics. Universal artifact 15404919866; ARM64 artifact 15407131481; launch diagnostics 15406688371.
- Live read-only preview run [46477656345](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46477656345) passed at the same commit; artifact 15406927640. This build is distinct from the development sample and is not proof of live login or writable production operations.
- iOS simulator run [46419794707](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46419794707) passed compilation and initial install/launch. Integration test failed at Material navigation because the iOS test helper expected a Cupertino back button; the log also reported a zero-height scroll viewport while the keyboard was active. Commit `c087317d2dc6ddcb108a687ea9681ec57d374728` uses a hit-testable Material BackButton and explicitly dismisses keyboard focus. Re-verification run [46480247186](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46480247186) is pending; do not mark the iOS interaction gate passed yet.
- Production release remains blocked on independent hosted staging acceptance (tenant isolation, revocation, concurrent financial writes and recovery), paid-tariff adjustment policy, physical SUNMI paper output, full offline financial capture, physical iPhone signing/installation and signed store release. No production deployment or live data modification performed in this verification.

## Verified engineering acceptance — 2026-12-01

- At `7054361e64569e8c9f3d70cc03f90f0f8bf61c55`, [Flutter verification 46640707649](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46640707649) passed: nine isolated staging utility tests, formatting, clean static analysis, Flutter tests, debug APK identity and signature, ARM64 packaging and Android emulator install/launch. [Live read-only preview 46640707648](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46640707648) also passed its build. Neither result proves hosted login or financial acceptance.
- Demo journal persistence now rejects stale sequential writer sessions and unexpected external journal edits before acknowledging a financial operation. This is development-only data, not a multi-process lock or a production offline synchronization implementation. Two regression tests added; CI re-verification pending.
- Production gate remains closed: the stopped live backend cannot be used to verify real login; independent hosted synthetic staging, writable financial acceptance, actual SUNMI printout, offline production finance and signed releases remain unverified.

## Platform rollout decision — 2026-12-01

- Android native Flutter APK/AAB is the first launch priority.
- iPhone: installable PWA at launch, subject to authenticated synchronization and storage acceptance. Continue the shared Flutter iOS source and retain on-demand native iOS preview builds, but mark App Store release as coming soon. No paid Apple enrollment or store submission is authorized now.
- Windows: native Flutter desktop EXE after commercial launch; not a Windows PWA.
- All platforms must share an authoritative backend and authorization contract. Neither the local demonstration nor a read-only preview is a production financial client.
- Android offline preview build triggers now cover shared Flutter sources, tests and dependency definitions. The unsigned iOS preview remains available via manual workflow dispatch, rather than consuming a macOS runner after every Android-focused change.
- At `942c2cc93970fffaf68b6ca1cde732fda853c70c`, [run 46717662068](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46717662068) passed static analysis, 244 Flutter tests including next-month debt preview, APK construction, debug signature and package identity checks. The final committed-format gate failed on one missing blank line; ARM64 derivation and emulator smoke were skipped. Applied the exact formatter correction; fresh verification pending. The separate live read-only build passed in run 46717662063.
- Month preview is non-mutating and synthetic; no real month activation or historical debt collection was validated. Production writes, actual backend connectivity, printer hardware, Android release signing and iPhone PWA acceptance remain blocking gates.

## Verified Android baseline — 2026-12-01

- Commit `faf9342e333599634b4094145e127ea431cf04fe`: [verification run 46726618579](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46726618579) succeeded (debug APK, ARM64 derivation and emulator launch); [isolated offline package run 46726618498](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46726618498) succeeded; [live read-only build 46726618242](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46726618242) succeeded. These are not writable production acceptance.
- [Synthetic offline Android ARM64 artifact](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46726618498/artifacts/15531740438): test data only; not a production release.
- Hardened encrypted historical snapshot replacement with SQLite compare-and-swap on the encrypted envelope so a concurrent writer cannot silently replace a changed row. Added concurrent-instance regression test; new verification pending. This does not establish a transactional server snapshot, offline authorization, or financial write synchronization.

## Visual identity separation

User approved preserving the current visual design during functional development, with a dedicated branding pass before commercial release. Shared application theme and core owner dashboard/navigation/monitor colors are now centralized in `apps/flutter/lib/app/moldatk_theme.dart`. This is a visual-only refactor: existing palette, navigation, financial logic and storage remain unchanged. Login-specific styling, launcher assets, typography and native SUNMI receipt rendering still require a separate branding pass. No automatic theme change or production deployment is enabled.

Verified baseline `751f6d256861b5b558d615fe3852d7bfd2fe9b29`: runs 46744969926, 46744969970 and 46744970082 succeeded. New theme refactor verification pending. Hosted writable staging, full production offline finance, physical SUNMI acceptance and signed release remain open.

## Verified Android engineering baseline — 2026-12-01

- Commit `78ed99277f8bb6456a8a9c35063ed8cb831adf02`: [verification run 46747745464](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46747745464) passed 11 synthetic Python acceptance tests, formatting, clean analysis, 255 Flutter tests, Android debug package verification, ARM64 packaging and emulator launch. Offline package run 46747745115 and live read-only build 46747745470 also passed.
- Added a cashbox reset regression for interruption after archiving but before clearing the pending slot; a conflicting reset timestamp must not release the pending request, and an archived command must not be staged again. Existing archive size is bounded before decoding. New verification pending.
- No hosted financial acceptance, physical printer acceptance, offline production financial capture or signed commercial release has been established.

## Collector parity review — 2026-12-02

The legacy `src/CollectorApp.tsx` includes collector totals, tariff, line/search/payment filters, add/edit, collection and receipt printing. Native staging currently exposes only server-authorized subscriber reads and loaded-page search/line filtering. Owner-only navigation is no longer presented to collectors, and the collector home identifies its actual read-only scope. No owner-only financial endpoint was relaxed. Collector-specific authenticated billing, assigned-line enforcement on the server, allowed mutations, receipt verification and printer acceptance remain launch gates; the existing staging isolation script must be run against actual synthetic fixtures. Legacy local totals are not a trusted financial source.

Run 46753283161 passed 262 Flutter tests, but failed committed formatting; the exact formatter patch for subscriber_line_command_test.dart is included. Full validation of the new commit remains pending.
