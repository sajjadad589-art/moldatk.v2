# First tariff candidate

Fixture-only current Baghdad month bootstrap for an empty generator. Uses legacy canonical tiers normal/commercial/golden/free, fixed fee zero, three positive explicit prices; free remains zero. Checks owner, access and epoch; exact replay returns original event. No invoice or cashbox movement. Rejects any preexisting tariff, subscriber, invoice, monthly account, payment, allocation or cashbox history. No existing-account migration, active repricing or hosted deployment. Global locks restricted to disposable fixture. SQL regression pending; client UI not implemented.
