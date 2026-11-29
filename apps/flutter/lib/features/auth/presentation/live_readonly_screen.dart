import 'package:flutter/material.dart';

import '../../subscribers/domain/subscriber.dart';
import '../data/staging_config.dart';
import '../data/staging_session_gateway.dart';
import '../domain/session_controller.dart';

/// Separate live preview: authenticated subscriber reads only.
/// No staging mutations, local snapshots, receipts or financial actions.
class LiveReadOnlyScreen extends StatefulWidget {
  const LiveReadOnlyScreen({required this.config, super.key});

  final StagingConfig config;

  @override
  State<LiveReadOnlyScreen> createState() => _LiveReadOnlyScreenState();
}

class _LiveReadOnlyScreenState extends State<LiveReadOnlyScreen>
    with WidgetsBindingObserver {
  late final StagingSessionGateway _gateway;
  late final SessionController _session;
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  SubscriberPage? _page;
  String? _message;
  String _search = '';

  @override
  void initState() {
    super.initState();
    if (!widget.config.liveReadOnly) {
      throw StateError('Read-only configuration required');
    }
    _gateway = StagingSessionGateway(widget.config);
    _session = SessionController(_gateway);
    _session.addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
  }

  void _changed() {
    if (!mounted) return;
    setState(() {
      if (!_session.hasSession) {
        _page = null;
        _search = '';
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _identifier.clear();
      _password.clear();
      _message = null;
      _session.signOut();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_changed);
    _session.dispose();
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final identifier = _identifier.text.trim();
    final password = _password.text;
    if (_session.busy || identifier.isEmpty || password.isEmpty) return;
    _password.clear();
    FocusScope.of(context).unfocus();
    setState(() => _message = null);
    await _session.signIn(identifier: identifier, secret: password);
    if (!mounted) return;
    if (_session.account == null) {
      setState(() => _message = 'تعذر الدخول أو التحقق من الاشتراك.');
      return;
    }
    await _load();
  }

  Future<void> _load([String? cursor]) async {
    if (_session.busy || _session.account == null) return;
    setState(() {
      _message = null;
      _search = '';
    });
    try {
      final result = await _session.readAuthorized(
        (account) => _gateway.readSubscribers(account, cursor),
      );
      if (!mounted || _session.account == null) return;
      setState(() => _page = result);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _page = null;
        _message = 'تعذر التحقق من الوصول إلى المشتركين.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = _session.account;
    final page = _page;
    final needle = _search.trim().toLowerCase();
    final visible = page?.items.where((subscriber) {
      return [
        subscriber.name,
        subscriber.code,
        subscriber.phone,
        subscriber.lineName ?? '',
      ].any((value) => value.toLowerCase().contains(needle));
    }).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.bolt, color: Color(0xFFF2B544)),
            SizedBox(width: 8),
            Text('نظام مولدتك'),
          ],
        ),
        actions: [
          if (_session.hasSession)
            IconButton(
              tooltip: 'تسجيل الخروج',
              onPressed: () {
                _message = null;
                _identifier.clear();
                _password.clear();
                _session.signOut();
              },
              icon: const Icon(Icons.logout),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'معاينة مباشرة — قراءة فقط. تتصل ببيانات مولدتك الحالية. '
                  'التحصيل والتعديل والحذف والطباعة غير متاحة.',
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_session.busy) const LinearProgressIndicator(),
            if (_message != null) Text(_message!),
            if (account != null) ...[
              Text(
                account.generatorName,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _session.busy ? null : () => _load(),
                icon: const Icon(Icons.refresh),
                label: const Text('تحديث المشتركين'),
              ),
              if (page != null) ...[
                Text('عدد المشتركين في الصفحة: ${page.items.length}'),
                const SizedBox(height: 8),
                TextFormField(
                  key: ValueKey(page),
                  initialValue: _search,
                  onChanged: (value) => setState(() => _search = value),
                  decoration: const InputDecoration(
                    labelText: 'بحث في الصفحة الحالية',
                    hintText: 'الاسم، الهاتف، الكود أو القاطع',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
                const SizedBox(height: 8),
                if (visible!.isEmpty)
                  const Text('لا توجد سجلات مطابقة في هذه الصفحة.'),
                for (final subscriber in visible)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: Text(subscriber.name),
                      subtitle: Text(
                        '${subscriber.code} — ${subscriber.lineName ?? 'غير محدد'}',
                      ),
                      trailing: Text('${subscriber.amperes} A'),
                    ),
                  ),
                if (page.nextCursor != null)
                  OutlinedButton(
                    onPressed: _session.busy
                        ? null
                        : () => _load(page.nextCursor),
                    child: const Text('الصفحة التالية'),
                  ),
              ],
            ] else if (_session.hasSession) ...[
              const Text('الوصول غير متاح. يلزم التحقق من الاشتراك.'),
              FilledButton(
                onPressed: _session.busy ? null : _session.revalidate,
                child: const Text('إعادة التحقق'),
              ),
            ] else ...[
              const Text('تسجيل الدخول'),
              TextField(
                controller: _identifier,
                enabled: !_session.busy,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'البريد الإلكتروني أو رقم الهاتف',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                enabled: !_session.busy,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(labelText: 'كلمة المرور'),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _session.busy ? null : _signIn,
                child: const Text('دخول للقراءة فقط'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
