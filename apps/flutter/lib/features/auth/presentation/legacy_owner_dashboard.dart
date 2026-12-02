import 'package:flutter/material.dart';

import '../../../app/moldatk_theme.dart';
import '../../reports/domain/monthly_report.dart';

/// Shared native presentation. Missing values are never displayed as zero.
class LegacyOwnerDashboard extends StatelessWidget {
  const LegacyOwnerDashboard({
    required this.report,
    required this.balance,
    required this.onSubscribers,
    required this.onRefresh,
    required this.onCashbox,
    required this.onAdd,
    required this.onPricing,
    this.discount,
    this.onPaidSubscribers,
    this.onOutstandingSubscribers,
    this.onPreviousDebts,
    super.key,
  });

  final MonthlyReport? report;
  final int? balance;
  final int? discount;
  final VoidCallback? onSubscribers;
  final VoidCallback? onRefresh;
  final VoidCallback? onCashbox;
  final VoidCallback? onAdd;
  final VoidCallback? onPricing;
  final VoidCallback? onPaidSubscribers;
  final VoidCallback? onOutstandingSubscribers;
  final VoidCallback? onPreviousDebts;

  static const navy = MoldatkTheme.navy;
  static const gold = MoldatkTheme.gold;
  static const green = MoldatkTheme.green;
  static const red = MoldatkTheme.red;

  static String number(int? value) {
    if (value == null) return '—';
    return value.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
  }

  static String money(int? value) =>
      value == null ? '—' : '${number(value)} د.ع';

  @override
  Widget build(BuildContext context) {
    final data = report;
    final unpaid = data == null ? null : data.partialCount + data.unpaidCount;
    final total = data?.subscribers;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final paidColor = dark ? green : MoldatkTheme.collectionGreen;
    final debtColor = dark ? const Color(0xFFFF8FA6) : const Color(0xFFB61F41);
    final discountColor = dark ? gold : MoldatkTheme.lightMonitorAccent;
    final ampColor = dark ? const Color(0xFF9AC4FF) : MoldatkTheme.blue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: navy,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: onAdd,
                icon: const Icon(Icons.add),
                label: const Text('إضافة مشترك'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: onPricing,
                icon: const Icon(Icons.price_change_outlined),
                label: const Text('تسعيرة الأمبير'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Expanded(
              child: Text(
                'حالة تسديد المشتركين',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
              ),
            ),
            IconButton(
              onPressed: onRefresh,
              tooltip: 'تحديث الإحصائيات',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        Text(
          data == null
              ? 'لم تُقرأ الحسابات من السيرفر بعد'
              : 'إجمالي ${number(total)} مشترك · \u2066${data.month}\u2069',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (data != null && data.freeCount > 0)
          Text('المعفون: ${number(data.freeCount)} مشترك'),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _PaymentRing(
                title: 'المسددين',
                count: data?.paidCount,
                total: total,
                amount: data?.paid,
                amountLabel: 'المبلغ المسدد للشهر',
                color: paidColor,
                icon: Icons.check_circle_outline,
                onTap: onPaidSubscribers ?? onSubscribers,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PaymentRing(
                title: 'غير المسددين',
                count: unpaid,
                total: total,
                amount: data?.outstanding,
                amountLabel: 'المبلغ غير المسدد',
                color: debtColor,
                icon: Icons.error_outline,
                onTap: onOutstandingSubscribers ?? onSubscribers,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _Metric(
                label: 'الديون السابقة',
                value: money(data?.carriedDebt),
                color: debtColor,
                onTap: onPreviousDebts,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _Metric(
                label: 'الأمبيرات المسجلة',
                value: data == null ? '—' : '${number(data.amperes)} أمبير',
                color: ampColor,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _Metric(
                label: 'خصومات الشهر',
                value: money(discount),
                color: discountColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _BalanceTile(
          label: 'القاصة',
          detail: 'الرصيد المؤكد بعد آخر تصفير',
          value: money(balance),
          icon: Icons.account_balance_wallet_outlined,
          colors: MoldatkTheme.cashGradient,
          onTap: onCashbox,
        ),
        const SizedBox(height: 10),
        _BalanceTile(
          label: 'المبلغ الكلي لهذا الشهر',
          detail: data == null
              ? 'بدون الديون السابقة'
              : '\u2066${data.month}\u2069 · بدون الديون السابقة',
          value: money(data?.charges),
          icon: Icons.monetization_on_outlined,
          colors: MoldatkTheme.monthlyGradient,
        ),
      ],
    );
  }
}

class _PaymentRing extends StatelessWidget {
  const _PaymentRing({
    required this.title,
    required this.count,
    required this.total,
    required this.amount,
    required this.amountLabel,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final int? count;
  final int? total;
  final int? amount;
  final String amountLabel;
  final Color color;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final progress = count == null || total == null || total == 0
        ? 0.0
        : count! / total!;
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: color.withValues(alpha: 0.3)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: color, size: 15),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: 92,
                height: 92,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 9,
                        strokeCap: StrokeCap.round,
                        color: color,
                        backgroundColor: color.withValues(alpha: 0.12),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          LegacyOwnerDashboard.number(count),
                          style: TextStyle(
                            color: color,
                            fontSize: 25,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Text('مشترك', style: TextStyle(fontSize: 11)),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 24),
              Text(amountLabel, style: const TextStyle(fontSize: 10)),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  LegacyOwnerDashboard.money(amount),
                  style: TextStyle(color: color, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: color.withValues(alpha: 0.30)),
    ),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            FittedBox(
              child: Row(
                children: [
                  Text(
                    value,
                    style: TextStyle(color: color, fontWeight: FontWeight.w900),
                  ),
                  if (onTap != null)
                    Icon(Icons.chevron_right, color: color, size: 17),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _BalanceTile extends StatelessWidget {
  const _BalanceTile({
    required this.label,
    required this.detail,
    required this.value,
    required this.icon,
    required this.colors,
    this.onTap,
  });

  final String label;
  final String detail;
  final String value;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(24),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Ink(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: MoldatkTheme.gold, size: 24),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    detail,
                    style: const TextStyle(color: Colors.white70, fontSize: 10),
                  ),
                ],
              ),
            ),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 19,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
