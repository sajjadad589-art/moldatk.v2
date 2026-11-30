# Native UI parity – first increment

Reference: main commit 8c20d2e7320a388ce8f1d72cbc922723a47f7453, src/components/LoginView.tsx and public/brand/moldatk-mark.svg.

The read-only iOS/Android preview uses the original dark account selection, add-account and password screens. The native mark reproduces the source geometry/colors. Successful authorized operator logins may save only identifier, display name and role label in encrypted storage; no passwords or tokens are saved by the account-card store. The identifier screen advances locally; the final login requires existing server authorization. No Face ID, super-admin portal, legal links, complete dashboard parity or writable capability is claimed. Supabase quota restrictions prevent live acceptance. This is not a production release.

Regression coverage: card metadata is isolated by project, duplicate identifiers are merged, saved cards require a secret, and submission uses the existing sign-in callback. On backgrounding, entered secrets are cleared and password visibility resets. Widget tests are required to pass in CI before claiming a working build. These do not constitute live authentication acceptance.
