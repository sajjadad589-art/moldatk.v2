import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/features/auth/domain/device_activation_code.dart';

void main() {
  final token = List.filled(64, 'a').join();
  final valid = 'moldatk-activate:v1:$token';
  test('QR accepts only the v1 activation envelope', () {
    expect(parseDeviceActivationCode(valid), token);
    for (final invalid in [
      token,
      'https://example.com/$token',
      'moldatk-activate:v2:$token',
      '$valid\n',
      valid.toUpperCase(),
      valid.substring(1),
    ]) {
      expect(parseDeviceActivationCode(invalid), isNull);
    }
  });
  test(
    'duplicate sightings are coalesced but distinct valid codes are not',
    () {
      final other = 'moldatk-activate:v1:${List.filled(64, 'b').join()}';
      expect(
        singleDeviceActivationCode([null, 'invalid', valid, valid]),
        valid,
      );
      expect(singleDeviceActivationCode([valid, other]), isNull);
    },
  );
}
