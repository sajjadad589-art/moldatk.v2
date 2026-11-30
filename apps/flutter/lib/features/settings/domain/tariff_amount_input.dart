/// Parse whole Iraqi-dinar tariff amounts from Arabic or Latin keyboards.
/// Reject signs, separators, decimal fractions and values outside the bound.
int? parseTariffAmount(String? input) {
  final raw = (input ?? '').trim();
  final normalized = String.fromCharCodes(
    raw.runes.map((digit) {
      if (digit >= 0x0660 && digit <= 0x0669) return digit - 0x0660 + 48;
      if (digit >= 0x06f0 && digit <= 0x06f9) return digit - 0x06f0 + 48;
      return digit;
    }),
  );
  if (!RegExp(r'^[0-9]+$').hasMatch(normalized)) return null;
  final value = int.tryParse(normalized);
  if (value == null || value > 999999999) return null;
  return value;
}
