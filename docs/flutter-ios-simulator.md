# iOS simulator acceptance

User requested testing Apple/iPhone without paid Apple developer membership. This branch now includes a dedicated macOS 15 simulator workflow; no signing identity, Apple account, App Store submission, production config, or real subscriber data. It only runs automatically when iOS-specific workflow/bootstrap/integration-test paths change, and has a 30-minute timeout to limit runner usage. Standard GitHub Actions billing/quota still applies.

The test uses the same Flutter source as Android: compile and install an isolated com.mwaldatk.preview app, launch Arabic UI, capture screenshot, and exercise the actual local PaymentPlan-based partial collection and reset on the selected iPhone simulator. Real login, Apple Keychain/passkeys, iOS device features and physical iPhone installation are not proven by this simulator smoke. SUNMI printer hardware remains Android-specific. Result and screenshots pending the first workflow execution. Simulator binaries cannot be installed on a physical iPhone.

Existing web/Capacitor production source and database remain unchanged.
