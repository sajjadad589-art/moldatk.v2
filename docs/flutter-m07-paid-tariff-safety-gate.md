# Paid-invoice repricing safety gate

Legacy repricing caps paid amount at a reduced charge; Flutter must not replicate a reduction of recorded cash. Until a separate adjustment/credit and reversal-compatible policy is implemented and verified, accounts with payment history must remain blocked for same-month repricing. The existing reversal endpoint compares the complete original ledger and must not be weakened to allow price changes after payment without a versioned adjustment model. A new month can use different rates without rewriting past charges. No production change. Hardware and hosted acceptance remain mandatory.

## Read-only accounting projection

The pure Dart `PaidTariffAdjustmentPreview` models a reconciled paid invoice, preserves recorded cash, and separates remaining liability from excess paid. It rejects inconsistent ledgers and caps accepted values at 1 trillion IQD as a conservative input bound. Examples: original 50,000 / paid 40,000 / proposed 60,000 => 20,000 outstanding; proposed 30,000 => 0 outstanding and 10,000 excess requiring an explicit credit/refund policy. It is intentionally not an RPC, UI action, or write path. No paid-history edit is enabled. Five regression tests added; CI pending. A server-side adjustment ledger, reconciliation and reversal semantics still require acceptance.

A private fixture-only SQL arithmetic function now mirrors the Dart projection, rejects null and invalid amounts, checks cash conservation, and is inaccessible to application roles. CI tests cover increases, decreases, excess, zero charge, reconciliation failures and privilege boundaries. It is deliberately not an authenticated endpoint or an invoice mutation. SQL verification pending.

Run 46301378557 passed SQL arithmetic regression; Flutter run 46301097903 debug job passed all 174 tests and APK verification. New private fixture scope preview aggregates only current paid/partial invoices, excludes unpaid ones, validates old rate and ledger, and never writes. This is not a full-account reconciliation, API, credit/refund policy or write implementation. New scope regression pending.

Run 46302031271 compiled both paid projection functions and passed arithmetic checks, but the new scope regression failed on a missing SQL table alias in its before/after snapshots. The two snapshot expressions are corrected; no projection or financial mutation logic changed. Re-verification pending.

Paid subset projection now requires matching non-reversed allocations, payment totals, subscriber identity and cashbox provenance for positive paid amounts. Missing or inconsistent legacy history is rejected rather than guessed. Regression covers missing allocations and missing cashbox records as well as the existing read-only projection. This remains fixture-only; no actual adjustments or credit allocations. CI pending.
