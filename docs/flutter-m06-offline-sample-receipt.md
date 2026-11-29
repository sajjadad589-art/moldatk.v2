# Offline synthetic SUNMI acceptance

Development-only diagnostics can request a fixed native synthetic receipt. The same receipt bitmap renderer and native in-flight guard as staged printing are used. No arguments, customer data, network call, payment mutation, QR, or real receipt identity. Header and footer explicitly mark the sample as non-financial. On SUNMI hardware: check availability, print the sample, inspect paper width, Arabic wrapping, the 45000 IQD received amount and 25000 IQD balance, then record device model and observed output. Submission is not paper confirmation. CI pending.
