# Flutter primary client and legacy retirement — 2026-12-04

Owner decision: Flutter is the primary mobile client for Molidatk V2. No further mobile feature work on legacy React/Capacitor. Codunia Cloud on Maram is the target for production application data, authentication, storage and APIs.

The previous version must be retired only after its dependent services and data are identified. The server operator observed a healthy legacy web container responding on localhost:18080 and two Supabase stacks, with 47 public tables and 3 auth users in moldatk-clean-db-1. These observations do not prove which stack the current clients use, nor complete migration or working login. Keep both database stacks and all volumes intact until verified. Never remove Coolify infrastructure, shared backend functions, storage, or database volumes as part of mobile-client retirement.

## Cutover gates
1. Inventory the deployed web containers and their backend endpoints without disclosing credentials. Archive the old client code and signed artifacts; do not destroy Git history or the rollback build.
2. Verify HTTPS hostname, certificate and the chosen self-hosted backend API, Auth, REST, Storage, Realtime, and required Edge Functions. Confirm staging and production separation, back up and restore the authoritative database, and verify migration counts and permissions.
3. Adapt Flutter's explicit staging configuration for the verified self-hosted HTTPS endpoint without weakening its environment or production guards. Exercise real-device login, tenant isolation, subscription access, accounting, payment idempotency, offline recovery and paper output in staging with test data.
4. Run the latest Flutter-specific analyzer, tests and build; correct the two redundant typed_data imports flagged by the previous CI. Capacitor build success is not Flutter build success.
5. Preserve the release application ID, signing identity and appropriate version code; build and validate the signed Flutter release. Complete release acceptance and verify device update/rollback.
6. After verified acceptance, remove the legacy application route or stop only its identified web container, if it has no remaining consumers. Keep archived rollback and database backups. No destructive server action is performed by this change.

Status: architectural decision recorded; runtime cutover, production signing, and legacy retirement pending actual verification.

## Self-hosted staging connection preparation

The Flutter client accepts a separate, explicit Codunia staging API origin when `APP_ENV=staging`, `ENABLE_SELF_HOSTED_STAGING=true`, `STAGING_API_HOST` and `SUPABASE_URL` are supplied at build time. The host must match the dedicated staging naming convention (example only: `moldatk-stage-api.codunia.com`); no actual gateway DNS is assumed. Only HTTPS root origins and publishable or legacy anon client keys are accepted. Never use a service-role key. Key-shape checks do not replace gateway authorization. Keep all staging financial write/printing flags disabled until acceptance. Hosted Supabase staging and live-read-only restrictions remain unchanged. No runtime endpoint, DNS, certificate, server or database configuration has been changed; integration and CI verification are pending.
