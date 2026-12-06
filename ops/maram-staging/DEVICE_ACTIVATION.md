# Maram 0.1.0 device activation (synthetic pilot)

The public-facing app/QR scanner is not enabled in Flutter yet. This is the
server contract on the isolated staging host, not production enrollment.

- The active super-admin user calls `moldatk_issue_device_activation(p_account)`
  with their own authenticated session. Encode its returned lowercase hex token
  as `moldatk-activate:v1:<token>`; issue or display it only on an authorized
  administration surface, never log it.
- The phone parses the exact prefix and 64-character token locally and POSTs
  JSON `{"token":"..."}` to `/functions/v1/moldatk-device-activation` on the
  pinned staging endpoint. Use the staging publishable key, never a service key.
  Accept only a response with the user ID and access/refresh tokens; verify the
  account identity, then use the existing secure session persistence. Do not
  follow QR-provided links or select a host from the QR payload.
- Expiry is 10 minutes and each code is consumed once. A failed exchange after
  consumption needs a fresh code. The database denies protected reads without
  a live bound session; revocation does not rely on client logout.
- The deployed staging Edge service has an explicit per-service
  `MOLDATK_DEVICE_ACTIVATION_ENABLED=true` Compose override. A regular Coolify
  redeploy may omit it, which fails closed. It must not be set on production.
- Server smoke on Maram: a confirmed synthetic owner redeemed the code, read
  the expected generator, was rejected on replay, and lost application read
  access after super-admin revocation. Both temporary users and data were
  removed. A physical Galaxy scan, Flutter persistence and PWA sync remain
  unverified.
