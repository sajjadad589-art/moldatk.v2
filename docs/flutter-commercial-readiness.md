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
| Owner UI, subscriber operations, settings and legacy parity | 18 | 14 | Native workflows and synthetic demo; real add/edit/line/service operations, deletion, complete legacy parity, accessibility and device review outstanding. |
| Billing, payment, reversal, cashbox and reports | 22 | 15 | Domain tests, fixture SQL, payment recovery and staging UI; hosted atomic financial acceptance, paid-tariff policy, lump-settlement dispatch/reversal, historical/annual accounting and cross-client concurrency remain open. |
| Durable storage, offline work, sync and migration | 13 | 7 | Encrypted subscriber cache, recovery journal, snapshot tests, separate synthetic demo persistence; actual offline financial capture/authorization and conflict-safe outbox, migration and restore rehearsal remain open. |
| Receipts and printing | 7 | 4 | Validated receipt payloads and Android SUNMI diagnostics; physical paper, RTL and disconnect/retry, actual confirmed receipt output and supported iOS printing path to verify. |
| Platform administration, notifications and portal | 8 | 3 | Role model and local admin previews; authenticated account/renewal/payment workflows, portal and notifications parity and server authorization outstanding. |
| Release, deployment, device acceptance and operations | 10 | 3 | Prior engineering Android launch and iOS simulator builds; hosted environment, monitored deployment, backup/restore, rollback, signed AAB/IPA, distribution accounts, store approvals and pilot acceptance outstanding. |
| Total | 100 | 62 | Not approved for commercial release. |

Current estimate: around 60–65%, with 62/100 as the tracking baseline.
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
