# M04 cashbox reset boundary

A reversal of a payment already excluded by the latest cashbox reset baseline is refused rather than subtracting from new collections. Uses the legacy cashbox advisory lock and baseline/timestamp semantics. Replays of previously confirmed reversals still return their original receipt. Regression seeds a reset after a payment and verifies no invoice or cashbox mutation, then exercises the original reversal flow. Fixture-only change: no migrations applied to production. Real legacy mixed-client lock ordering and reset behavior still need staging validation.
