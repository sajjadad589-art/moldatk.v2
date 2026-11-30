import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../auth/domain/operator_account.dart';
import '../../payments/domain/payment_command.dart';
import '../../payments/presentation/payment_preview.dart';
import '../../payments/presentation/lump_settlement_preview.dart';
import '../domain/subscriber_detail.dart';
import '../domain/subscriber_whatsapp.dart';
import '../domain/subscriber_profile_command.dart';
import '../domain/subscriber_line_command.dart';
import '../domain/subscriber_draft.dart';
import 'subscriber_profile_preview.dart';
import 'service_preview_dialog.dart';
import '../domain/subscriber_service_command.dart';

class SubscriberDetailScreen extends StatefulWidget {
  const SubscriberDetailScreen({
    required this.load,
    this.account,
    this.onCollect,
    this.onReverse,
    this.reversalEnabled = false,
    this.onSaveProfile,
    this.onMove,
    this.loadLineOptions,
    this.loadServiceOptions,
    this.onSaveService,
    this.serviceEnabled = true,
    this.lineEnabled = true,
    this.paymentEnabled = true,
    this.profileEnabled = true,
    super.key,
  });

  final Future<SubscriberDetail> Function() load;
  final OperatorAccount? account;
  final Future<void> Function(PaymentCommand)? onCollect;
  final Future<void> Function(String)? onReverse;
  final bool reversalEnabled;
  final bool paymentEnabled;
  final bool profileEnabled;
  final bool lineEnabled;
  final bool serviceEnabled;
  final Future<void> Function(SubscriberServiceCommand)? onSaveService;
  final Future<SubscriberDraftContext> Function()? loadServiceOptions;
  final Future<SubscriberDraftContext> Function()? loadLineOptions;
  final Future<void> Function(SubscriberLineCommand)? onMove;
  final Future<void> Function(SubscriberProfileCommand)? onSaveProfile;

  @override
  State<SubscriberDetailScreen> createState() => _SubscriberDetailScreenState();
}

class _SubscriberDetailScreenState extends State<SubscriberDetailScreen> {
  SubscriberDetail? _detail;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    setState(() {
      _detail = null;
      _failed = false;
    });
    try {
      final detail = await widget.load();
      if (mounted) setState(() => _detail = detail);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  bool _moving = false;

  Future<void> _move() async {
    final detail = _detail;
    final account = widget.account;
    final load = widget.loadLineOptions;
    final move = widget.onMove;
    if (detail == null ||
        account == null ||
        load == null ||
        move == null ||
        !widget.lineEnabled ||
        _moving) {
      return;
    }
    setState(() => _moving = true);
    try {
      final options = await load();
      if (!mounted || !widget.lineEnabled) return;
      final choices = options.lines
          .where((line) => line.id != detail.subscriber.lineId)
          .toList();
      if (choices.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لا توجد كابينة أخرى متاحة.')),
        );
        return;
      }
      final lineId = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('اختر الكابينة الجديدة'),
          children: [
            for (final line in choices)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, line.id),
                child: Text(line.name),
              ),
          ],
        ),
      );
      if (!mounted || lineId == null || !widget.lineEnabled) return;
      final command = SubscriberLineCommand.prepare(
        account: account,
        detail: detail,
        options: options,
        lineId: lineId,
      );
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('تأكيد نقل المشترك'),
          content: Text(
            '${detail.subscriber.name}\n'
            'إلى: ${choices.singleWhere((line) => line.id == lineId).name}\n'
            'لن تتغير الديون والفواتير.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('تأكيد النقل'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || !widget.lineEnabled) return;
      await move(command);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر تجهيز النقل. أعد قراءة البيانات.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _moving = false);
    }
  }

  Future<void> _previewService() async {
    final detail = _detail;
    final account = widget.account;
    final load = widget.loadServiceOptions;
    if (detail == null ||
        account == null ||
        load == null ||
        _moving ||
        !widget.paymentEnabled ||
        !widget.profileEnabled) {
      return;
    }
    setState(() => _moving = true);
    try {
      final fresh = await widget.load();
      final options = await load();
      if (!mounted) return;
      final command = await showDialog<SubscriberServiceCommand>(
        context: context,
        builder: (_) => ServicePreviewDialog(
          account: account,
          detail: fresh,
          options: options,
          saveEnabled: widget.onSaveService != null && widget.serviceEnabled,
        ),
      );
      if (!mounted || command == null || !widget.serviceEnabled) return;
      final save = widget.onSaveService;
      if (save != null) await save(command);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تجهيز معاينة الاشتراك.')),
        );
      }
    } finally {
      if (mounted) setState(() => _moving = false);
    }
  }

  String _status(String value) => switch (value) {
    'paid' => 'مسدد',
    'partial' => 'مسدد جزئياً',
    'unpaid' => 'غير مسدد',
    'free' => 'مجاني',
    'cancelled' => 'ملغى',
    _ => 'غير معروف',
  };

  Future<void> _openWhatsApp(Uri uri) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Do not log the subscriber's phone number or contact URL.
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر فتح واتساب. تحقق من التطبيق.')),
      );
    }
  }

  Color _statusColor(String status) => switch (status) {
    'paid' => const Color(0xFF176B45),
    'partial' => const Color(0xFF9A741B),
    'unpaid' => const Color(0xFF8A2F3E),
    'free' => const Color(0xFF46515F),
    _ => const Color(0xFF0B1F3B),
  };

  String _money(int amount) {
    final formatted = amount.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '$formatted د.ع';
  }

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    if (_failed) {
      return Column(
        children: [
          const Text('تعذر قراءة تفاصيل المشترك.'),
          OutlinedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
        ],
      );
    }
    if (detail == null) return const LinearProgressIndicator();
    final sub = detail.subscriber;
    final whatsapp = subscriberWhatsAppUri(sub.phone);
    final canPreviewPayment =
        widget.account != null &&
        detail.activeMonth != null &&
        detail.updatedAt != null &&
        detail.syncEpoch != null &&
        !detail.hasMore &&
        detail.amountDue > 0;
    final canPreviewProfile =
        widget.account != null &&
        detail.updatedAt != null &&
        detail.syncEpoch != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'ملف المشترك',
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 12),
        Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0891B2).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(
                    Icons.person_outline,
                    color: Color(0xFF0891B2),
                    size: 32,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sub.name,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(sub.code),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _statusColor(detail.paymentStatus),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _status(detail.paymentStatus),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF059669),
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(56),
          ),
          onPressed: whatsapp != null && !_moving && widget.paymentEnabled
              ? () => _openWhatsApp(whatsapp)
              : null,
          icon: const Icon(Icons.chat_outlined),
          label: const Text('واتساب'),
        ),
        const SizedBox(height: 10),
        Card(
          color: const Color(0xFF0B1F3B),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: Color(0xFFF2B544),
                  size: 30,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'المبلغ المتبقي المسجل',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _money(detail.amountDue),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 20,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (canPreviewPayment)
          PaymentPreview(
            key: ValueKey(
              '${detail.subscriber.id}:${detail.updatedAt}:${detail.syncEpoch}:${detail.activeMonth}',
            ),
            account: widget.account!,
            detail: detail,
            onCollect: widget.onCollect,
            enabled: widget.paymentEnabled && !_moving,
          ),
        if (canPreviewPayment && !sub.isExempted)
          OutlinedButton.icon(
            onPressed: widget.paymentEnabled && !_moving
                ? () => showDialog<void>(
                    context: context,
                    builder: (_) => LumpSettlementPreview(detail: detail),
                  )
                : null,
            icon: const Icon(Icons.calculate_outlined),
            label: const Text('معاينة التسديد المقطوع'),
          ),
        if (widget.onReverse != null &&
            detail.activeMonth != null &&
            (detail.paymentStatus == 'paid' ||
                detail.paymentStatus == 'partial'))
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFBE123C),
              foregroundColor: Colors.white,
            ),
            onPressed: widget.reversalEnabled && !_moving
                ? () => widget.onReverse!(sub.id)
                : null,
            icon: const Icon(Icons.undo),
            label: const Text('إلغاء التسديد'),
          ),
        if (detail.activeMonth == null)
          const Text('لا توجد تسعيرة فعالة مؤكدة.'),
        if (widget.onCollect == null)
          const Text('لا يمكن تسجيل تسديد فعلي في هذه النسخة التجريبية.'),
        const SizedBox(height: 10),
        Card(
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              _detailRow('رقم الهاتف', sub.phone.isEmpty ? '—' : sub.phone),
              const Divider(height: 1),
              _detailRow('الكابينة', sub.lineName ?? 'بدون خط'),
              const Divider(height: 1),
              _detailRow('عدد الأمبيرات', '${sub.amperes} أمبير'),
              const Divider(height: 1),
              _detailRow('الشهر الفعال', detail.activeMonth ?? '—'),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ExpansionTile(
            leading: const Icon(Icons.history, color: Color(0xFF2563EB)),
            title: Text('الفواتير السابقة (${detail.invoices.length})'),
            subtitle: const Text('قراءة فقط'),
            children: [
              if (detail.invoices.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('لا توجد فواتير متاحة.'),
                ),
              for (final invoice in detail.invoices)
                ListTile(
                  title: Text('${invoice.month} — ${_status(invoice.status)}'),
                  subtitle: Text(
                    'المبلغ: ${_money(invoice.total)}\n'
                    'المسدد: ${_money(invoice.paid)}',
                  ),
                  trailing: const Icon(Icons.chevron_left),
                  isThreeLine: true,
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: Text('فاتورة ${invoice.month}'),
                      content: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(sub.name),
                            Text('رقم الفاتورة: ${invoice.id}'),
                            Text('الحالة: ${_status(invoice.status)}'),
                            const Divider(),
                            Text('الإجمالي: ${_money(invoice.total)}'),
                            Text('المسدد: ${_money(invoice.paid)}'),
                            Text('المتبقي: ${_money(invoice.remaining)}'),
                            const SizedBox(height: 12),
                            const Text(
                              'عرض الفاتورة المسجلة — ليس وصل قبض جديداً.',
                            ),
                          ],
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('إغلاق'),
                        ),
                      ],
                    ),
                  ),
                ),
              if (detail.hasMore)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('توجد فواتير أقدم غير معروضة.'),
                ),
            ],
          ),
        ),
        if (canPreviewProfile)
          Card(
            child: ExpansionTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('تعديل بيانات المشترك'),
              childrenPadding: const EdgeInsets.all(12),
              children: [
                SubscriberProfilePreview(
                  key: ValueKey(
                    '${detail.subscriber.id}:${detail.updatedAt}:${detail.syncEpoch}',
                  ),
                  account: widget.account!,
                  detail: detail,
                  onSave: widget.onSaveProfile,
                  enabled: widget.profileEnabled && !_moving,
                ),
                if (widget.onMove != null && widget.loadLineOptions != null)
                  OutlinedButton(
                    onPressed: widget.lineEnabled && !_moving ? _move : null,
                    child: const Text('نقل المشترك إلى كابينة أخرى'),
                  ),
                if (widget.loadServiceOptions != null)
                  OutlinedButton(
                    onPressed:
                        !_moving &&
                            widget.paymentEnabled &&
                            widget.profileEnabled &&
                            widget.serviceEnabled
                        ? _previewService
                        : null,
                    child: const Text('معاينة تعديل الأمبيرات والفئة'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
