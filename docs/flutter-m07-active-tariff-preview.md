# Active tariff edit foundation

Read-only client request binds the current month, actor, generator, epoch and authoritative old prices to the proposed rates. It rejects absent/ambiguous tiers, nonzero free-tier charges, invalid values and no-op edits. Tests are included; CI is pending.

No endpoint or UI is enabled. Before allowing any write, implement a fixture-only server preview with current-month invoice and payment reconciliation, stale snapshot rejection, idempotent confirmation, and a regression proving historical bills and cashbox records remain unchanged. Existing-account migration remains separate. Do not deploy to production.
