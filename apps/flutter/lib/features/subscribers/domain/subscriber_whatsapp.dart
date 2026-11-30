/// Build only an Iraqi mobile-number chat URL. Never send a message.
Uri? subscriberWhatsAppUri(String phone) {
  var normalized = phone.trim();
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  for (var digit = 0; digit < 10; digit++) {
    normalized = normalized
        .replaceAll(arabic[digit], '$digit')
        .replaceAll(persian[digit], '$digit');
  }
  if (!RegExp(r'^[+0-9\s()-]+$').hasMatch(normalized)) return null;
  normalized = normalized.replaceAll(RegExp(r'[\s()-]'), '');
  if (normalized.startsWith('+964')) {
    normalized = normalized.substring(1);
  } else if (normalized.startsWith('00964')) {
    normalized = normalized.substring(2);
  } else if (normalized.startsWith('07')) {
    normalized = '964${normalized.substring(1)}';
  }
  if (!RegExp(r'^9647\d{9}$').hasMatch(normalized)) return null;
  return Uri.https('wa.me', '/$normalized');
}
