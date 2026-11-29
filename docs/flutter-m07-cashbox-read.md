# M07 read-only cashbox

Uses the legacy authoritative get_generator_cashbox RPC and reset markers as specified in 20260915001500_cashbox_pre_reset_balance.sql, scoped to the verified owner and bracketed by sync epoch checks. No client-side total, no fallback zero or cached value, no reset operation. Staging screen displays the balance at observation time and clears on denial/background and start of other operations. Three tests added. Hosted staging and device validation remain; no production calls or changes. Cashbox reports and resets are not yet implemented.
