# Active tariff server preview candidate

Fixture-only private read-only function. Checks owner, active subscription, epoch header, active month and old tier prices. Reports affected subscribers and current invoices/accounts; never writes or recalculates debt. Tariff fingerprint binds pricing only, not ledger state. Any future confirmation requires fresh ledger fingerprint, explicit repricing policy, replay safety and regression testing. Not wired into fixture wrappers or deployed; SQL execution pending.
