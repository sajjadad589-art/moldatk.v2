import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/settings/domain/tariff_amount_input.dart';

void main() {
  test('tariff accepts Latin, Arabic and Persian decimal digits', () {
    for (final input in ['12000', '١٢٠٠٠', '۱۲۰۰۰', ' ١2۰٠0 ']) {
      expect(parseTariffAmount(input), 12000);
    }
  });

  test('tariff preserves zero and maximum whole IQD amount', () {
    expect(parseTariffAmount('٠'), 0);
    expect(parseTariffAmount('٩٩٩٩٩٩٩٩٩'), 999999999);
  });

  test('tariff rejects fractions, signs, separators and overflow', () {
    for (final input in [
      null,
      '',
      '-1',
      '+1',
      '1.5',
      '١٫٥',
      '١٬٠٠٠',
      '1,000',
      '0x10',
      '1 2',
      '١٠٠٠٠٠٠٠٠٠',
    ]) {
      expect(parseTariffAmount(input), isNull, reason: '$input');
    }
  });
}
