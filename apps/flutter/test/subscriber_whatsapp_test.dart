import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/subscribers/domain/subscriber_whatsapp.dart';

void main() {
  test('normalizes Iraqi mobile numbers without adding message content', () {
    for (final value in [
      '07700000000',
      '+964 770 000 0000',
      '00964-770-000-0000',
      '٠٧٧٠٠٠٠٠٠٠٠',
      '۰۷۷۰۰۰۰۰۰۰۰',
      '9647700000000',
    ]) {
      expect(
        subscriberWhatsAppUri(value).toString(),
        'https://wa.me/9647700000000',
      );
    }
  });

  test('rejects incomplete, foreign, and injected contact strings', () {
    for (final value in [
      '',
      '0770',
      '078000000000',
      '+12025550100',
      '07700000000?text=secret',
      '07700000000 ext 5',
      'https://wa.me/9647700000000',
    ]) {
      expect(subscriberWhatsAppUri(value), isNull);
    }
  });
}
