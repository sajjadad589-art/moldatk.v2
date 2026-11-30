import 'package:flutter/material.dart';

import '../../reports/domain/monthly_report.dart';
import '../domain/subscriber.dart';

typedef LoadSubscriberPage = Future<SubscriberPage> Function(String? afterId);

/// Read-only staging component. Billing comes only from a verified monthly report.
/// The parent must unmount it when the session is no longer authorized.
class SubscribersScreen extends StatefulWidget {
  const SubscribersScreen({
    required this.load,
    this.loadBilling,
    this.onOpen,
    super.key,
  });

  final LoadSubscriberPage load;
  final Future<MonthlyReport?> Function()? loadBilling;
  final ValueChanged<String>? onOpen;

  @override
  State<SubscribersScreen> createState() => _SubscribersScreenState();
}

class _SubscribersScreenState extends State<SubscribersScreen> {
  final _items = <Subscriber>[];
  String? _cursor;
  bool _busy = true;
  bool _failed = false;
  final _search = TextEditingController();
  String _query = '';
  String? _line;
  String _status = 'all';
  MonthlyReport? _billing;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(reset: true);
    });
  }

  Future<void> _load({bool reset = false}) async {
    final request = ++_request;
    setState(() {
      _busy = true;
      _failed = false;
      if (reset) {
        _items.clear();
        _cursor = null;
        _line = null;
        _billing = null;
        _status = 'all';
      }
    });
    try {
      final page = await widget.load(_cursor);
      if (!mounted || request != _request) return;
      final report = reset && widget.loadBilling != null
          ? await widget.loadBilling!()
          : _billing;
      if (!mounted || request != _request) return;
      final ids = _items.map((item) => item.id).toSet();
      if (page.items.any((item) => !ids.add(item.id))) {
        throw const FormatException('Duplicate subscriber across pages');
      }
      setState(() {
        _items.addAll(page.items);
        _billing = report;
        _cursor = page.nextCursor;
        _busy = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _items.clear();
        _cursor = null;
        _busy = false;
        _failed = true;
        _billing = null;
      });
    }
  }

  @override
  void dispose() {
    _request++;
    _search.dispose();
    _items.clear();
    _billing = null;
    super.dispose();
  }

  String? _lineKey(Subscriber item) {
    if (item.lineId != null) return 'id:${item.lineId}';
    final name = item.lineName?.trim();
    return name == null || name.isEmpty ? null : 'name:$name';
  }

  MonthlySubscriberBilling? _entry(Subscriber item) {
    final entry = _billing?.bySubscriber[item.id];
    if (entry == null || (entry.status == 'free') != item.isExempted) {
      return null;
    }
    return entry;
  }

  bool _matchesStatus(Subscriber item, String status) {
    if (status == 'all') return true;
    final entry = _entry(item);
    if (status == 'free') return entry?.status == 'free' || item.isExempted;
    if (status == 'unpaid') {
      return entry?.status == 'unpaid' || entry?.status == 'partial';
    }
    return entry?.status == status;
  }

  Color _cardColor(Subscriber item, bool dark) {
    return switch (_entry(item)?.status) {
      'paid' => dark ? const Color(0xFF14583A) : const Color(0xFF176B45),
      'partial' => dark ? const Color(0xFF7D5E16) : const Color(0xFF9A741B),
      'unpaid' => dark ? const Color(0xFF742837) : const Color(0xFF8A2F3E),
      'free' => dark ? const Color(0xFF394451) : const Color(0xFF46515F),
      _ => const Color(0xFF0B1F3B),
    };
  }

  String _amount(Subscriber item) {
    final entry = _entry(item);
    if (entry == null) return item.isExempted ? 'إعفاء (غير مؤكد للشهر)' : '—';
    if (entry.status == 'free') return 'إعفاء';
    final value = entry.displayAmount.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '$value د.ع';
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final lines = <String, String>{};
    for (final item in _items) {
      final key = _lineKey(item);
      if (key != null) lines[key] = item.lineName ?? 'كابينة غير مسماة';
    }
    final visible = _items.where((item) {
      final matchesSearch =
          query.isEmpty ||
          item.name.toLowerCase().contains(query) ||
          item.code.toLowerCase().contains(query) ||
          item.phone.contains(query) ||
          (item.lineName ?? '').toLowerCase().contains(query);
      return matchesSearch &&
          (_line == null || _lineKey(item) == _line) &&
          _matchesStatus(item, _status);
    }).toList();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = dark ? const Color(0xFF111C38) : Colors.white;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'المشتركون',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              ),
            ),
            IconButton(
              tooltip: 'تحديث المشتركين',
              onPressed: _busy ? null : () => _load(reset: true),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _search,
          onChanged: (value) => setState(() => _query = value),
          decoration: InputDecoration(
            hintText: 'بحث بالاسم، الهاتف، الكود أو القاطع...',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'مسح البحث',
                    onPressed: () {
                      _search.clear();
                      setState(() => _query = '');
                    },
                    icon: const Icon(Icons.close),
                  ),
            filled: true,
            fillColor: surface,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('كل الكابينات'),
                selected: _line == null,
                onSelected: (_) => setState(() => _line = null),
              ),
              for (final line in lines.entries) ...[
                const SizedBox(width: 6),
                ChoiceChip(
                  label: Text(line.value),
                  selected: _line == line.key,
                  onSelected: (_) => setState(() => _line = line.key),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final filter in {
                'all': 'الكل',
                'unpaid': 'غير مسدد',
                'paid': 'مسدد كامل',
                'partial': 'مسدد جزئي',
                'free': 'إعفاء',
              }.entries)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text(
                      '${filter.value} (${_items.where((item) => _matchesStatus(item, filter.key)).length})',
                    ),
                    selected: _status == filter.key,
                    onSelected:
                        _billing != null ||
                            filter.key == 'all' ||
                            filter.key == 'free'
                        ? (_) => setState(() => _status = filter.key)
                        : null,
                  ),
                ),
            ],
          ),
        ),
        if (_billing != null)
          Text(
            'حسابات الشهر ${_billing!.month} — لقطة عند آخر تحديث',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        Text(
          'المعروض: ${visible.length} من ${_items.length} سجل محمل'
          '${_cursor == null ? '' : ' — توجد صفحات أخرى'}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        if (_busy) const LinearProgressIndicator(),
        if (_failed)
          const Text('تعذر تحميل المشتركين. أعد المحاولة.')
        else if (!_busy && visible.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Column(
              children: [
                Icon(Icons.people_outline, size: 40),
                SizedBox(height: 8),
                Text('لا توجد نتائج ضمن القائمة المحملة.'),
              ],
            ),
          ),
        for (final item in visible)
          Card(
            color: _cardColor(item, dark),
            margin: const EdgeInsets.only(bottom: 6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _busy || widget.onOpen == null
                  ? null
                  : () => widget.onOpen!(item.id),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'اسم المشترك',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.white70,
                            ),
                          ),
                          Text(
                            item.name.isEmpty ? item.code : item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            '${item.code} • ${item.lineName ?? 'بدون خط'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            'الأمبير',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.white70,
                            ),
                          ),
                          Text(
                            '${item.amperes} A',
                            style: const TextStyle(
                              color: Color(0xFF22D3EE),
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            'المبلغ',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.white70,
                            ),
                          ),
                          Text(
                            _amount(item),
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_cursor != null && !_failed)
          FilledButton(
            onPressed: _busy ? null : () => _load(),
            child: const Text('تحميل المزيد'),
          ),
        const SizedBox(height: 6),
        const Text(
          'البحث والفلاتر ضمن السجلات المحملة. الحالات والمبالغ غير المؤكدة لا تُعرض.',
          style: TextStyle(fontSize: 11),
        ),
      ],
    );
  }
}
