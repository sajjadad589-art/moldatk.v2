import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/offline_demo_ledger.dart';

/// Separate development-only directory. Never opens the production database.
class OfflineDemoStore {
  OfflineDemoStore(this.directory);

  final Directory directory;
  File get _journal => File('${directory.path}/demo-journal-v1.json');

  static Future<OfflineDemoLedger> openOnDevice() async {
    final support = await getApplicationSupportDirectory();
    return OfflineDemoStore(
      Directory('${support.path}/molidatk-offline-demo-v1'),
    ).open();
  }

  Future<OfflineDemoLedger> open() async {
    await directory.create(recursive: true);
    if (!await _journal.exists()) {
      return OfflineDemoLedger(persist: _write);
    }
    if (await _journal.length() > OfflineDemoLedger.maxJournalBytes) {
      throw const FormatException('Demo journal exceeds size limit');
    }
    final source = await _journal.readAsString();
    return OfflineDemoLedger.restore(source, persist: _write);
  }

  // Small bounded demo journal. Flush a replacement before atomic rename.
  // A failed write must not acknowledge a successful operation.
  void _write(String source) {
    final pending = File('${_journal.path}.pending');
    pending.writeAsStringSync(source, flush: true);
    if (pending.lengthSync() > OfflineDemoLedger.maxJournalBytes) {
      pending.deleteSync();
      throw const FormatException('Demo journal exceeds size limit');
    }
    pending.renameSync(_journal.path);
  }
}
