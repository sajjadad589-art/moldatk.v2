# Flutter Web for iPhone — phase 1

The separate web entry reuses the approved Flutter offline demo UI and Arabic theme rather than the old React PWA. It is a synthetic-data preview only. Browser demo changes are held in memory and may be lost on reload; no production credentials, SQLite files or biometrics are used. Native Sunmi printing and file-picker behavior are not verified in Safari.

Build with python3 tool/build_web_preview.py from apps/flutter using Flutter 3.38.5, or use the Flutter iPhone web preview workflow. Serve the build/web artifact at a separate HTTPS staging origin, not the existing production PWA origin. Safari's Add to Home Screen should be tested on a real iPhone. No offline reload guarantee or service worker caching in phase 1.

Before replacing the old PWA, implement and verify browser-compatible authenticated sessions, shared staging API, RLS, CORS, browser storage and offline strategy, printing/export and a real-device Safari test. Preserve the admin panel and old PWA until verified cutover; plan old service worker removal only at the actual migration.
