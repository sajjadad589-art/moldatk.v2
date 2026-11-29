# Mobile parity baseline — 2026-11-29

Reference is source on main at 8c20d2e7320a388ce8f1d72cbc922723a47f7453, not a captured iPhone device session. MobileLayout, MobileHeader, MobileBottomNav, MobileDashboard, MobileSubscribers and LoginView inspected. This is not proof of installed iOS build parity.

- Shared visual system: navy #0B1F3B header, gold #F2B544 accent, #F7F9FC light and #081521 dark surfaces. Applied these to Flutter app shell. Header brand text and subscriber cards follow the source.
- Subscribers: current live preview is paginated and permission-scoped. Search is explicitly page-local over name, phone, code and line; not a full tenant search. Status filters and line totals need authoritative data and acceptance.
- Mobile navigation in source: الرئيسية، المشتركون، quick add، التقارير، المزيد، المولد. Not yet fully implemented in the connected preview; do not add fake navigation or enable live writes.
- Dashboard: source uses authoritative accounting, paid/unpaid rings, cashbox and tariffs. No synthetic or page-derived financial totals should be displayed in the live preview.
- Login: source uses saved accounts, role discovery, passkey enrollment and biometric login. Flutter live preview currently accepts identifier/password and checks subscription; passkeys and account switching remain incomplete.
- Existing reports, monitor, wallet, settings, subscriber edit/delete, receipts, notifications and add-subscriber workflows require feature-by-feature parity and tests before replacement.

Verified prior live preview run 46307679368 succeeded and uploaded artifact 15328444055; run 46307679330 passed analyze/tests/build but failed committed formatting in app.dart and staging_config.dart. Exact formatting repairs included with this revision. No database change, new build pending.
