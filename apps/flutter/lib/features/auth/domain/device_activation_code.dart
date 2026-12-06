/// The QR carries an activation token only, never a runtime URL.
const _activationPrefix = 'moldatk-activate:v1:';
final _activationToken = RegExp(r'^[a-f0-9]{64}$');

String? parseDeviceActivationCode(String value) {
  if (value.length != _activationPrefix.length + 64 ||
      !value.startsWith(_activationPrefix)) {
    return null;
  }
  final token = value.substring(_activationPrefix.length);
  return _activationToken.hasMatch(token) ? token : null;
}

String? singleDeviceActivationCode(Iterable<String?> values) {
  final valid = values
      .whereType<String>()
      .where((value) => parseDeviceActivationCode(value) != null)
      .toSet();
  return valid.length == 1 ? valid.single : null;
}
