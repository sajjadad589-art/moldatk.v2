# Shared staging endpoint — Flutter and web

The web client already reads VITE_SUPABASE_URL and VITE_SUPABASE_PUBLISHABLE_KEY at build time. The Flutter staging build now accepts the same dedicated self-hosted HTTPS origin.

Before building either client, verify the actual isolated staging database, gateway routes, trusted TLS certificate, browser CORS, auth and edge function deployment. Do not label an existing production database as staging. Never use service-role credentials in either client.

Example only (not a verified deployed hostname): https://moldatk-stage-api.codunia.com

- Web staging build: set VITE_SUPABASE_URL to the verified HTTPS origin and VITE_SUPABASE_PUBLISHABLE_KEY to its public anon/publishable key.
- Flutter staging CI: set MOLDATK_STAGING_API_HOST to the hostname without scheme; clear MOLDATK_STAGING_PROJECT_REF; set MOLDATK_STAGING_PUBLISHABLE_KEY to the same public client key. Dispatch Flutter read-only staging APK on codex/moldatk4-android.
- Local equivalent: STAGING_API_HOST and SUPABASE_PUBLISHABLE_KEY, with STAGING_PROJECT_REF unset, then python3 tool/build_staging.py from apps/flutter.

Existing hosted staging remains supported when STAGING_API_HOST is unset. No production configuration is changed. Debug staging does not enable financial writes. Verify an authorized test user's login and matching records in both clients before considering write-enabled rollout; verify RLS, backups and isolation independently.
