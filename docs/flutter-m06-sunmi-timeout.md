# SUNMI transport timeout

The Flutter method channel now has a 20-second response deadline, returning unknown on print timeout and unavailable on availability timeout. The native in-flight guard is not cleared by a Dart timeout, and no automatic retry is introduced. A timed-out operation can still print later; paper output must be checked before reprinting. New mocked-channel tests pending CI. This is not hardware acceptance or production print enablement.
