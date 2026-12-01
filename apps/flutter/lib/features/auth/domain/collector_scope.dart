import 'dart:convert';

import 'operator_account.dart';

/// Defense in depth for a freshly authenticated collector roster row.
/// Server RLS and transactional permission checks remain mandatory.
class CollectorScope {
  CollectorScope._(this.allLines, this.lineIds, this.canCollect, this.canPrint);

  final bool allLines;
  final Set<String> lineIds;
  final bool canCollect;
  final bool canPrint;

  factory CollectorScope.fromRow(OperatorAccount account, Object? row) {
    if (account.role != OperatorRole.collector ||
        row is! Map ||
        row['id'] != account.userId ||
        row['generator_id'] != account.generatorId ||
        row['is_active'] != true ||
        row['assigned_all_lines'] is! bool ||
        row['assigned_line_ids'] is! List ||
        row['permissions'] is! Map) {
      throw const FormatException('Collector scope unavailable');
    }
    final ids = <String>{};
    for (final id in row['assigned_line_ids'] as List) {
      if (id is! String || id.trim().isEmpty || id.trim() != id) {
        throw const FormatException('Invalid collector line');
      }
      ids.add(id);
    }
    final legacy = row['assigned_line_id'];
    if (legacy != null && legacy != '') {
      if (legacy is! String ||
          legacy.trim().isEmpty ||
          legacy.trim() != legacy ||
          (ids.isNotEmpty && !ids.contains(legacy))) {
        throw const FormatException('Conflicting collector line assignment');
      }
      ids.add(legacy);
    }
    final permissions = row['permissions'] as Map;
    return CollectorScope._(
      row['assigned_all_lines'] as bool,
      Set.unmodifiable(ids),
      permissions['canCollectPayments'] == true,
      permissions['canPrintReceipts'] == true,
    );
  }

  bool allowsLine(String? id) =>
      allLines || (id != null && lineIds.contains(id));

  String get fingerprint => jsonEncode([
    allLines,
    lineIds.toList()..sort(),
    canCollect,
    canPrint,
  ]);
}
