import 'dart:convert';

import '../../auth/domain/operator_account.dart';
import '../../subscribers/data/subscriber_draft_reader.dart';
import '../domain/monthly_report.dart';

typedef ReportPageReader =
    Future<List<Map<String, dynamic>>> Function(
      OperatorAccount account,
      String month,
      String? cursor,
      int limit,
    );

/// Bounded double scan of existing monthly account projections. Does not
/// claim completeness against historical invoices or annual report resets.
class MonthlyReportReader {
  const MonthlyReportReader(this._readEpoch, this._readPage);

  final Future<Object?> Function(OperatorAccount) _readEpoch;
  final ReportPageReader _readPage;
  static const pageSize = 100;
  static const maxRows = 10000;

  Future<int> _epoch(OperatorAccount account) async =>
      SubscriberDraftReader.decodeEpoch(await _readEpoch(account));

  Future<List<Map<String, dynamic>>> _scan(
    OperatorAccount account,
    String month,
  ) async {
    final rows = <Map<String, dynamic>>[];
    final seen = <String>{};
    String? cursor;
    for (var page = 0; page <= maxRows ~/ pageSize; page++) {
      final next = await _readPage(account, month, cursor, pageSize);
      if (next.length > pageSize) {
        throw const FormatException('Invalid report page');
      }
      var previous = cursor;
      for (final row in next) {
        final id = row['id'];
        if (id is! String ||
            id.isEmpty ||
            (previous != null && id.compareTo(previous) <= 0) ||
            !seen.add(id)) {
          throw const FormatException('Unordered or duplicate report row');
        }
        previous = id;
        rows.add(Map<String, dynamic>.unmodifiable(row));
        if (rows.length > maxRows) throw StateError('Report exceeds capacity');
      }
      if (next.length < pageSize) return rows;
      cursor = next.last['id'] as String;
    }
    throw StateError('Incomplete report');
  }

  Future<MonthlyReport?> read(OperatorAccount account, String month) async {
    if (account.role != OperatorRole.owner ||
        !MonthlyReport.validMonth(month)) {
      throw StateError('Report unavailable');
    }
    final before = await _epoch(account);
    final first = await _scan(account, month);
    final second = await _scan(account, month);
    if (await _epoch(account) != before ||
        jsonEncode(first) != jsonEncode(second)) {
      throw StateError('Report changed during read');
    }
    if (second.isEmpty) return null;
    return MonthlyReport.aggregate(
      account: account,
      month: month,
      rows: second,
    );
  }
}
