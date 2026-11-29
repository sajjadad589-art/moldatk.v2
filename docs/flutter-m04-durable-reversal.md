# M04 durable reversal dispatch

Adds encrypted pending reversal recovery, validated restore, archive-before-clear and explicit replay of the exact original reversal. Transport and authenticated gateway use ENABLE_STAGING_REVERSAL_RPC (false by default). New actions are not wired to UI yet; cross-operation checks must be wired before enabling reversal. Original receipt is preserved; server status must be checked before printing. Two tests added. No hosted staging or production writes; build pending.
