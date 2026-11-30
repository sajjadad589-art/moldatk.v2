import 'dart:convert';

import 'package:flutter/material.dart';

import '../data/secure_session_store.dart';
import '../domain/operator_account.dart';

/// Account cards contain display metadata only, never credentials or permissions.
class RememberedLogin {
  const RememberedLogin(this.identifier, this.name, this.role);
  final String identifier;
  final String name;
  final String role;

  Map<String, String> toJson() => {
    'identifier': identifier,
    'name': name,
    'role': role,
  };

  static RememberedLogin? parse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['identifier'];
    final name = raw['name'];
    final role = raw['role'];
    if (id is! String ||
        id.isEmpty ||
        id.length > 254 ||
        name is! String ||
        name.isEmpty ||
        name.length > 256 ||
        (role != 'صاحب المولدة' && role != 'جابي')) {
      return null;
    }
    return RememberedLogin(id, name, role as String);
  }
}

class RememberedLoginStore {
  RememberedLoginStore(String projectHost, this.storage)
    : key = 'moldatk.login.cards.v1.$projectHost';
  final String key;
  final SecretStorage storage;

  Future<List<RememberedLogin>> load() async {
    try {
      final raw = await storage.read(key);
      if (raw == null) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .map(RememberedLogin.parse)
          .whereType<RememberedLogin>()
          .take(12)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> remember(String identifier, OperatorAccount account) async {
    try {
      final card = RememberedLogin(
        identifier,
        account.generatorName,
        account.role == OperatorRole.owner ? 'صاحب المولدة' : 'جابي',
      );
      final cards = await load();
      cards.removeWhere(
        (item) => item.identifier.toLowerCase() == identifier.toLowerCase(),
      );
      cards.insert(0, card);
      await storage.write(
        key,
        jsonEncode(cards.take(12).map((item) => item.toJson()).toList()),
      );
    } catch (_) {
      // A sideloaded device may not support the keychain entitlement.
      // Login must not depend on saving display metadata.
    }
  }
}

/// Native rendering of the original public/brand/moldatk-mark.svg.
class MoldatkMark extends StatelessWidget {
  const MoldatkMark({this.size = 80, super.key});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size * .1),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(size * .325),
      boxShadow: const [
        BoxShadow(
          color: Color(0x332064FF),
          blurRadius: 30,
          offset: Offset(0, 12),
        ),
      ],
    ),
    child: CustomPaint(painter: _MarkPainter()),
  );
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 128, size.height / 128);
    const navy = Color(0xFF0B1F3B);
    final stroke = Paint()
      ..color = navy
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = const Color(0xFFF8FAFC);
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTWH(16, 34, 96, 65),
      const Radius.circular(9),
    );
    canvas.drawRRect(body, fill);
    canvas.drawRRect(body, stroke);
    final handle = Path()
      ..moveTo(32, 34)
      ..lineTo(32, 27)
      ..quadraticBezierTo(32, 20, 39, 20)
      ..lineTo(67, 20)
      ..quadraticBezierTo(74, 20, 74, 27)
      ..lineTo(74, 34);
    canvas.drawPath(handle, stroke);
    final panel = Path()
      ..moveTo(77, 34)
      ..lineTo(103, 34)
      ..quadraticBezierTo(112, 34, 112, 43)
      ..lineTo(112, 90)
      ..quadraticBezierTo(112, 99, 103, 99)
      ..lineTo(77, 99)
      ..close();
    canvas.drawPath(panel, Paint()..color = const Color(0xFFF2B544));
    canvas.drawPath(panel, stroke);
    for (final y in [52.0, 64.0, 76.0]) {
      canvas.drawLine(Offset(29, y), Offset(56, y), stroke);
    }
    final bolt = Path()
      ..moveTo(92, 48)
      ..lineTo(82, 67)
      ..lineTo(90, 67)
      ..lineTo(84, 83)
      ..lineTo(102, 59)
      ..lineTo(93, 59)
      ..lineTo(100, 48)
      ..close();
    canvas.drawPath(bolt, Paint()..color = navy);
    canvas.drawLine(const Offset(29, 99), const Offset(29, 107), stroke);
    canvas.drawLine(const Offset(99, 99), const Offset(99, 107), stroke);
    canvas.drawLine(
      const Offset(16, 111),
      const Offset(112, 111),
      Paint()
        ..color = const Color(0xFFD89A21)
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MarkPainter oldDelegate) => false;
}

enum _LoginStep { accounts, identifier, secret }

/// Presentation only: a card is not an authenticated session. Every submit
/// goes through the existing server-backed authorization path.
class LegacyLoginScreen extends StatefulWidget {
  const LegacyLoginScreen({
    required this.store,
    required this.busy,
    required this.onSubmit,
    this.errorMessage,
    super.key,
  });
  final RememberedLoginStore store;
  final bool busy;
  final Future<void> Function(String identifier, String secret) onSubmit;
  final String? errorMessage;

  @override
  State<LegacyLoginScreen> createState() => _LegacyLoginScreenState();
}

class _LegacyLoginScreenState extends State<LegacyLoginScreen>
    with WidgetsBindingObserver {
  final _identifier = TextEditingController();
  final _secret = TextEditingController();
  _LoginStep _step = _LoginStep.accounts;
  List<RememberedLogin> _cards = [];
  RememberedLogin? _selected;
  bool _showSecret = false;
  String? _localError;
  bool _submitted = false;
  static const muted = Color(0xFF94A3B8);
  static const blue = Color(0xFF93C5FD);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  Future<void> _load() async {
    final cards = await widget.store.load();
    if (mounted) setState(() => _cards = cards);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _secret.clear();
      if (mounted) setState(() => _showSecret = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _identifier.dispose();
    _secret.dispose();
    super.dispose();
  }

  void _changeStep(_LoginStep step, [RememberedLogin? card]) {
    FocusScope.of(context).unfocus();
    setState(() {
      _step = step;
      _selected = card;
      _localError = null;
      _submitted = false;
      _showSecret = false;
      _identifier.text = card?.identifier ?? '';
      _secret.clear();
    });
  }

  Future<void> _next() async {
    if (widget.busy) return;
    final id = _identifier.text.trim();
    if (_step == _LoginStep.identifier) {
      if (id.length < 5 || id.length > 254) {
        setState(() => _localError = 'أدخل رقم الهاتف أو البريد الإلكتروني');
        return;
      }
      setState(() {
        _localError = null;
        _step = _LoginStep.secret;
      });
      return;
    }
    final password = _secret.text;
    if (password.trim().length < 4) {
      setState(() => _localError = 'أدخل رمز الحساب أو كلمة المرور.');
      return;
    }
    _secret.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _localError = null;
      _submitted = true;
    });
    await widget.onSubmit(id, password);
  }

  InputDecoration _decoration(String hint, {Widget? suffix}) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFF64748B)),
    filled: true,
    fillColor: const Color(0xFF111F33),
    suffixIcon: suffix,
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Color(0xFF334155)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Color(0xFF3B82F6)),
    ),
  );

  Widget _button(String title, VoidCallback action) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF2563EB),
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
      ),
      onPressed: widget.busy ? null : action,
      child: widget.busy
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Text(title),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final error = _localError ?? (_submitted ? widget.errorMessage : null);
    return Theme(
      data: ThemeData.dark(useMaterial3: true),
      child: Scaffold(
        backgroundColor: const Color(0xFF030A14),
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(-1.1, -1.1),
              radius: 1.5,
              colors: [Color(0xFF102C56), Color(0xFF030A14)],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 448),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 32, 20, 28),
                  children: [
                    const Center(child: MoldatkMark()),
                    const SizedBox(height: 12),
                    const Text(
                      'مولدتك',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const Text(
                      'إدارة أسهل .. لحياة أريح',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                    const SizedBox(height: 36),
                    if (_step == _LoginStep.accounts) ...[
                      const Text(
                        'اختر حسابك',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'اضغط على البطاقة لتسجيل الدخول بسرعة',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted),
                      ),
                      const SizedBox(height: 24),
                      for (final card in _cards) ...[
                        Card(
                          color: const Color(0xFF0D192A),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                            side: const BorderSide(color: Color(0xFF334155)),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.all(14),
                            leading: Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: const Color(0xFF162943),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Icon(
                                card.role == 'جابي'
                                    ? Icons.person_outline
                                    : Icons.factory_outlined,
                                color: blue,
                                size: 32,
                              ),
                            ),
                            title: Text(
                              card.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            subtitle: Text(
                              card.role,
                              style: const TextStyle(color: blue),
                            ),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: widget.busy
                                ? null
                                : () => _changeStep(_LoginStep.secret, card),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: blue,
                          backgroundColor: const Color(0xFF0C1A2F),
                          minimumSize: const Size(0, 56),
                          side: const BorderSide(color: Color(0xFF345B95)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        onPressed: widget.busy
                            ? null
                            : () => _changeStep(_LoginStep.identifier),
                        icon: const Icon(Icons.add),
                        label: const Text(
                          'إضافة حساب آخر',
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                      if (_cards.isEmpty) ...[
                        const SizedBox(height: 16),
                        const Text(
                          'أضف حسابك مرة واحدة، وبعدها يظهر هنا للدخول السريع.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                      ],
                    ] else ...[
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: widget.busy
                              ? null
                              : () => _changeStep(_LoginStep.accounts),
                          icon: const Icon(Icons.arrow_forward, color: blue),
                          label: const Text(
                            'الحسابات',
                            style: TextStyle(color: blue),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0C1728),
                          borderRadius: BorderRadius.circular(30),
                          border: Border.all(color: const Color(0xFF334155)),
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: const Color(0xFF142D57),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Icon(
                                _step == _LoginStep.identifier
                                    ? Icons.smartphone
                                    : Icons.lock_outline,
                                color: blue,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              _selected?.name ??
                                  (_step == _LoginStep.identifier
                                      ? 'إضافة حساب جديد'
                                      : 'تأكيد الحساب'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _step == _LoginStep.identifier
                                  ? 'أدخل رقم الهاتف أو البريد الإلكتروني'
                                  : 'أدخل رمز الحساب للمتابعة',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: muted,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 20),
                            if (error != null) ...[
                              Text(
                                error,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Color(0xFFFDA4AF),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            if (_step == _LoginStep.identifier)
                              TextField(
                                controller: _identifier,
                                enabled: !widget.busy,
                                autocorrect: false,
                                textAlign: TextAlign.center,
                                keyboardType: TextInputType.emailAddress,
                                decoration: _decoration(
                                  'رقم الهاتف أو البريد الإلكتروني',
                                ),
                                onSubmitted: (_) => _next(),
                              )
                            else
                              TextField(
                                controller: _secret,
                                enabled: !widget.busy,
                                textAlign: TextAlign.center,
                                obscureText: !_showSecret,
                                autocorrect: false,
                                enableSuggestions: false,
                                decoration: _decoration(
                                  'رمز الحساب أو كلمة المرور',
                                  suffix: IconButton(
                                    onPressed: () => setState(
                                      () => _showSecret = !_showSecret,
                                    ),
                                    icon: Icon(
                                      _showSecret
                                          ? Icons.visibility_off
                                          : Icons.visibility,
                                    ),
                                  ),
                                ),
                                onSubmitted: (_) => _next(),
                              ),
                            const SizedBox(height: 16),
                            _button(
                              _step == _LoginStep.identifier
                                  ? 'متابعة'
                                  : 'تسجيل الدخول',
                              _next,
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 40),
                    const Text(
                      'دخول آمن • لا يتم حفظ كلمة المرور أو رمز الحساب',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'معاينة القراءة فقط — تتطلب اتصالاً بالخادم',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
