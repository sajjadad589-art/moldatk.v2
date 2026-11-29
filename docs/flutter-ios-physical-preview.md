# Physical iPhone preview without paid developer membership

User requested installation on a real iPhone from Windows. A separate macOS workflow compiles the device ARM64 app in release mode without code signing, using the already approved live read-only configuration and isolated bundle com.mwaldatk.preview. It verifies bundle identity, physical iOS platform, ARM64, IPA archive integrity and SHA-256. It does not use any Apple account credentials, production signing identity or service-role key. Subscriber preview has no enabled write, payment, deletion or receipt routes; no persistent refresh credential or local subscriber snapshot.

The artifact is unsigned, not directly installable. A physical test requires local signing and provisioning using the user's free Apple account, e.g. AltStore Classic on Windows (third-party tooling; compatibility with the user's iOS version and app entitlements must be verified), or Apple's official Personal Team in Xcode on a Mac. Free profiles expire after seven days. Do not request, store or upload Apple account credentials to GitHub. Do not remove the existing production app. No real credentials are supplied to CI; login and physical-device launch have not yet been verified. No database changes.

The device build is deliberately separate from the simulator build. Only changes to this workflow trigger the device job automatically; standard macOS runner quota/billing applies.

## First build result

Run 46309040640: analysis and all 177 Flutter tests passed; physical iOS release compilation succeeded (19.6 MB Runner.app). Packaging stopped because Apple's lipo interprets the input path after -verify_arch as an architecture name. Corrected the command to put the binary before -verify_arch. Device platform validation, IPA archive upload, and local signing/install remain unverified.

Run 46316268352 rejected workflow syntax before allocating a runner. Restored the known runnable workflow from 42e7030, applied the lipo input-first fix and an anchored platform check using literal replacement, and verified no duplicated artifact steps. New packaging run required.
