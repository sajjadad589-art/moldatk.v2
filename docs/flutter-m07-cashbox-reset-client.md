# M07 durable cashbox reset client

Adds scoped immutable reset command from server observation, durable encrypted single pending slot, archive-before-clear, explicit same-request retry and opt-in staging transport. The returned zero is the original reset event, not a claim about current balance; always reload after confirmed reset. No UI invokes this yet. All write paths must check the pending reset slot before activation. Tests added for receipt binding and lost response. No production use or hosted staging.
