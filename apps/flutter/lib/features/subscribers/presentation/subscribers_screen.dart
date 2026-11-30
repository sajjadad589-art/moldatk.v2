import 'package:flutter/material.dart';

import '../domain/subscriber.dart';

typedef LoadSubscriberPage = Future<SubscriberPage> Function(String? afterId);

/// Read-only staging component. No mutations, local cache or financial totals.
/// The parent must unmount it when the session is no longer authorized.
class SubscribersScreen extends StatefulWidget {
  const SubscribersScreen({required this.load, this.onOpen, super.key});

  final LoadSubscriberPage load;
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
  bool _exemptOnly = false;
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
      }
    });
    try {
      final page = await widget.load(_cursor);
      if (!mounted || request != _request) return;
      final ids = _items.map((item) => item.id).toSet();
      if (page.items.any((item) => !ids.add(item.id))) {
        throw const FormatException('Duplicate subscriber across pages');
      }
      setState(() {
        _items.addAll(page.items);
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
      });
    }
  }

  @override
  void dispose() {
    _request++;
    _search.dispose();
    _items.clear();
    super.dispose();
  }

  String? _lineKey(Subscriber item) {
    if (item.lineId != null) return 'id:${item.lineId}';
    final name = item.lineName?.trim();
    return name == null || name.isEmpty ? null : 'name:$name';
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
      final matchesSearch = query.isEmpty ||
          item.name.toLowerCase().contains(query) ||
          item.code.toLowerCase().contains(query) ||
          item.phone.contains(query) ||
          (item.lineName ?? '').toLowerCase().contains(query);
      return matchesSearch &&
          (_line == null || _lineKey(item) == _line) &&
          (!_exemptOnly || item.isExempted);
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
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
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
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
            ),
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
        Wrap(
          spacing: 6,
          children: [
            ChoiceChip(
              label: const Text('الكل'),
              selected: !_exemptOnly,
              onSelected: (_) => setState(() => _exemptOnly = false),
            ),
            ChoiceChip(
              label: const Text('إعفاء'),
              selected: _exemptOnly,
              onSelected: (_) => setState(() => _exemptOnly = true),
            ),
          ],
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
            color: item.isExempted ? surface : const Color(0xFF0B1F3B),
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
                              color: item.isExempted
                                  ? null
                                  : Colors.white70,
                            ),
                          ),
                          Text(
                            item.name.isEmpty ? item.code : item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: item.isExempted ? null : Colors.white,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            '${item.code} • ${item.lineName ?? 'بدون خط'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: item.isExempted
                                  ? null
                                  : Colors.white70,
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
                              color: item.isExempted
                                  ? null
                                  : Colors.white70,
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
                              color: item.isExempted
                                  ? null
                                  : Colors.white70,
                            ),
                          ),
                          Text(
                            item.isExempted ? 'إعفاء' : '—',
                            style: TextStyle(
                              color: item.isExempted ? null : Colors.white,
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
          'البحث والفلاتر ضمن السجلات المحملة. المبالغ غير المؤكدة لا تُعرض.',
          style: TextStyle(fontSize: 11),
        ),
      ],
    );
  }
}
