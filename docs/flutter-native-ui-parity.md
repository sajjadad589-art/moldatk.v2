# Native UI parity – first increment

Reference: main commit 8c20d2e7320a388ce8f1d72cbc922723a47f7453, src/components/LoginView.tsx and public/brand/moldatk-mark.svg.

The read-only iOS/Android preview uses the original dark account selection, add-account and password screens. The native mark reproduces the source geometry/colors. Successful authorized operator logins may save only identifier, display name and role label in encrypted storage; no passwords or tokens are saved by the account-card store. The identifier screen advances locally; the final login requires existing server authorization. No Face ID, super-admin portal, legal links, complete dashboard parity or writable capability is claimed. Supabase quota restrictions prevent live acceptance. This is not a production release.

Regression coverage: card metadata is isolated by project, duplicate identifiers are merged, saved cards require a secret, and submission uses the existing sign-in callback. On backgrounding, entered secrets are cleared and password visibility resets. Widget tests are required to pass in CI before claiming a working build. These do not constitute live authentication acceptance.

Owner dashboard increment: shared native rings, quick actions, cashbox and monthly amount follow MobileDashboard.tsx. Staging reads are explicitly refreshed using existing authorized monthly report and cashbox readers. Missing values are dashes, not zero. Financial figures are a monthly projection, not a claim of full legacy accounting parity. The discount aggregate is not yet connected. The development-only dashboard fixture is entirely synthetic and has no network gateway; the iOS smoke test navigates to it for screenshot evidence. Subscriber status filtering, ad carousel, full bottom navigation, super-admin, and native production release remain incomplete.

Native staging navigation increment: home, subscriber list, quick add, monthly reports and settings use the existing authorized workflows, in the legacy tab order. Generator monitor is disabled until its original functionality is ported; navigation cannot interrupt an in-flight financial operation. This is a staging integration, not yet enabled in the installed read-only build.

User-approved navigation revision: remove the separate reports tab; rename More to Settings with a gear icon; provide Reports and tariff/cabinet settings inside the Settings menu. Monthly reports remain owner-only and use the same authenticated report workflow. No database changes.

Subscriber list increment: restores compact navy cards, clearable search by name, phone, code and line, loaded-line chips, and a verified exemption filter. Search/filter counts explicitly refer to loaded records; ordinary amounts remain unavailable rather than showing fabricated zeros. Full paid/partial/unpaid classification and confirmed balances require the authoritative monthly ledger projection. The existing authorized detail callback and pagination remain unchanged.
