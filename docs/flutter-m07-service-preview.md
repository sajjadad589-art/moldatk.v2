# M07 subscriber service preview

Adds verified invoice notes and half-ampere discount to detail reads. Owner-only service calculation requires matching epoch, active tariff, complete invoice history, reconciled outstanding debt and verified line capacity. Paid/free/onboarding/lump settlement invoices remain protected. UI reloads detail and tariff options before read-only calculation; no write or claim of atomic snapshot. Three tests added. Actual service mutation and monthly tariff activation remain separate server work. No production changes; CI pending.
