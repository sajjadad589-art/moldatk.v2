# Moldatk V2 — commercial release readiness

Baseline: 2026-12-01. Evidence reviewed at 5c9c083b01879c56c2e2fe4ef9ee0af88eb9a7d5.
This is a conservative engineering estimate, not an audited completion
measurement or an approved release. The proposed weights remain fixed unless
the product scope is explicitly changed. A green demo or debug build alone
cannot close a commercial acceptance gate.

| Workstream | Weight | Estimated earned | Evidence and open work |
|---|---:|---:|---|
| Architecture, shared mobile foundation, quality automation | 10 | 9 | Flutter RTL shell, isolated environments, Android/iOS engineering pipelines and regression suite; current UI regression and verified final builds outstanding. |
| Authentication, permissions, subscription and tenant security | 12 | 7 | Session/role and JWT fixture validation, limited live read-only path; hosted staging auth/RLS, revoked and expired users, collector permissions, account switching and existing biometric/passkey behavior remain to verify. |
| Owner UI, subscriber operations, settings and legacy parity | 18 | 15 | Native workflows and synthetic demo; real add/edit/line/service operations, deletion, complete legacy parity, accessibility and device review outstanding. |
| Billing, payment, reversal, cashbox and reports | 22 | 15 | Domain tests, fixture SQL, payment recovery and staging UI; hosted atomic financial acceptance, paid-tariff policy, lump-settlement dispatch/reversal, historical/annual accounting and cross-client concurrency remain open. |
| Durable storage, offline work, sync and migration | 13 | 7 | Encrypted subscriber cache, recovery journal, snapshot tests, separate synthetic demo persistence; actual offline financial capture/authorization and conflict-safe outbox, migration and restore rehearsal remain open. |
| Receipts and printing | 7 | 4 | Validated receipt payloads and Android SUNMI diagnostics; physical paper, RTL and disconnect/retry, actual confirmed receipt output and supported iOS printing path to verify. |
| Platform administration, notifications and portal | 8 | 3 | Role model and local admin previews; authenticated account/renewal/payment workflows, portal and notifications parity and server authorization outstanding. |
| Release, deployment, device acceptance and operations | 10 | 3 | Prior engineering Android launch and iOS simulator builds; hosted environment, monitored deployment, backup/restore, rollback, signed AAB/IPA, distribution accounts, store approvals and pilot acceptance outstanding. |
| Total | 100 | 63 | Not approved for commercial release. |

Current estimate: around 60–65%, with 63/100 as the current tracking score (original baseline 62/100).
The preceding Android offline-preview run 46637369157 had 231 of 232
tests passing; its Android package job failed at the remaining UI test.
The current correction at 5c9c083b01879c56c2e2fe4ef9ee0af88eb9a7d5 has not yet been confirmed.
At the time of review, runs 46637841499, 46637841634 and 46637841419
were still in progress. Record actual results, not predicted success.

## Definition of 100%

- Every required existing commercial feature has a documented parity check
  and passing acceptance test, including any owner/collector/platform-admin
  roles and platform-specific behavior. Upcoming-only legacy monitor functions
  do not become new mandatory scope without product approval.
- A separate authorized synthetic staging environment proves tenant isolation,
  subscription enforcement, financial correctness, idempotency, cancellation,
  concurrency, interrupted writes, reconciliation and data recovery.
- Production offline behavior is verified, including encryption, authorization,
  queued operation integrity and conflict resolution as required by scope.
- Actual Android and iPhone devices pass the agreed workflows and printer
  acceptance on supported hardware. No sample receipts count as live receipts.
- Migration, backups, restore and rollback are rehearsed; production deployment
  configuration, monitoring, support and security review are accepted.
- Signing identities, version codes, Android/iOS release artifacts and the
  intended commercial distribution channel are approved and tested. Where
  Play/App Store publication is required, account verification and submission
  acceptance are included.
- Pilot acceptance and explicit production go/no-go recorded. No real financial
  writes or production migration until authorized and the relevant gates pass.

Update points only with verifiable implementation or acceptance evidence.
Record remaining gaps and workflow IDs on each substantive progress review.
The weights are an engineering judgment, not a guarantee of remaining time.
See [release acceptance](flutter-release-acceptance.md),
[mobile parity](flutter-mobile-parity.md) and
[native UI parity](flutter-native-ui-parity.md) for evidence.

## Verified navigation regression update — 2026-12-01

- Code revision `a57f004f7d6cea7f4a500db080970e2befc46903` constrains the central add button in
  the shared bottom bar, preventing it from occupying the owner body.
- Android offline package run [46639781861](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46639781861),
  M01 run [46639782057](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46639782057),
  and read-only preview run [46639781816](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46639781816):
  Flutter test steps succeeded in the Android jobs, including the owner
  collection/receipt/reversal UI regression and the new navigation size
  regression. Static analysis passed. Offline Android formatting passed.
- Compilation, artifact verification, emulator launch and iOS acceptance
  are not yet complete. No production connection or release is approved.
- Award one additional owner UI/parity point for the verified UI regression.
  All other weights and scores remain unchanged.

### Next commercial work sequence

1. Finish both package builds and verify signatures, checksums, artifacts
   and runtime smoke; do not keep changing passing UI source during builds.
2. Reconcile the current legacy schema and authentication/authorization
   contract with staging fixture SQL and client commands. Inventory actual
   hosted endpoints before any deploy; do not deploy fixture-only functions.
3. Provision or restore a separately authorized staging service; verify
   two-tenant isolation and auth before enabling synthetic financial writes.
4. Exercise billing/reversal/reset and replay/concurrency, including
   parity with legacy receipts, paid-tariff policy and negotiated settlement.
5. Complete production offline outbox, admin/notification integration,
   device/printing acceptance, migration/rollback and signed distribution.

No additional points are credited merely for documenting these tasks.

## Verification checkpoint — 2026-12-02

Commercial engineering estimate: **66/100**. The previous review awarded
64/100 after the navigation regression. The isolated collector authorization
tests earn one point for authentication and permissions (8/12). Android
packaging and release separation, plus the verified platform builds, earn one
point for release and device operations (4/10). All other scores carry forward.

- The public Android release remains `v1.3.33`. The APK and AAB match the [release](https://github.com/sajjadad589-art/moldatk.v2/releases/tag/v1.3.33) checksums and signing certificate. The APK opened the Arabic sign-in screen on an Android emulator. The AAB passed bundle validation.
- Updated Capacitor Android [run 46762096172](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46762096172) passed its accounting, subscriber QR, subscription, login, Android and release checks and generated a debug APK. Signed-artifact generation and publication are separate manual choices. Publication requires an unused version tag, an increased version code and a passing live portal check.
- Native Flutter [run 46761277212](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46761277212) passed analysis, test suite, APK signature and identity checks, ARM64 packaging and emulator launch. The [isolated SQL/JWT run 46756758372](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46756758372) passed scoped collector collection, status, revocation and concurrent replay tests on synthetic data.
- The old Flutter offline package declared x86_64 through plugin libraries but lacked an x86_64 Flutter engine. The replacement [offline run 46763110867](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46763110867) verified Flutter and SQLite binaries for both x86_64 and ARM64. The downloaded APK matched its checksum, installed on an x86_64 Android emulator and showed monthly and annual reports from Settings using synthetic data.
- The [iPhone PWA preview](https://moldatk-v2-git-codex-moldatk4-android-proj66.vercel.app) booted over HTTPS with an active service worker in an emulated iPhone viewport. A synthetic mobile UI exercise passed Settings → Reports, return navigation, reset-marker filtering and owner-only yearly reset. The native [device build 46762321311](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46762321311) produced a verified unsigned ARM64 IPA.
- iOS [simulator run 46761277274](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46761277274) built the app and passed first launch, then timed out while connecting the Flutter debugger. The simulator-only workflow backports [Flutter's log-stream startup fix](https://github.com/flutter/flutter/pull/193142). [Run 46766353298](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46766353298) reached both tests and passed the Arabic startup and synthetic partial payment scenario. The reports test found the monthly section, then stopped before tapping the annual entry because it was outside the hit-testable viewport. [Run 46769607830](https://github.com/sajjadad589-art/moldatk.v2/actions/runs/46769607830) verifies the updated scroll to hit-testable targets.

The production portal still reports `exceed_edge_functions_invocations_quota`.
The linked projects and repository settings showed no dedicated Moldatk
staging environment. Hosted authorization, financial parity, migration and
rollback, physical Android/iPhone and SUNMI checks, and signed Flutter
distribution remain open. Windows packaging follows the mobile launch.
