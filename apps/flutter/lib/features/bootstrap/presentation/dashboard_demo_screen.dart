import 'package:flutter/material.dart';

import '../../auth/domain/operator_account.dart';
import '../../auth/presentation/legacy_login_screen.dart';
import '../../auth/presentation/legacy_owner_dashboard.dart';
import '../../reports/domain/monthly_report.dart';

/// Development-only fixture; no gateway or network client.
class DashboardDemoScreen extends StatelessWidget {
  const DashboardDemoScreen({super.key});

  static MonthlyReport report() {
    final account = OperatorAccount.fromJson({
      'userId': 'fixture-owner',
      'generatorId': 'fixture-generator',
      'generatorName': 'مولدة تجريبية',
      'role': 'generator_admin',
    });
    return MonthlyReport.aggregate(
      account: account,
      month: '2026-11',
      rows: List.generate(120, (index) {
        final paid = index < 84 ? 50000 : 0;
        return {
          'id': 'invoice-$index',
          'subscriber_id': 'subscriber-$index',
          'generator_id': account.generatorId,
          'month_id': '2026-11',
          'is_exempted': false,
          'amperes': 5,
          'month_charge': 50000,
          'carried_debt': 0,
          'paid_amount': paid,
          'remaining_amount': 50000 - paid,
          'status': paid > 0 ? 'paid' : 'unpaid',
        };
      }),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Row(
        children: [
          MoldatkMark(size: 32),
          SizedBox(width: 8),
          Text('نظام مولدتك'),
        ],
      ),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          const Text(
            'مولدة تجريبية — بيانات اصطناعية فقط',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          LegacyOwnerDashboard(
            report: report(),
            balance: 4200000,
            onSubscribers: null,
            onRefresh: null,
            onCashbox: null,
            onAdd: null,
            onPricing: null,
          ),
        ],
      ),
    ),
  );
}
