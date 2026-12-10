import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/storage/encrypted_subscriber_cache.dart';
import '../../cashbox/domain/cashbox_snapshot.dart';
import '../../cashbox/domain/cashbox_reset_command.dart';
import '../../cashbox/domain/cashbox_reset_coordinator.dart';
import '../../cashbox/data/pending_cashbox_reset_store.dart';
import '../../reports/domain/monthly_report.dart';
import 'operations_dashboard.dart';
import 'device_activation_scan_screen.dart';
import 'legacy_owner_dashboard.dart';
import 'legacy_owner_navigation.dart';
import 'legacy_generator_monitor.dart';
import 'generator_settings_overview.dart';
import '../../settings/domain/line_settings_command.dart';
import '../../settings/domain/month_activation_command.dart';
import '../../settings/domain/initial_tariff_command.dart';
import '../../settings/domain/initial_tariff_coordinator.dart';
import '../../settings/data/pending_initial_tariff_store.dart';
import '../../settings/presentation/initial_tariff_dialog.dart';
import '../../settings/domain/month_activation_coordinator.dart';
import '../../settings/data/pending_month_activation_store.dart';
import '../../settings/presentation/month_tariff_dialog.dart';
import '../../settings/domain/active_tariff_preview_request.dart';
import '../../settings/domain/empty_active_tariff_command.dart';
import '../../settings/domain/empty_active_tariff_coordinator.dart';
import '../../settings/data/pending_empty_active_tariff_store.dart';
import '../../settings/presentation/active_tariff_dialog.dart';
import '../../settings/presentation/line_settings_dialog.dart';
import '../../printing/data/sunmi_printer_discovery.dart';
import '../../printing/domain/confirmed_receipt_payload.dart';
import '../../../core/storage/local_subscriber_cache_file.dart';
import '../../subscribers/data/subscriber_snapshot_sync.dart';
import '../../payments/data/pending_payment_store.dart';
import '../../payments/data/pending_reversal_store.dart';
import '../../payments/data/staging_payment_rpc.dart';
import '../../payments/domain/payment_collection_coordinator.dart';
import '../../payments/domain/payment_command.dart';
import '../../payments/domain/payment_recovery_coordinator.dart';
import '../../payments/domain/payment_reversal_command.dart';
import '../../payments/domain/payment_reversal_coordinator.dart';
import '../../subscribers/data/pending_subscriber_creation_store.dart';
import '../../subscribers/domain/subscriber_create_command.dart';
import '../../subscribers/domain/subscriber_creation_coordinator.dart';
import '../../subscribers/domain/subscriber_draft.dart';
import '../../subscribers/domain/subscriber_profile_command.dart';
import '../../subscribers/domain/subscriber_line_command.dart';
import '../../subscribers/domain/subscriber_service_command.dart';
import '../../subscribers/domain/subscriber_service_coordinator.dart';
import '../../subscribers/data/pending_subscriber_service_store.dart';
import '../../subscribers/presentation/subscriber_detail_screen.dart';
import '../../subscribers/presentation/subscriber_draft_form.dart';
import '../../subscribers/presentation/subscribers_screen.dart';
import '../data/secure_session_store.dart';
import '../data/staging_config.dart';
import '../data/staging_session_gateway.dart';
import '../domain/operator_account.dart';
import '../domain/session_controller.dart';
import '../domain/subscription_access.dart';

/// A business conflict is a normal result, not a session failure.
@visibleForTesting
Future<bool> hasBlockingSubscriberCreationOperation(
  SessionController session,
  Iterable<Future<Object?> Function(OperatorAccount)> pendingReads,
) => session.readAuthorized((account) async {
  for (final read in pendingReads) {
    if (await read(account) != null) return true;
  }
  return false;
});

/// Internal staging flow. Financial operations are opt-in and owner-only.
class StagingSessionScreen extends StatefulWidget {
  const StagingSessionScreen({required this.config, this.gateway, super.key});

  final StagingConfig config;
  @visibleForTesting
  final StagingSessionGateway? gateway;

  @override
  State<StagingSessionScreen> createState() => _StagingSessionScreenState();
}

class _StagingSessionScreenState extends State<StagingSessionScreen>
    with WidgetsBindingObserver {
  late final SessionController _session;
  late final StagingSessionGateway _gateway;
  late final PendingPaymentStore _pendingPayments;
  late final PaymentCollectionCoordinator _collection;
  late final PaymentRecoveryCoordinator _recovery;
  late final PendingSubscriberCreationStore _pendingCreation;
  late final SubscriberCreationCoordinator _creation;
  late final PendingReversalStore _pendingReversal;
  late final PaymentReversalCoordinator _reversal;
  late final LocalSubscriberCacheFile _cacheFile;
  late final PendingCashboxResetStore _pendingReset;
  late final CashboxResetCoordinator _reset;
  late final PendingSubscriberServiceStore _pendingService;
  late final SubscriberServiceCoordinator _service;
  late final PendingMonthActivationStore _pendingMonth;
  late final MonthActivationCoordinator _monthActivation;
  late final PendingInitialTariffStore _pendingInitial;
  late final InitialTariffCoordinator _initialTariff;
  late final PendingEmptyActiveTariffStore _pendingActive;
  late final EmptyActiveTariffCoordinator _activeEdit;
  CachedSubscriberSnapshot? _historicalSnapshot;
  CashboxSnapshot? _cashbox;
  MonthlyReport? _monthlyReport;
  MonthlyReport? _dashboardReport;
  int? _dashboardBalance;
  SubscriberDraftContext? _settingsOverview;
  static const _cacheEnabled = bool.fromEnvironment(
    'ENABLE_STAGING_LOCAL_CACHE',
  );
  bool _paymentBusy = false;
  String? _paymentMessage;
  final _form = GlobalKey<FormState>();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  Timer? _refresh;
  bool _failed = false;
  bool _openingActivation = false;
  bool _foreground = true;
  bool _showSubscribers = false;
  bool _showSettingsMenu = false;
  bool _showGenerator = false;
  String? _selectedSubscriberId;
  bool _showDraft = false;
  int _draftRequest = 0;
  SubscriberDraftContext? _draftOptions;

  @override
  void initState() {
    super.initState();
    _gateway = widget.gateway ?? StagingSessionGateway(widget.config);
    _session = SessionController(_gateway);
    _pendingPayments = PendingPaymentStore(
      widget.config,
      const PlatformSecretStorage(),
    );
    _collection = PaymentCollectionCoordinator(
      _session,
      _pendingPayments,
      _gateway.collectPayment,
    );
    _recovery = PaymentRecoveryCoordinator(
      _session,
      _pendingPayments,
      _gateway.lookupPayment,
    );
    _pendingCreation = PendingSubscriberCreationStore(
      widget.config,
      const PlatformSecretStorage(),
    );
    _creation = SubscriberCreationCoordinator(
      _session,
      _pendingCreation,
      _gateway.readCreationEpoch,
      _gateway.createSubscriber,
    );
    _pendingReversal = PendingReversalStore(
      widget.config,
      const PlatformSecretStorage(),
    );
    _reversal = PaymentReversalCoordinator(
      _session,
      _pendingReversal,
      _gateway.reversePayment,
    );
    _pendingReset = PendingCashboxResetStore(
      widget.config,
      const PlatformSecretStorage(),
    );
    _reset = CashboxResetCoordinator(
      _session,
      _pendingReset,
      _gateway.resetCashbox,
    );
    _pendingService = PendingSubscriberServiceStore(
      widget.config,
      const PlatformSecretStorage(),
    );
    _service = SubscriberServiceCoordinator(
      _session,
      _pendingService,
      _gateway.editService,
    );
    _pendingMonth = PendingMonthActivationStore(
      widget.config,
      const PlatformSecretStorage(),
    );
    _monthActivation = MonthActivationCoordinator(
      _session,
      _pendingMonth,
      _gateway.activateMonth,
    );
    _pendingInitial = PendingInitialTariffStore(
      widget.config,
      const PlatformSecretStorage(),
    );
    _initialTariff = InitialTariffCoordinator(
      _session,
      _pendingInitial,
      _gateway.initialTariff,
    );
    _pendingActive = PendingEmptyActiveTariffStore(
      widget.config,
      const PlatformSecretStorage(),
    );
    _activeEdit = EmptyActiveTariffCoordinator(
      _session,
      _pendingActive,
      _gateway.editEmptyActiveTariff,
    );
    _cacheFile = LocalSubscriberCacheFile(
      widget.config,
      const PlatformSecretStorage(),
    );
    _session.addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _foreground) unawaited(_session.restore());
    });
    _refresh = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_foreground &&
          _session.hasSession &&
          !_session.busy &&
          !_paymentBusy) {
        if (_session.phase != SessionPhase.denied) {
          unawaited(_session.revalidate(quiet: true));
        }
      }
    });
  }

  Future<void> _refreshDashboard() async {
    final account = _session.account;
    if (account == null ||
        account.role != OperatorRole.owner ||
        !_foreground ||
        _session.busy ||
        _paymentBusy) {
      return;
    }
    setState(() {
      _paymentBusy = true;
      _dashboardReport = null;
      _dashboardBalance = null;
      _paymentMessage = null;
    });
    MonthlyReport? report;
    int? balance;
    try {
      final now = DateTime.now().toUtc().add(const Duration(hours: 3));
      final month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
      report = await _session.readAuthorized(
        (verified) => _gateway.readMonthlyReport(verified, month),
      );
      if (_sameVisibleOwner(account)) {
        final cashbox = await _session.readAuthorized(_gateway.readCashbox);
        balance = cashbox.balance;
      }
    } catch (_) {
      report = null;
      balance = null;
    } finally {
      if (mounted) {
        setState(() {
          _paymentBusy = false;
          if (_sameVisibleOwner(account)) {
            _dashboardReport = report;
            _dashboardBalance = balance;
            if (report == null) {
              _paymentMessage = 'الحسابات الشهرية غير متاحة أو غير مؤكدة.';
            }
          }
        });
      }
    }
  }

  void _changed() {
    if (!mounted) return;
    setState(() {
      if (_session.phase == SessionPhase.signedOut) _paymentMessage = null;
      if (_session.phase != SessionPhase.active &&
          _session.phase != SessionPhase.checking) {
        _showSettingsMenu = false;
        _showGenerator = false;
        _cashbox = null;
        _monthlyReport = null;
        _dashboardReport = null;
        _dashboardBalance = null;
        _settingsOverview = null;
        _historicalSnapshot = null;
        _showSubscribers = false;
        _selectedSubscriberId = null;
        _clearDraft();
      }
    });
  }

  bool get _canInitialTariff =>
      StagingPaymentRpc.initialTariffEnabled &&
      _foreground &&
      !_session.busy &&
      !_paymentBusy &&
      _session.account?.role == OperatorRole.owner;

  Future<void> _runInitialTariff({required bool retry}) async {
    if (!_canInitialTariff) return;
    final account = _session.account!;
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
      _historicalSnapshot = null;
      _settingsOverview = null;
      _showSubscribers = false;
      _selectedSubscriberId = null;
      _clearDraft();
    });
    String? message;
    try {
      final pending = await _session.readAuthorized((verified) async {
        if (await _pendingPayments.load(verified) != null ||
            await _pendingCreation.load(verified) != null ||
            await _pendingReversal.load(verified) != null ||
            await _pendingReset.load(verified) != null ||
            await _pendingService.load(verified) != null ||
            await _pendingMonth.load(verified) != null ||
            await _pendingActive.load(verified) != null) {
          throw StateError('Unresolved operation');
        }
        return _pendingInitial.load(verified);
      });
      if (!_sameVisibleOwner(account)) return;
      final InitialTariffCommand command;
      if (retry) {
        if (pending == null) {
          message = 'لا توجد تسعيرة أولى معلقة.';
          return;
        }
        command = pending;
      } else {
        if (pending != null) {
          message = 'استعد طلب التسعيرة الأولى المعلق.';
          return;
        }
        final options = await _session.readAuthorized(
          _gateway.readDraftOptions,
        );
        if (!mounted || !_sameVisibleOwner(account)) return;
        if (options.hasPricing || options.history.isNotEmpty) {
          message = 'توجد تسعيرات سابقة. لا يمكن إنشاء تسعيرة أولى.';
          return;
        }
        final proposed = await showDialog<InitialTariffCommand>(
          context: context,
          builder: (_) =>
              InitialTariffDialog(account: account, options: options),
        );
        if (!_sameVisibleOwner(account) || proposed == null) return;
        command = proposed;
      }
      if (!mounted || !_sameVisibleOwner(account)) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) =>
            InitialTariffConfirmation(command: command, retry: retry),
      );
      if (!_sameVisibleOwner(account) || confirmed != true) return;
      if (retry) {
        await _initialTariff.retry(command);
      } else {
        await _initialTariff.save(command);
      }
      message = 'تم تأكيد التسعيرة الأولى. لم تصدر أي فواتير.';
    } catch (_) {
      message = 'تعذر تأكيد التسعيرة الأولى. راجع الطلب المعلق.';
    } finally {
      if (mounted) {
        setState(() {
          _paymentBusy = false;
          if (_sameVisibleOwner(account)) _paymentMessage = message;
        });
      }
    }
  }

  bool get _canPreviewActiveTariff =>
      StagingPaymentRpc.activeTariffPreviewEnabled &&
      _foreground &&
      !_session.busy &&
      !_paymentBusy &&
      _session.account?.role == OperatorRole.owner;

  Future<void> _runActiveTariffPreview({bool retry = false}) async {
    if (!_canPreviewActiveTariff ||
        (retry &&
            !StagingPaymentRpc.emptyActiveTariffEditEnabled &&
            !StagingPaymentRpc.unpaidActiveTariffEditEnabled)) {
      return;
    }
    final account = _session.account!;
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _settingsOverview = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
      _historicalSnapshot = null;
      _showSubscribers = false;
      _selectedSubscriberId = null;
      _clearDraft();
    });
    String? message;
    try {
      final pending = await _session.readAuthorized((verified) async {
        if (await _pendingPayments.load(verified) != null ||
            await _pendingCreation.load(verified) != null ||
            await _pendingReversal.load(verified) != null ||
            await _pendingReset.load(verified) != null ||
            await _pendingService.load(verified) != null ||
            await _pendingInitial.load(verified) != null ||
            await _pendingMonth.load(verified) != null) {
          throw StateError('Unresolved operation');
        }
        return _pendingActive.load(verified);
      });
      if (!mounted || !_sameVisibleOwner(account)) return;
      if (retry) {
        if (pending == null) {
          message = 'لا يوجد تعديل تسعيرة معلق.';
          return;
        }
        if (pending.isUnpaid
            ? !StagingPaymentRpc.unpaidActiveTariffEditEnabled
            : !StagingPaymentRpc.emptyActiveTariffEditEnabled) {
          message = 'استعادة هذا الطلب معطلة في هذا البناء.';
          return;
        }
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (_) => EmptyActiveTariffConfirmation(command: pending),
        );
        if (!_sameVisibleOwner(account) || confirmed != true) return;
        await _activeEdit.retry(pending);
        message = pending.isUnpaid
            ? 'تم تأكيد إعادة احتساب الفواتير غير المسددة.'
            : 'تم تأكيد تعديل التسعيرة دون تغيير الفواتير.';
        return;
      }
      if (pending != null) {
        message = 'استعد تعديل التسعيرة المعلق أولاً.';
        return;
      }
      final options = await _session.readAuthorized(_gateway.readDraftOptions);
      if (!mounted || !_sameVisibleOwner(account)) return;
      if (!options.hasPricing) {
        message = 'لا توجد تسعيرة نشطة.';
        return;
      }
      final request = await showDialog<ActiveTariffPreviewRequest>(
        context: context,
        builder: (_) => ActiveTariffDialog(account: account, options: options),
      );
      if (!mounted || !_sameVisibleOwner(account) || request == null) return;
      final preview = await _session.readAuthorized(
        (verified) => _gateway.previewActiveTariff(verified, request),
      );
      if (!mounted || !_sameVisibleOwner(account)) return;
      if (preview.financialReviewRequired &&
          StagingPaymentRpc.unpaidActiveTariffEditEnabled) {
        final projected = await _session.readAuthorized(
          (verified) => _gateway.previewUnpaidActiveTariff(verified, request),
        );
        if (!mounted || !_sameVisibleOwner(account)) return;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (_) => UnpaidActiveTariffConfirmation(preview: projected),
        );
        if (!_sameVisibleOwner(account) || confirmed != true) return;
        final command = EmptyActiveTariffCommand.prepareUnpaid(
          account,
          projected,
        );
        await _activeEdit.save(command);
        message = 'تم تأكيد إعادة احتساب الفواتير غير المسددة.';
        return;
      }
      final allowed =
          StagingPaymentRpc.emptyActiveTariffEditEnabled &&
          !preview.financialReviewRequired;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) =>
            ActiveTariffPreviewDialog(preview: preview, canSave: allowed),
      );
      if (!_sameVisibleOwner(account) || confirmed != true || !allowed) {
        message = 'تمت المعاينة فقط دون تغيير الحسابات.';
        return;
      }
      final command = EmptyActiveTariffCommand.prepare(account, preview);
      await _activeEdit.save(command);
      message = 'تم تأكيد تعديل التسعيرة دون تغيير الفواتير.';
    } catch (_) {
      message = 'تعذر تأكيد التسعيرة. راجع الطلب المعلق والاتصال.';
    } finally {
      if (mounted) {
        setState(() {
          _paymentBusy = false;
          if (_sameVisibleOwner(account)) _paymentMessage = message;
        });
      }
    }
  }

  bool get _canPreviewMonth =>
      StagingPaymentRpc.monthPreviewEnabled &&
      _foreground &&
      !_session.busy &&
      !_paymentBusy &&
      _session.account?.role == OperatorRole.owner;

  bool get _canActivateMonth =>
      _canPreviewMonth && StagingPaymentRpc.monthActivationEnabled;

  Future<void> _runMonth({required bool retry}) async {
    if (!_canPreviewMonth || (retry && !_canActivateMonth)) return;
    final account = _session.account!;
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
      _historicalSnapshot = null;
      _settingsOverview = null;
      _showSubscribers = false;
      _selectedSubscriberId = null;
      _clearDraft();
    });
    String? message;
    try {
      final pending = await _session.readAuthorized((verified) async {
        if (await _pendingPayments.load(verified) != null ||
            await _pendingCreation.load(verified) != null ||
            await _pendingReversal.load(verified) != null ||
            await _pendingReset.load(verified) != null ||
            await _pendingService.load(verified) != null) {
          throw StateError('Unresolved operation');
        }
        if (await _pendingActive.load(verified) != null ||
            await _pendingInitial.load(verified) != null) {
          throw StateError('Pending initial tariff');
        }
        return _pendingMonth.load(verified);
      });
      if (!_sameVisibleOwner(account)) return;
      final MonthActivationCommand command;
      if (retry) {
        if (pending == null) {
          message = 'لا يوجد اعتماد شهر معلق.';
          return;
        }
        command = pending;
        if (!mounted) return;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => MonthBillingConfirmation(
            preview: pending.preview,
            canActivate: true,
            retry: true,
          ),
        );
        if (!_sameVisibleOwner(account) || confirmed != true) return;
      } else {
        if (pending != null) {
          message = 'استعد اعتماد الشهر المعلق أولاً.';
          return;
        }
        final options = await _session.readAuthorized(
          _gateway.readDraftOptions,
        );
        if (!mounted || !_sameVisibleOwner(account)) return;
        if (!options.hasPricing) {
          message =
              'لا توجد تسعيرة نشطة. استخدم إعداد التسعيرة الأولى للحساب الجديد.';
          return;
        }
        final request = await showDialog<MonthPreviewRequest>(
          context: context,
          builder: (_) => MonthTariffDialog(account: account, options: options),
        );
        if (!_sameVisibleOwner(account) || request == null) return;
        final preview = await _session.readAuthorized(
          (verified) => _gateway.previewMonth(verified, request),
        );
        if (!mounted || !_sameVisibleOwner(account)) return;
        final now = DateTime.now().toUtc().add(const Duration(hours: 3));
        final todayMonth =
            '${now.year}-${now.month.toString().padLeft(2, '0')}';
        final allowed =
            StagingPaymentRpc.monthActivationEnabled &&
            preview.zeroCharge == 0 &&
            preview.month.compareTo(todayMonth) <= 0;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (_) =>
              MonthBillingConfirmation(preview: preview, canActivate: allowed),
        );
        if (!_sameVisibleOwner(account) || confirmed != true || !allowed) {
          return;
        }
        command = MonthActivationCommand.prepare(account, preview);
      }
      if (retry) {
        await _monthActivation.retry(command);
      } else {
        await _monthActivation.save(command);
      }
      message =
          'تم تأكيد اعتماد شهر ${command.preview.month}. '
          'أعد قراءة الحسابات والتسعيرة الحالية.';
    } catch (_) {
      message =
          'تعذر تأكيد معاينة أو اعتماد الشهر. '
          'راجع الطلب المعلق قبل إنشاء اعتماد جديد.';
    } finally {
      if (mounted) {
        setState(() {
          _paymentBusy = false;
          if (_sameVisibleOwner(account)) _paymentMessage = message;
        });
      }
    }
  }

  Future<void> _openSettingsOverview() async {
    final account = _session.account;
    if (account == null ||
        account.role != OperatorRole.owner ||
        !_foreground ||
        _session.busy ||
        _paymentBusy) {
      return;
    }
    setState(() {
      _paymentBusy = true;
      _settingsOverview = null;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
      _historicalSnapshot = null;
      _showSubscribers = false;
      _selectedSubscriberId = null;
      _clearDraft();
    });
    SubscriberDraftContext? options;
    String? message;
    try {
      final verifiedOptions = await _session.readAuthorized(
        _gateway.readDraftOptions,
      );
      if (verifiedOptions.actorId != account.userId ||
          verifiedOptions.generatorId != account.generatorId ||
          verifiedOptions.syncEpoch == null) {
        throw StateError('Settings scope mismatch');
      }
      options = verifiedOptions;
    } catch (_) {
      options = null;
      message = 'تعذر التحقق من إعدادات المولدة.';
    } finally {
      if (mounted) {
        setState(() {
          _paymentBusy = false;
          if (_sameVisibleOwner(account)) {
            _settingsOverview = options;
            _paymentMessage = message;
          }
        });
      }
    }
  }

  Future<void> _editLineSettings(SubscriberLineOption? line) async {
    final account = _session.account;
    final options = _settingsOverview;
    if (!StagingPaymentRpc.lineSettingsEnabled ||
        account == null ||
        account.role != OperatorRole.owner ||
        options == null ||
        !_foreground ||
        _session.busy ||
        _paymentBusy) {
      return;
    }
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
    });
    SubscriberDraftContext? refreshed;
    String? message;
    try {
      final command = await showDialog<LineSettingsCommand>(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            LineSettingsDialog(account: account, options: options, line: line),
      );
      if (!_sameVisibleOwner(account) || command == null) return;
      // Recheck authorization and all pending financial operations before
      // dispatch. The server validates the optimistic version and live load.
      await _session.writeAuthorized((verified) async {
        command.assertAccount(verified);
        if (await _pendingPayments.load(verified) != null ||
            await _pendingCreation.load(verified) != null ||
            await _pendingReversal.load(verified) != null ||
            await _pendingActive.load(verified) != null ||
            await _pendingInitial.load(verified) != null ||
            await _pendingMonth.load(verified) != null ||
            await _pendingService.load(verified) != null ||
            await _pendingReset.load(verified) != null) {
          throw StateError('Unresolved operation');
        }
        final reply = await _gateway.saveLineSettings(verified, command);
        command.verifyReceipt(reply);
      });
      message = 'تم حفظ الكابينة في الاختبار دون تغيير الحسابات المالية.';
      try {
        final next = await _session.readAuthorized(_gateway.readDraftOptions);
        if (next.actorId != account.userId ||
            next.generatorId != account.generatorId ||
            next.syncEpoch == null) {
          throw StateError('Settings scope changed');
        }
        refreshed = next;
      } catch (_) {
        message = 'تم الحفظ، لكن تعذر تحديث قائمة الكابينات.';
      }
    } catch (_) {
      message = 'تعذر تأكيد الحفظ. أعد قراءة الكابينات قبل أي محاولة جديدة.';
    } finally {
      if (mounted) {
        setState(() {
          _paymentBusy = false;
          if (_sameVisibleOwner(account) && message != null) {
            _settingsOverview = refreshed;
            _paymentMessage = message;
          }
        });
      }
    }
  }

  Future<void> _openCashbox() async {
    final account = _session.account;
    if (account?.role != OperatorRole.owner ||
        !_foreground ||
        _session.busy ||
        _paymentBusy) {
      return;
    }
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
      _historicalSnapshot = null;
      _selectedSubscriberId = null;
      _showSubscribers = false;
      _clearDraft();
    });
    CashboxSnapshot? result;
    try {
      result = await _session.readAuthorized(_gateway.readCashbox);
    } catch (_) {
      // Never substitute a zero or a cached estimate for a failed read.
    }
    if (!mounted) return;
    setState(() {
      _paymentBusy = false;
      if (_sameVisibleOwner(account!)) {
        _cashbox = result;
        if (result == null) {
          _paymentMessage = 'تعذر قراءة رصيد الصندوق من السيرفر.';
        }
      }
    });
  }

  bool get _canSaveService =>
      StagingPaymentRpc.serviceEnabled &&
      _foreground &&
      !_session.busy &&
      !_paymentBusy &&
      _session.account?.role == OperatorRole.owner;

  Future<void> _saveService(SubscriberServiceCommand command) =>
      _runService(command);

  Future<void> _retryService() => _runService(null);

  Future<void> _runService(SubscriberServiceCommand? proposed) async {
    if (!_canSaveService) return;
    final account = _session.account!;
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
      _historicalSnapshot = null;
      _settingsOverview = null;
    });
    String? message;
    try {
      final pending = await _session.readAuthorized((verified) async {
        if (await _pendingPayments.load(verified) != null ||
            await _pendingCreation.load(verified) != null ||
            await _pendingReversal.load(verified) != null ||
            await _pendingReset.load(verified) != null) {
          throw StateError('Other unresolved operation');
        }
        if (await _pendingActive.load(verified) != null ||
            await _pendingInitial.load(verified) != null ||
            await _pendingMonth.load(verified) != null) {
          throw StateError('Pending month activation');
        }
        return _pendingService.load(verified);
      });
      if (!_sameVisibleOwner(account)) return;
      if (proposed != null) {
        if (pending != null) {
          message = 'استعد تعديل الاشتراك المعلق أولاً.';
          return;
        }
        await _service.save(proposed);
      } else {
        if (pending == null) {
          message = 'لا يوجد تعديل اشتراك معلق.';
          return;
        }
        if (!mounted) return;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('استعادة تعديل الاشتراك'),
            content: Text(
              'المشترك: ${pending.payload['subscriberId']}\n'
              'الأمبيرات: ${pending.payload['amperes']}\n'
              'الدين المتوقع: ${pending.plan.totalOutstanding} د.ع\n'
              'سيعاد إرسال الطلب الأصلي فقط عند تأكيدك.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('رجوع'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('استعادة الطلب الأصلي'),
              ),
            ],
          ),
        );
        if (!_sameVisibleOwner(account) || confirmed != true) return;
        await _service.retry(pending);
      }
      message = 'تم تأكيد تعديل الاشتراك. أعد فتح المشترك لقراءة الدين الحالي.';
    } catch (_) {
      message = 'تعذر تأكيد التعديل. تحقق من الطلب المعلق قبل أي تعديل جديد.';
    } finally {
      if (mounted) {
        setState(() {
          _paymentBusy = false;
          if (_sameVisibleOwner(account)) {
            _paymentMessage = message;
            _selectedSubscriberId = null;
            _showSubscribers = false;
            _clearDraft();
          }
        });
      }
    }
  }

  bool get _canResetCashbox =>
      StagingPaymentRpc.cashboxResetEnabled &&
      _foreground &&
      !_session.busy &&
      !_paymentBusy &&
      _session.account?.role == OperatorRole.owner;

  Future<void> _runCashboxReset({required bool retry}) async {
    if (!_canResetCashbox) return;
    final account = _session.account!;
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
      _historicalSnapshot = null;
      _showSubscribers = false;
      _selectedSubscriberId = null;
      _clearDraft();
    });
    CashboxSnapshot? refreshed;
    String? message;
    try {
      final pending = await _session.readAuthorized((verified) async {
        if (await _pendingPayments.load(verified) != null ||
            await _pendingCreation.load(verified) != null ||
            await _pendingReversal.load(verified) != null) {
          throw StateError('Other unresolved operation');
        }
        if (await _pendingActive.load(verified) != null ||
            await _pendingInitial.load(verified) != null ||
            await _pendingMonth.load(verified) != null ||
            await _pendingService.load(verified) != null) {
          throw StateError('Pending service adjustment');
        }
        return _pendingReset.load(verified);
      });
      if (!_sameVisibleOwner(account)) return;
      final CashboxResetCommand command;
      if (retry) {
        if (pending == null) {
          message = 'لا يوجد تصفير معلق.';
          return;
        }
        command = pending;
      } else {
        if (pending != null) {
          message = 'استعد طلب التصفير المعلق أولاً.';
          return;
        }
        command = await _session.readAuthorized(_gateway.prepareCashboxReset);
      }
      if (!mounted || !_sameVisibleOwner(account)) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(retry ? 'استعادة التصفير المعلق' : 'تأكيد تصفير الصندوق'),
          content: Text(
            'الرصيد المرتبط بالطلب: ${command.payload['expectedBalance']} د.ع\n'
            'سيبقى سجل التسديد والفواتير محفوظاً. '
            'لن يتم تصفير المقبوضات الجديدة إذا تغير الصندوق.\n'
            'إذا لم ينفذ الطلب الأصلي سابقاً فقد ينفذ الآن عند تطابق الرصيد.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('رجوع'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(retry ? 'استعادة الطلب الأصلي' : 'تأكيد التصفير'),
            ),
          ],
        ),
      );
      if (!_sameVisibleOwner(account) || confirmed != true) return;
      final event = retry
          ? await _reset.retry(command)
          : await _reset.reset(command);
      // The archived receipt represents the original event, not live cash.
      message = 'تم تأكيد التصفير: ${event.resetId}.';
      try {
        refreshed = await _session.readAuthorized(_gateway.readCashbox);
      } catch (_) {
        message = 'تم تأكيد التصفير، لكن تعذر تحديث الرصيد الحالي.';
      }
    } catch (_) {
      message =
          'تعذر تأكيد التصفير. لا تنشئ طلباً جديداً قبل مراجعة الطلب المعلق.';
    } finally {
      if (mounted) {
        setState(() {
          _paymentBusy = false;
          if (_sameVisibleOwner(account)) {
            _paymentMessage = message;
            _cashbox = refreshed;
          }
        });
      }
    }
  }

  Future<void> _openMonthlyReport() async {
    final account = _session.account;
    if (account == null ||
        account.role != OperatorRole.owner ||
        !_foreground ||
        _session.busy ||
        _paymentBusy) {
      return;
    }
    setState(() {
      _paymentBusy = true;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
      _historicalSnapshot = null;
      _paymentMessage = null;
      _selectedSubscriberId = null;
      _showSubscribers = false;
      _clearDraft();
    });
    String? message;
    MonthlyReport? report;
    try {
      final now = DateTime.now().toUtc().add(const Duration(hours: 3));
      final months = List.generate(36, (i) {
        final month = DateTime(now.year, now.month - i);
        return '${month.year}-${month.month.toString().padLeft(2, '0')}';
      });
      if (!mounted) return;
      final month = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('اختر شهر التقرير'),
          children: [
            for (final month in months)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, month),
                child: Text(month),
              ),
          ],
        ),
      );
      if (!_sameVisibleOwner(account) || month == null) return;
      report = await _session.readAuthorized(
        (verified) => _gateway.readMonthlyReport(verified, month),
      );
      if (report == null) message = 'لا توجد حسابات شهرية مسجلة لهذا الشهر.';
    } catch (_) {
      message = 'تعذر مطابقة الحسابات الشهرية. لم يتم عرض أرقام تقديرية.';
    } finally {
      if (mounted) {
        setState(() {
          _paymentBusy = false;
          if (_sameVisibleOwner(account)) {
            _monthlyReport = report;
            _paymentMessage = message;
          }
        });
      }
    }
  }

  bool get _canPrint =>
      StagingPaymentRpc.enabled &&
      SunmiPrinterDiscovery.stagingReceiptEnabled &&
      _foreground &&
      !_session.busy &&
      !_paymentBusy &&
      _session.account?.role == OperatorRole.owner;

  Future<void> _printConfirmedReceipt() async {
    if (!_canPrint) return;
    final account = _session.account!;
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
    });
    String? message;
    try {
      final requestId = await showDialog<String>(
        context: context,
        builder: (_) => const _PrintReceiptDialog(),
      );
      if (!_sameVisibleOwner(account) || requestId == null) return;
      final printer = const SunmiPrinterDiscovery();
      if (!await printer.isAvailable()) {
        message = 'الطابعة غير متصلة. تحقق من الجهاز وأعد المحاولة.';
        return;
      }
      final result = await _session.readAuthorized((verified) async {
        if (await _pendingActive.load(verified) != null ||
            await _pendingInitial.load(verified) != null ||
            await _pendingMonth.load(verified) != null ||
            await _pendingService.load(verified) != null ||
            await _pendingReset.load(verified) != null ||
            await _pendingReversal.load(verified) != null ||
            await _pendingPayments.load(verified) != null) {
          throw StateError('Unresolved financial request');
        }
        final command = await _pendingPayments.readArchivedCommand(
          verified,
          requestId,
        );
        if (command == null) {
          throw StateError('Receipt not archived');
        }
        final status = await _gateway.lookupPayment(verified, command);
        return ConfirmedReceiptPayload.fromStatus(
          account: verified,
          command: command,
          status: status,
        );
      });
      if (!_sameVisibleOwner(account)) return;
      final submitted = await printer.printStagingReceipt(result);
      message = switch (submitted) {
        SunmiDiagnosticResult.submitted =>
          'أُرسل إيصال الاختبار للطابعة. تحقق من خروج الورقة.',
        SunmiDiagnosticResult.busy => 'الطابعة مشغولة.',
        SunmiDiagnosticResult.unavailable => 'الطابعة غير متاحة.',
        SunmiDiagnosticResult.unknown =>
          'نتيجة الطباعة غير مؤكدة. تحقق من الورقة قبل إعادة الطباعة.',
      };
    } catch (_) {
      message = 'تعذر التحقق من الإيصال أو إرساله. لا يوجد تسديد جديد.';
    } finally {
      if (mounted) {
        setState(() {
          _paymentBusy = false;
          if (_sameVisibleOwner(account)) _paymentMessage = message;
        });
      }
    }
  }

  bool get _canCache =>
      _cacheEnabled &&
      _foreground &&
      !_session.busy &&
      !_paymentBusy &&
      _session.account?.role == OperatorRole.owner;

  Future<void> _runCache({required bool refresh}) async {
    if (!_canCache) return;
    final account = _session.account!;
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
      _historicalSnapshot = null;
      _showSubscribers = false;
      _selectedSubscriberId = null;
      _clearDraft();
    });
    CachedSubscriberSnapshot? result;
    String message;
    try {
      result = await _cacheFile.use((cache) async {
        final sync = SubscriberSnapshotSync(
          _session,
          cache,
          _gateway.readCreationEpoch,
          (account, cursor, size) =>
              _gateway.readSubscribers(account, cursor, pageSize: size),
        );
        if (refresh) await sync.refresh();
        return sync.readHistorical();
      });
      message = result == null
          ? 'لا توجد نسخة محلية صالحة.'
          : 'تم التحقق من النسخة المحلية: ${result.subscribers.length} مشترك.';
    } catch (_) {
      message = 'تعذر التحقق من النسخة المحلية. لم يتم تفعيل العمل دون اتصال.';
    }
    if (!mounted) return;
    setState(() {
      _paymentBusy = false;
      if (_sameVisibleOwner(account)) {
        _historicalSnapshot = result;
        _paymentMessage = message;
      }
    });
  }

  bool get _canStartPayment =>
      StagingPaymentRpc.enabled &&
      _foreground &&
      !_session.busy &&
      !_paymentBusy &&
      _session.account?.role == OperatorRole.owner;

  Future<void> _collectPayment(PaymentCommand command) async {
    if (!_canStartPayment) return;
    final account = _session.account!;
    command.assertAccount(account);
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
    });
    String message;
    try {
      await _session.readAuthorized((verified) async {
        if (await _pendingActive.load(verified) != null ||
            await _pendingInitial.load(verified) != null ||
            await _pendingMonth.load(verified) != null ||
            await _pendingService.load(verified) != null ||
            await _pendingReset.load(verified) != null ||
            await _pendingCreation.load(verified) != null ||
            await _pendingReversal.load(verified) != null) {
          throw StateError('Unresolved subscriber creation');
        }
      });
      final receipt = await _collection.collect(command);
      message =
          'تم تأكيد تسديد الاختبار. رقم الإيصال: ${receipt.receiptNumber}';
    } catch (_) {
      message =
          'تعذر تأكيد النتيجة. تحقق من العملية المعلقة قبل أي تسديد جديد.';
    }
    if (!mounted) return;
    setState(() {
      _paymentBusy = false;
      if (_foreground &&
          _session.account?.userId == account.userId &&
          _session.account?.generatorId == account.generatorId) {
        _paymentMessage = message;
        // Never leave the old balance or payment preview available.
        _selectedSubscriberId = null;
        _showSubscribers = false;
      }
    });
  }

  bool get _canEditProfile =>
      StagingPaymentRpc.profileEnabled &&
      _foreground &&
      !_session.busy &&
      !_paymentBusy &&
      _session.account?.role == OperatorRole.owner;

  Future<void> _saveProfile(SubscriberProfileCommand command) async {
    if (!_canEditProfile) return;
    final account = _session.account!;
    command.assertAccount(account);
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
    });
    String message;
    try {
      await _session.writeAuthorized((verified) async {
        command.assertAccount(verified);
        // No edits while a financial request needs reconciliation.
        if (await _pendingActive.load(verified) != null ||
            await _pendingInitial.load(verified) != null ||
            await _pendingMonth.load(verified) != null ||
            await _pendingService.load(verified) != null ||
            await _pendingReset.load(verified) != null ||
            await _pendingPayments.load(verified) != null ||
            await _pendingCreation.load(verified) != null ||
            await _pendingReversal.load(verified) != null) {
          throw StateError('Unresolved payment');
        }
        final response = await _gateway.editSubscriberProfile(
          verified,
          command,
        );
        return command.verifyReceipt(response);
      });
      message = 'تم تأكيد تعديل بيانات المشترك في الاختبار.';
    } catch (_) {
      message = 'تعذر تأكيد التعديل. أعد قراءة بيانات المشترك قبل أي محاولة.';
    }
    if (!mounted) return;
    setState(() {
      _paymentBusy = false;
      if (_foreground &&
          _session.account?.userId == account.userId &&
          _session.account?.generatorId == account.generatorId) {
        _paymentMessage = message;
        _selectedSubscriberId = null;
        _showSubscribers = false;
      }
    });
  }

  bool get _canMove =>
      StagingPaymentRpc.lineEnabled &&
      _foreground &&
      !_session.busy &&
      !_paymentBusy &&
      _session.account?.role == OperatorRole.owner;

  Future<void> _moveSubscriber(SubscriberLineCommand command) async {
    if (!_canMove) return;
    final account = _session.account!;
    command.assertAccount(account);
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
    });
    String message;
    try {
      await _session.readAuthorized((verified) async {
        command.assertAccount(verified);
        if (await _pendingActive.load(verified) != null ||
            await _pendingInitial.load(verified) != null ||
            await _pendingMonth.load(verified) != null ||
            await _pendingService.load(verified) != null ||
            await _pendingReset.load(verified) != null ||
            await _pendingPayments.load(verified) != null ||
            await _pendingCreation.load(verified) != null ||
            await _pendingReversal.load(verified) != null) {
          throw StateError('Unresolved operation');
        }
      });
      await _session.writeAuthorized((verified) async {
        command.assertAccount(verified);
        final response = await _gateway.moveSubscriber(verified, command);
        return command.verifyReceipt(response);
      });
      message = 'تم تأكيد نقل المشترك في الاختبار.';
    } catch (_) {
      message = 'تعذر تأكيد النقل. أعد قراءة بيانات المشترك قبل المحاولة.';
    }
    if (!mounted) return;
    setState(() {
      _paymentBusy = false;
      if (_foreground &&
          _session.account?.userId == account.userId &&
          _session.account?.generatorId == account.generatorId) {
        _paymentMessage = message;
        _selectedSubscriberId = null;
        _showSubscribers = false;
      }
    });
  }

  Future<void> _retryPendingPayment() async {
    if (!_canStartPayment) return;
    final account = _session.account!;
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
      _historicalSnapshot = null;
    });
    String? message;
    try {
      final pending = await _session.readAuthorized((verified) async {
        if (await _pendingActive.load(verified) != null ||
            await _pendingInitial.load(verified) != null ||
            await _pendingMonth.load(verified) != null ||
            await _pendingService.load(verified) != null ||
            await _pendingReset.load(verified) != null ||
            await _pendingCreation.load(verified) != null ||
            await _pendingReversal.load(verified) != null) {
          throw StateError('Unresolved operation');
        }
        return _pendingPayments.load(verified);
      });
      if (!_sameVisibleOwner(account)) return;
      if (pending == null) {
        message = 'لا توجد عملية تسديد معلقة.';
        return;
      }
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('إعادة إرسال التسديد الأصلي'),
          content: Text(
            'المشترك: ${pending.payload['subscriberId']}\n'
            'المبلغ: ${pending.plan.received} د.ع\n'
            'سيتم التحقق من السيرفر أولاً. إذا لم يُسجل التسديد سابقاً '
            'فقد ينفذ الآن. لا تعِد استلام النقود.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('رجوع'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('تأكيد إعادة الإرسال'),
            ),
          ],
        ),
      );
      if (!_sameVisibleOwner(account) || confirmed != true) return;
      final receipt = await _collection.retryPending(
        confirmed: pending,
        lookup: _gateway.lookupPayment,
      );
      message = 'تم تأكيد الطلب الأصلي: ${receipt.receiptNumber}';
    } catch (_) {
      message = 'تعذر مطابقة الطلب الأصلي. لا تستلم مبلغاً جديداً.';
    } finally {
      if (mounted) {
        setState(() {
          _paymentBusy = false;
          if (_sameVisibleOwner(account) && message != null) {
            _paymentMessage = message;
            _clearDraft();
            _selectedSubscriberId = null;
            _showSubscribers = false;
          }
        });
      }
    }
  }

  Future<void> _recoverPayment() async {
    if (!_canStartPayment) return;
    final account = _session.account!;
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
    });
    String message;
    try {
      final result = await _recovery.recover();
      message = switch (result.state) {
        PaymentRecoveryState.noPending => 'لا توجد عملية تسديد معلقة.',
        PaymentRecoveryState.unconfirmed =>
          'النتيجة غير مؤكدة. لا تسجل تسديداً جديداً قبل المطابقة.',
        PaymentRecoveryState.reversed =>
          'العملية ملغاة. تحتاج مراجعة السجل المالي قبل المتابعة.',
        PaymentRecoveryState.committed =>
          'تمت استعادة الإيصال المؤكد: ${result.receipt!.receiptNumber}',
      };
    } catch (_) {
      message = 'تعذر التحقق من العملية المعلقة. لم تتم إعادة التسديد.';
    }
    if (!mounted) return;
    setState(() {
      _paymentBusy = false;
      if (_foreground &&
          _session.account?.userId == account.userId &&
          _session.account?.generatorId == account.generatorId) {
        _paymentMessage = message;
        _selectedSubscriberId = null;
        _showSubscribers = false;
      }
    });
  }

  bool get _canCreate =>
      StagingPaymentRpc.createEnabled &&
      _foreground &&
      !_session.busy &&
      !_paymentBusy &&
      _session.account?.role == OperatorRole.owner;

  Future<void> _saveSubscriber(SubscriberCreateCommand command) =>
      _runCreation(command);

  Future<void> _retryCreation() => _runCreation(null);

  Future<void> _runCreation(SubscriberCreateCommand? command) async {
    if (!_canCreate) return;
    final account = _session.account!;
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
    });
    String? message;
    var keepDraft = false;
    try {
      final blocked = await hasBlockingSubscriberCreationOperation(_session, [
        _pendingActive.load,
        _pendingInitial.load,
        _pendingMonth.load,
        _pendingService.load,
        _pendingReset.load,
        _pendingPayments.load,
        _pendingReversal.load,
      ]);
      if (blocked) {
        keepDraft = true;
        message = 'أكمل العملية المعلقة قبل إضافة مشترك. لم يُرسل الطلب.';
        return;
      }
      if (command == null) {
        final pending = await _session.readAuthorized(_pendingCreation.load);
        if (pending == null) {
          message = 'لا يوجد طلب إضافة معلق.';
        } else {
          if (!mounted ||
              !_foreground ||
              _session.account?.userId != account.userId ||
              _session.account?.generatorId != account.generatorId) {
            return;
          }
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('استعادة طلب إضافة مشترك'),
              content: Text(
                'المشترك: ${pending.command.payload['fullName']}\n'
                'الدين: ${pending.command.payload['expectedDebtIqd']} د.ع\n'
                'سيعاد إرسال الطلب الأصلي فقط. إذا لم يُحفظ سابقاً فقد ينشئ المشترك.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('إعادة إرسال الطلب الأصلي'),
                ),
              ],
            ),
          );
          if (!mounted ||
              !_foreground ||
              confirmed != true ||
              _session.account?.userId != account.userId ||
              _session.account?.generatorId != account.generatorId) {
            return;
          }
          final receipt = await _creation.retryPending();
          message = 'تم تأكيد طلب الإضافة: ${receipt.subscriberId}';
        }
      } else {
        final receipt = await _creation.create(command);
        message = 'تمت إضافة المشترك في الاختبار: ${receipt.subscriberId}';
      }
    } catch (_) {
      message = 'تعذر تأكيد الإضافة. تحقق من الطلب المعلق قبل إنشاء مشترك آخر.';
    } finally {
      if (mounted) {
        setState(() {
          _paymentBusy = false;
          if (_foreground &&
              _session.account?.userId == account.userId &&
              _session.account?.generatorId == account.generatorId &&
              message != null) {
            _paymentMessage = message;
            if (!keepDraft) {
              _clearDraft();
              _showSubscribers = false;
              _selectedSubscriberId = null;
            }
          }
        });
      }
    }
  }

  bool get _canReverse =>
      StagingPaymentRpc.enabled &&
      StagingPaymentRpc.reversalEnabled &&
      _foreground &&
      !_session.busy &&
      !_paymentBusy &&
      _session.account?.role == OperatorRole.owner;

  bool _sameVisibleOwner(OperatorAccount account) =>
      mounted &&
      _foreground &&
      _session.account?.userId == account.userId &&
      _session.account?.generatorId == account.generatorId;

  Future<void> _runReversal({
    required bool retry,
    String? expectedSubscriberId,
  }) async {
    if (!_canReverse || (retry && expectedSubscriberId != null)) return;
    if (expectedSubscriberId != null &&
        _selectedSubscriberId != expectedSubscriberId) {
      return;
    }
    final account = _session.account!;
    setState(() {
      _paymentBusy = true;
      _paymentMessage = null;
      _cashbox = null;
      _monthlyReport = null;
      _dashboardReport = null;
      _dashboardBalance = null;
    });
    String? message;
    try {
      final pending = await _session.readAuthorized((verified) async {
        if (await _pendingActive.load(verified) != null ||
            await _pendingInitial.load(verified) != null ||
            await _pendingMonth.load(verified) != null ||
            await _pendingService.load(verified) != null ||
            await _pendingReset.load(verified) != null ||
            await _pendingPayments.load(verified) != null ||
            await _pendingCreation.load(verified) != null) {
          throw StateError('Resolve earlier operation first');
        }
        return _pendingReversal.load(verified);
      });
      if (!_sameVisibleOwner(account)) return;
      final PaymentReversalCommand command;
      if (retry) {
        if (pending == null) {
          message = 'لا يوجد طلب إلغاء معلق.';
          return;
        }
        command = pending;
      } else {
        if (pending != null) {
          message = 'استعد طلب الإلغاء المعلق قبل تنفيذ إلغاء جديد.';
          return;
        }
        if (!mounted) return;
        final input = await showDialog<(String, String)>(
          context: context,
          builder: (_) => const _ReversalInputDialog(),
        );
        if (!_sameVisibleOwner(account) || input == null) return;
        final (requestId, reason) = input;
        command = await _session.readAuthorized((verified) async {
          final original = await _pendingPayments.readArchivedCommand(
            verified,
            requestId,
          );
          if (original == null) {
            throw StateError('Receipt unavailable on this device');
          }
          if (expectedSubscriberId != null &&
              original.payload['subscriberId'] != expectedSubscriberId) {
            throw StateError('Receipt belongs to another subscriber');
          }
          final status = await _gateway.lookupPayment(verified, original);
          final detail = await _gateway.readSubscriberDetail(
            verified,
            original.payload['subscriberId'] as String,
          );
          return PaymentReversalCommand.prepare(
            account: verified,
            original: original,
            status: status,
            current: detail,
            reason: reason,
          );
        });
      }
      if (!_sameVisibleOwner(account)) return;
      final confirmed = await _confirmReversal(command, retry: retry);
      if (!_sameVisibleOwner(account) || !confirmed) return;
      if (retry) {
        await _reversal.retryPending();
      } else {
        await _reversal.reverse(command);
      }
      message = 'تم تأكيد إلغاء التسديد في الاختبار وإعادة الدين الأصلي.';
    } catch (_) {
      message =
          'تعذر تأكيد الإلغاء. تحقق من الإيصال والسجل أو استعد الطلب المعلق.';
    } finally {
      if (mounted) {
        setState(() {
          _paymentBusy = false;
          if (_sameVisibleOwner(account) && message != null) {
            _paymentMessage = message;
            _clearDraft();
            _selectedSubscriberId = null;
            _showSubscribers = false;
          }
        });
      }
    }
  }

  Future<bool> _confirmReversal(
    PaymentReversalCommand command, {
    required bool retry,
  }) async {
    final original = command.original;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(retry ? 'استعادة إلغاء معلق' : 'تأكيد إلغاء التسديد'),
            content: Text(
              'الإيصال: REC-${original.payload['requestId']}\n'
              'المبلغ الملغى: ${original.plan.received} د.ع\n'
              'الدين بعد الإلغاء: ${original.plan.debtBefore} د.ع\n'
              'السبب: ${command.payload['reason']}\n'
              'سيتم تعديل السجل المالي. '
              'إعادة الإرسال قد تنفذ الإلغاء إذا لم يكن قد تم سابقاً.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('رجوع'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(
                  retry ? 'إعادة إرسال الطلب الأصلي' : 'تنفيذ الإلغاء',
                ),
              ),
            ],
          ),
        ) ==
        true;
  }

  void _clearDraft() {
    _draftRequest++;
    _showDraft = false;
    _draftOptions = null;
  }

  Future<SubscriberDraftContext> _loadDraft() async {
    final request = ++_draftRequest;
    final options = await _session.readAuthorized(_gateway.readDraftOptions);
    if (!mounted ||
        !_foreground ||
        !_showDraft ||
        _session.phase != SessionPhase.active ||
        request != _draftRequest) {
      throw StateError('Draft closed');
    }
    setState(() => _draftOptions = options);
    return options;
  }

  Future<void> _refreshDraft() async {
    if (_session.busy || !_showDraft) return;
    try {
      await _loadDraft();
    } catch (_) {
      if (mounted && _showDraft && !_session.busy) {
        setState(_clearDraft);
      }
    }
  }

  void _openDraft() {
    setState(() {
      _showSubscribers = false;
      _showDraft = true;
      _draftOptions = null;
    });
    unawaited(_refreshDraft());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      setState(() {
        _foreground = false;
        _showSettingsMenu = false;
        _showGenerator = false;
        _cashbox = null;
        _monthlyReport = null;
        _dashboardReport = null;
        _dashboardBalance = null;
        _settingsOverview = null;
        _historicalSnapshot = null;
        _showSubscribers = false;
        _selectedSubscriberId = null;
        _clearDraft();
      });
      _password.clear();
      // Leaving to install an update (or switching apps) must not revoke the
      // QR-bound device while a background access check is finishing.
      // The page is still hidden and account data is cleared above.
      if (!widget.config.requiresDeviceActivation &&
          (_session.busy || _paymentBusy)) {
        unawaited(_session.signOut());
      }
    } else if (state == AppLifecycleState.resumed) {
      setState(() => _foreground = true);
      if (_session.hasSession) unawaited(_session.revalidate());
      if (_session.restoreDeferred) unawaited(_session.restore());
    }
  }

  Future<void> _scanDeviceActivation() async {
    if (_openingActivation || _session.busy || !_foreground) return;
    setState(() {
      _failed = false;
      _openingActivation = true;
    });
    try {
      final code = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const DeviceActivationScanScreen()),
      );
      if (code == null || !mounted || !_foreground) return;
      await _session.activateDevice(code);
      if (mounted && _foreground && _session.phase == SessionPhase.signedOut) {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted) setState(() => _openingActivation = false);
    }
  }

  Future<void> _submit() async {
    if (_session.busy || !(_form.currentState?.validate() ?? false)) return;
    final identifier = _identifier.text.trim();
    final secret = _password.text;
    setState(() => _failed = false);
    _password.clear();
    FocusScope.of(context).unfocus();
    await _session.signIn(identifier: identifier, secret: secret);
    if (!mounted || !_foreground) return;
    if (_session.phase == SessionPhase.signedOut) {
      setState(() => _failed = true);
    }
  }

  String? _required(String? value) {
    return value == null || value.trim().isEmpty ? 'الحقل مطلوب' : null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refresh?.cancel();
    _session.removeListener(_changed);
    _session.dispose();
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  void _returnHome({
    bool subscribers = false,
    bool add = false,
    bool settings = false,
    bool generator = false,
  }) {
    if (!_foreground ||
        _session.phase != SessionPhase.active ||
        _session.account == null ||
        (_session.busy && (subscribers || add || _session.visiblyBusy)) ||
        _paymentBusy) {
      return;
    }
    setState(() {
      _cashbox = null;
      _monthlyReport = null;
      _settingsOverview = null;
      _historicalSnapshot = null;
      _selectedSubscriberId = null;
      _paymentMessage = null;
      _clearDraft();
      _showSubscribers = subscribers;
      _showSettingsMenu = settings;
      _showGenerator = generator;
    });
    if (add) _openDraft();
  }

  @override
  Widget build(BuildContext context) {
    final account = _session.account;
    final showNavigation =
        _foreground && account != null && _session.phase == SessionPhase.active;
    final ready = showNavigation && !_session.visiblyBusy && !_paymentBusy;
    final owner = account?.role == OperatorRole.owner;
    final selected = _showSubscribers || _selectedSubscriberId != null
        ? LegacyOwnerTab.subscribers
        : _showDraft
        ? LegacyOwnerTab.add
        : _showSettingsMenu ||
              _monthlyReport != null ||
              _settingsOverview != null
        ? LegacyOwnerTab.settings
        : _showGenerator
        ? LegacyOwnerTab.generator
        : LegacyOwnerTab.home;
    return Scaffold(
      appBar: AppBar(
        title: const Text('مولدتك'),
        actions: [
          if (_foreground &&
              _session.hasSession &&
              (_session.phase == SessionPhase.denied ||
                  _session.phase == SessionPhase.unavailable))
            IconButton(
              tooltip: 'الإعدادات',
              icon: const Icon(Icons.settings_outlined),
              onPressed: _openLockedAccountSettings,
            ),
        ],
      ),
      bottomNavigationBar: showNavigation
          ? LegacyOwnerNavigation(
              selected: selected,
              onHome: ready ? () => _returnHome() : null,
              onSubscribers: ready
                  ? () => _returnHome(subscribers: true)
                  : null,
              onAdd: ready && owner ? () => _returnHome(add: true) : null,
              onSettings: ready ? () => _returnHome(settings: true) : null,
              onGenerator: ready && owner
                  ? () => _returnHome(generator: true)
                  : null,
            )
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: _body(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (!_foreground) return const SizedBox.shrink();
    switch (_session.phase) {
      case SessionPhase.signedOut:
        return _loginForm();
      case SessionPhase.checking:
        return _status('جاري التحقق من الجلسة', loading: true);
      case SessionPhase.denied:
        final message = _session.denial == SubscriptionAccess.suspended
            ? 'الحساب موقوف'
            : 'الاشتراك غير فعال';
        return _status(message, retry: true);
      case SessionPhase.unavailable:
        return _status('تعذر التحقق من الاشتراك', retry: true);
      case SessionPhase.active:
        final account = _session.account;
        if (account == null) {
          return _status('تعذر التحقق من الاشتراك', retry: true);
        }
        final role = account.role == OperatorRole.owner
            ? 'صاحب المولدة'
            : 'جابي';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OperationsHeader(
              generator: account.generatorName,
              role: role,
              busy: _session.visiblyBusy || _paymentBusy,
            ),
            const SizedBox(height: 16),
            if (_paymentBusy) const LinearProgressIndicator(),
            if (_paymentMessage != null) ...[
              Text(_paymentMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
            ],
            if (_settingsOverview != null) ...[
              OutlinedButton(
                onPressed: _paymentBusy
                    ? null
                    : () => setState(() => _settingsOverview = null),
                child: const Text('الرجوع'),
              ),
              GeneratorSettingsOverview(
                options: _settingsOverview!,
                enabled: !_session.busy && !_paymentBusy,
                onEditLine: StagingPaymentRpc.lineSettingsEnabled
                    ? _editLineSettings
                    : null,
              ),
            ] else if (_monthlyReport != null) ...[
              OutlinedButton(
                onPressed: () => setState(() => _monthlyReport = null),
                child: const Text('إغلاق التقرير'),
              ),
              _MonthlyReportCard(report: _monthlyReport!),
            ] else if (_cashbox != null) ...[
              OutlinedButton(
                onPressed: () => setState(() => _cashbox = null),
                child: const Text('إغلاق الصندوق'),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('رصيد الصندوق المؤكد وقت القراءة'),
                      Text(
                        '${_cashbox!.balance} د.ع',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Text(
                        'آخر تصفير: ${_cashbox!.resetAt?.toLocal() ?? 'لم يُصفّر'}',
                      ),
                      Text('وقت القراءة: ${_cashbox!.observedAt.toLocal()}'),
                      const Text(
                        'الرصيد عند وقت القراءة، وليس تحديثاً لحظياً.',
                      ),
                      if (StagingPaymentRpc.cashboxResetEnabled)
                        OutlinedButton.icon(
                          onPressed: _canResetCashbox && _cashbox!.balance > 0
                              ? () => _runCashboxReset(retry: false)
                              : null,
                          icon: const Icon(Icons.restart_alt),
                          label: const Text('تصفير الصندوق — اختبار'),
                        ),
                    ],
                  ),
                ),
              ),
            ] else if (_historicalSnapshot != null) ...[
              OutlinedButton(
                onPressed: () => setState(() => _historicalSnapshot = null),
                child: const Text('إغلاق النسخة المحلية'),
              ),
              Text('نسخة تاريخية فقط — ليست بيانات مباشرة.'),
              Text('وقت الحفظ: ${_historicalSnapshot!.capturedAt.toLocal()}'),
              Text('عدد المشتركين: ${_historicalSnapshot!.subscribers.length}'),
              for (final sub in _historicalSnapshot!.subscribers.take(50))
                ListTile(
                  title: Text(sub.name),
                  subtitle: Text('${sub.code} — ${sub.amperes} أمبير'),
                ),
              if (_historicalSnapshot!.subscribers.length > 50)
                const Text('يتم عرض أول 50 مشتركاً من النسخة المحلية.'),
            ] else if (_showDraft) ...[
              OutlinedButton(
                onPressed: _paymentBusy ? null : () => setState(_clearDraft),
                child: const Text('الرجوع'),
              ),
              if (_draftOptions == null)
                const LinearProgressIndicator()
              else
                SubscriberDraftForm(
                  key: ValueKey(_draftOptions!.snapshotKey),
                  options: _draftOptions!,
                  verify: _loadDraft,
                  enabled: !_session.busy && !_paymentBusy,
                  onSave:
                      StagingPaymentRpc.createEnabled &&
                          account.role == OperatorRole.owner
                      ? _saveSubscriber
                      : null,
                ),
            ] else if (_selectedSubscriberId != null &&
                account.role == OperatorRole.owner) ...[
              OutlinedButton(
                onPressed: _paymentBusy
                    ? null
                    : () => setState(() => _selectedSubscriberId = null),
                child: const Text('الرجوع للمشتركين'),
              ),
              SubscriberDetailScreen(
                account: account,
                loadServiceOptions: () =>
                    _session.readAuthorized(_gateway.readDraftOptions),
                onSaveService: StagingPaymentRpc.serviceEnabled
                    ? _saveService
                    : null,
                serviceEnabled:
                    !StagingPaymentRpc.serviceEnabled || _canSaveService,
                onMove: StagingPaymentRpc.lineEnabled ? _moveSubscriber : null,
                lineEnabled: _canMove,
                loadLineOptions: StagingPaymentRpc.lineEnabled
                    ? () => _session.readAuthorized(_gateway.readDraftOptions)
                    : null,
                onCollect: StagingPaymentRpc.enabled ? _collectPayment : null,
                onReverse:
                    StagingPaymentRpc.enabled &&
                        StagingPaymentRpc.reversalEnabled
                    ? (id) =>
                          _runReversal(retry: false, expectedSubscriberId: id)
                    : null,
                reversalEnabled: _canReverse,
                paymentEnabled: !StagingPaymentRpc.enabled || _canStartPayment,
                onSaveProfile: StagingPaymentRpc.profileEnabled
                    ? _saveProfile
                    : null,
                profileEnabled:
                    !StagingPaymentRpc.profileEnabled || _canEditProfile,
                key: ValueKey('${account.userId}:${_selectedSubscriberId!}'),
                load: () {
                  final id = _selectedSubscriberId!;
                  return _session.readAuthorized(
                    (verified) => _gateway.readSubscriberDetail(verified, id),
                  );
                },
              ),
            ] else if (_showSubscribers) ...[
              OutlinedButton(
                onPressed: () => setState(() => _showSubscribers = false),
                child: const Text('الرجوع'),
              ),
              SubscribersScreen(
                key: ValueKey('${account.userId}:${account.generatorId}'),
                onOpen: account.role == OperatorRole.owner && !_session.busy
                    ? (id) => setState(() => _selectedSubscriberId = id)
                    : null,
                load: (afterId) => _session.readAuthorized(
                  (verified) => _gateway.readSubscribers(verified, afterId),
                ),
                loadBilling: account.role == OperatorRole.owner
                    ? () => _session.readAuthorized(
                        _gateway.readActiveMonthlyReport,
                      )
                    : null,
              ),
            ] else if (_showSettingsMenu) ...[
              _settingsMenu(account),
            ] else if (_showGenerator &&
                account.role == OperatorRole.owner) ...[
              const LegacyGeneratorMonitor(),
            ] else ...[
              if (account.role == OperatorRole.owner) ...[
                LegacyOwnerDashboard(
                  report: _dashboardReport,
                  balance: _dashboardBalance,
                  onSubscribers: null,
                  onRefresh: !_session.busy && !_paymentBusy
                      ? _refreshDashboard
                      : null,
                  onCashbox: !_session.busy && !_paymentBusy
                      ? _openCashbox
                      : null,
                  onAdd: null,
                  showAddAction: false,
                  onPricing: !_session.busy && !_paymentBusy
                      ? _openSettingsOverview
                      : null,
                ),
                const SizedBox(height: 16),
              ],
              _operationsHome(account),
            ],
          ],
        );
    }
  }

  Widget _settingsMenu(OperatorAccount account) {
    final owner = account.role == OperatorRole.owner;
    final ready = !_session.busy && !_paymentBusy;
    return OperationsDashboard(
      sections: [
        if (owner)
          OperationSection(
            title: 'الإعدادات',
            actions: [
              OperationAction(
                label: 'التقارير',
                description: 'الحسابات الشهرية والاستحقاقات والديون',
                icon: Icons.calendar_month_outlined,
                onPressed: ready ? _openMonthlyReport : null,
              ),
              OperationAction(
                label: 'التسعيرات والكابينات',
                description: 'مراجعة الإعدادات المسجلة',
                icon: Icons.settings_outlined,
                onPressed: ready ? _openSettingsOverview : null,
              ),
            ],
          ),
        OperationSection(
          title: 'إدارة المشتركين',
          actions: [
            OperationAction(
              label: 'المشتركون',
              description: 'عرض وبحث وتفاصيل',
              icon: Icons.people_outline,
              onPressed: ready ? () => _returnHome(subscribers: true) : null,
            ),
            OperationAction(
              label: 'إضافة مشترك',
              description: StagingPaymentRpc.createEnabled && owner
                  ? 'تسجيل في الاختبار'
                  : 'معاينة الاحتساب',
              icon: Icons.person_add_outlined,
              onPressed: ready ? () => _returnHome(add: true) : null,
            ),
          ],
        ),
        _accountSettings(ready),
      ],
    );
  }

  OperationSection _accountSettings(bool ready) => OperationSection(
    title: 'الحساب',
    actions: [
      OperationAction(
        label: 'تسجيل الخروج',
        description: 'إنهاء الجلسة على هذا الجهاز',
        icon: Icons.logout,
        onPressed: ready ? _session.signOut : null,
      ),
      if (const String.fromEnvironment('MOLDATK_BUILD_LABEL') != '')
        const OperationAction(
          label: String.fromEnvironment('MOLDATK_BUILD_LABEL'),
          description: 'رقم نسخة مرام على هذا الجهاز',
          icon: Icons.info_outline,
          onPressed: null,
        ),
    ],
  );

  void _openLockedAccountSettings() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('الإعدادات'),
        content: ListTile(
          leading: const Icon(Icons.logout),
          title: const Text('تسجيل الخروج'),
          subtitle: const Text('إنهاء الجلسة على هذا الجهاز'),
          onTap: () {
            Navigator.of(dialogContext).pop();
            unawaited(_session.signOut());
          },
        ),
      ),
    );
  }

  Widget _operationsHome(OperatorAccount account) {
    final owner = account.role == OperatorRole.owner;
    final ready = !_session.busy && !_paymentBusy;
    return OperationsDashboard(
      sections: [
        if (!owner)
          OperationSection(
            title: 'عمل الجابي',
            actions: [
              OperationAction(
                label: 'عرض المشتركين',
                description: 'ابحث وافتح المشتركين المتاحين لحسابك',
                icon: Icons.people_outline,
                onPressed: ready ? () => _returnHome(subscribers: true) : null,
              ),
              OperationAction(
                label: 'إعدادات الحساب',
                description: 'إدارة جلسة هذا الجهاز',
                icon: Icons.settings_outlined,
                onPressed: ready ? () => _returnHome(settings: true) : null,
              ),
            ],
          ),
        if (owner)
          OperationSection(
            title: 'الإدارة المالية',
            actions: [
              OperationAction(
                label: 'الصندوق المالي',
                description: 'رصيد مؤكد من السيرفر',
                icon: Icons.account_balance_wallet_outlined,
                onPressed: ready ? _openCashbox : null,
              ),
              if (StagingPaymentRpc.enabled &&
                  StagingPaymentRpc.reversalEnabled)
                OperationAction(
                  label: 'إلغاء تسديد',
                  description: 'بإيصال مؤكد',
                  icon: Icons.undo,
                  onPressed: _canReverse
                      ? () => _runReversal(retry: false)
                      : null,
                ),
              if (StagingPaymentRpc.enabled &&
                  SunmiPrinterDiscovery.stagingReceiptEnabled)
                OperationAction(
                  label: 'طباعة إيصال اختبار',
                  description: 'SUNMI — بعد التحقق',
                  icon: Icons.print_outlined,
                  onPressed: _canPrint ? _printConfirmedReceipt : null,
                ),
            ],
          ),
        if (owner &&
            (StagingPaymentRpc.enabled ||
                StagingPaymentRpc.createEnabled ||
                StagingPaymentRpc.cashboxResetEnabled ||
                StagingPaymentRpc.serviceEnabled ||
                StagingPaymentRpc.monthActivationEnabled ||
                StagingPaymentRpc.initialTariffEnabled))
          OperationSection(
            title: 'العمليات المعلقة',
            actions: [
              if (StagingPaymentRpc.initialTariffEnabled)
                OperationAction(
                  label: 'استعادة التسعيرة الأولى',
                  description: 'إعادة الطلب الأصلي فقط',
                  icon: Icons.restore,
                  onPressed: _canInitialTariff
                      ? () => _runInitialTariff(retry: true)
                      : null,
                ),
              if (StagingPaymentRpc.monthActivationEnabled)
                OperationAction(
                  label: 'استعادة اعتماد الشهر',
                  description: 'إعادة الطلب الأصلي فقط',
                  icon: Icons.restore,
                  onPressed: _canActivateMonth
                      ? () => _runMonth(retry: true)
                      : null,
                ),
              if (StagingPaymentRpc.serviceEnabled)
                OperationAction(
                  label: 'استعادة تعديل الاشتراك',
                  description: 'إعادة الطلب الأصلي فقط',
                  icon: Icons.restore,
                  onPressed: _canSaveService ? _retryService : null,
                ),
              if (StagingPaymentRpc.cashboxResetEnabled)
                OperationAction(
                  label: 'استعادة تصفير الصندوق',
                  description: 'إعادة الطلب الأصلي فقط',
                  icon: Icons.restore,
                  onPressed: _canResetCashbox
                      ? () => _runCashboxReset(retry: true)
                      : null,
                ),
              if (StagingPaymentRpc.enabled) ...[
                OperationAction(
                  label: 'التحقق من تسديد معلق',
                  description: 'استعلام فقط',
                  icon: Icons.history,
                  onPressed: _canStartPayment ? _recoverPayment : null,
                ),
                OperationAction(
                  label: 'إعادة إرسال التسديد',
                  description: 'الطلب الأصلي فقط',
                  icon: Icons.sync,
                  onPressed: _canStartPayment ? _retryPendingPayment : null,
                ),
              ],
              if (StagingPaymentRpc.createEnabled)
                OperationAction(
                  label: 'استعادة إضافة معلق',
                  description: 'طلب المشترك الأصلي',
                  icon: Icons.restore,
                  onPressed: _canCreate ? _retryCreation : null,
                ),
              if (StagingPaymentRpc.enabled &&
                  StagingPaymentRpc.reversalEnabled)
                OperationAction(
                  label: 'استعادة إلغاء معلق',
                  description: 'الطلب الأصلي فقط',
                  icon: Icons.restore,
                  onPressed: _canReverse
                      ? () => _runReversal(retry: true)
                      : null,
                ),
            ],
          ),
        if (owner)
          OperationSection(
            title: 'إعدادات المولدة',
            actions: [
              if (StagingPaymentRpc.initialTariffEnabled)
                OperationAction(
                  label: 'إنشاء التسعيرة الأولى',
                  description: 'للحساب الجديد فقط',
                  icon: Icons.price_change_outlined,
                  onPressed: _canInitialTariff
                      ? () => _runInitialTariff(retry: false)
                      : null,
                ),
              if (StagingPaymentRpc.activeTariffPreviewEnabled)
                OperationAction(
                  label: 'معاينة تعديل التسعيرة النشطة',
                  description: 'مراجعة الأرصدة دون حفظ',
                  icon: Icons.price_change_outlined,
                  onPressed: _canPreviewActiveTariff
                      ? () => _runActiveTariffPreview()
                      : null,
                ),
              if (StagingPaymentRpc.activeTariffPreviewEnabled &&
                  (StagingPaymentRpc.emptyActiveTariffEditEnabled ||
                      StagingPaymentRpc.unpaidActiveTariffEditEnabled))
                OperationAction(
                  label: 'استعادة تعديل التسعيرة',
                  description: 'إعادة الطلب الأصلي فقط',
                  icon: Icons.restore,
                  onPressed: _canPreviewActiveTariff
                      ? () => _runActiveTariffPreview(retry: true)
                      : null,
                ),
              if (StagingPaymentRpc.monthPreviewEnabled)
                OperationAction(
                  label: 'تسعيرة الشهر الجديد',
                  description: 'معاينة الاستحقاق قبل الاعتماد',
                  icon: Icons.calendar_month_outlined,
                  onPressed: _canPreviewMonth
                      ? () => _runMonth(retry: false)
                      : null,
                ),
              OperationAction(
                label: 'التسعيرات والكابينات',
                description: 'مراجعة الإعدادات المسجلة',
                icon: Icons.settings_outlined,
                onPressed: ready ? _openSettingsOverview : null,
              ),
            ],
          ),
        if (owner && _cacheEnabled)
          OperationSection(
            title: 'المزامنة والتخزين',
            actions: [
              OperationAction(
                label: 'مزامنة المشتركين',
                description: 'نسخة محلية مشفرة',
                icon: Icons.sync,
                onPressed: _canCache ? () => _runCache(refresh: true) : null,
              ),
              OperationAction(
                label: 'النسخة المحلية',
                description: 'عرض تاريخي فقط',
                icon: Icons.storage,
                onPressed: _canCache ? () => _runCache(refresh: false) : null,
              ),
            ],
          ),
      ],
    );
  }

  Widget _status(String message, {bool loading = false, bool retry = false}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (loading) const LinearProgressIndicator(),
        const SizedBox(height: 16),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        if (retry)
          OutlinedButton(
            onPressed: _session.busy ? null : _session.revalidate,
            child: const Text('إعادة التحقق'),
          ),
      ],
    );
  }

  Widget _loginForm() {
    if (widget.config.requiresDeviceActivation) {
      return _deviceActivationForm();
    }
    return Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'تسجيل الدخول',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          const Text('بيئة الاختبار فقط — لا توجد بيانات تشغيلية.'),
          const SizedBox(height: 24),
          TextFormField(
            controller: _identifier,
            validator: _required,
            enabled: !_session.busy,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'البريد الإلكتروني أو رقم الهاتف',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _password,
            validator: _required,
            enabled: !_session.busy,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: 'كلمة المرور',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _session.busy ? null : _submit,
            child: const Text('دخول'),
          ),
          if (_failed)
            const Text('تعذر تسجيل الدخول. تحقق من البيانات والاتصال.'),
        ],
      ),
    );
  }

  Widget _deviceActivationForm() {
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('تفعيل الجهاز', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        if (_session.restoreDeferred) ...[
          const Text(
            'تعذر الاتصال بمرام. جلسة الجهاز محفوظة، أعد المحاولة بعد رجوع الإنترنت.',
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _session.busy ? null : _session.restore,
            child: const Text('إعادة المحاولة'),
          ),
          TextButton(
            onPressed: _session.busy ? null : _session.signOut,
            child: const Text('مسح الجلسة وتفعيل جديد'),
          ),
        ] else ...[
          const Text(
            'بيئة الاختبار. استخدم رمز التفعيل الصادر من السوبر أدمن.',
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: android && !_session.busy && !_openingActivation
                ? _scanDeviceActivation
                : null,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('مسح QR'),
          ),
          if (!android) const Text('تفعيل هذه النسخة متاح من تطبيق أندرويد.'),
          if (_failed)
            const Text('تعذّر التفعيل. تحقّق من الاتصال أو اطلب رمزاً جديداً.'),
        ],
      ],
    );
  }
}

class _ReversalInputDialog extends StatefulWidget {
  const _ReversalInputDialog();

  @override
  State<_ReversalInputDialog> createState() => _ReversalInputDialogState();
}

class _ReversalInputDialogState extends State<_ReversalInputDialog> {
  final _form = GlobalKey<FormState>();
  String _receipt = '';
  String _reason = '';

  String get _requestId =>
      _receipt.trim().toLowerCase().replaceFirst(RegExp(r'^rec-'), '');

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('البحث عن الإيصال الأصلي'),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('الإيصالات المؤكدة المحفوظة على هذا الجهاز فقط.'),
              TextFormField(
                decoration: const InputDecoration(labelText: 'رقم الإيصال'),
                autocorrect: false,
                onChanged: (value) => _receipt = value,
                validator: (_) =>
                    RegExp(
                      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
                    ).hasMatch(_requestId)
                    ? null
                    : 'رقم الإيصال غير صحيح',
              ),
              TextFormField(
                decoration: const InputDecoration(labelText: 'سبب الإلغاء'),
                maxLength: 500,
                onChanged: (value) => _reason = value,
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'السبب مطلوب'
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('رجوع'),
        ),
        FilledButton(
          onPressed: () {
            if (_form.currentState?.validate() ?? false) {
              Navigator.pop(context, (_requestId, _reason.trim()));
            }
          },
          child: const Text('التحقق من الإيصال'),
        ),
      ],
    );
  }
}

class _MonthlyReportCard extends StatelessWidget {
  const _MonthlyReportCard({required this.report});

  final MonthlyReport report;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      ('عدد المشتركين المسجلين', '${report.subscribers}'),
      ('مجموع الأمبيرات', '${report.amperes}'),
      ('استحقاق الشهر', '${report.charges} د.ع'),
      ('الدين المرحل', '${report.carriedDebt} د.ع'),
      ('المسدد من استحقاق الشهر', '${report.paid} د.ع'),
      ('إجمالي المتبقي شاملاً الدين المرحل', '${report.outstanding} د.ع'),
      ('مسدد', '${report.paidCount}'),
      ('جزئي', '${report.partialCount}'),
      ('غير مسدد', '${report.unpaidCount}'),
      ('إعفاء', '${report.freeCount}'),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              report.month,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const Text('حسابات الشهر المسجلة — ليست رصيد الصندوق'),
            const Divider(),
            for (final (label, value) in rows)
              ListTile(dense: true, title: Text(label), trailing: Text(value)),
            const Text(
              'عرض مراجعة للحسابات الشهرية الموجودة فقط؛ '
              'لا يشمل تصفير التقارير السنوية أو الفواتير غير المرحلة.',
            ),
          ],
        ),
      ),
    );
  }
}

class _PrintReceiptDialog extends StatefulWidget {
  const _PrintReceiptDialog();

  @override
  State<_PrintReceiptDialog> createState() => _PrintReceiptDialogState();
}

class _PrintReceiptDialogState extends State<_PrintReceiptDialog> {
  final _form = GlobalKey<FormState>();
  String _receipt = '';

  String get _id =>
      _receipt.trim().toLowerCase().replaceFirst(RegExp(r'^rec-'), '');

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('طباعة إيصال اختبار'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'سيُطبع إيصال موسوم بالاختبار فقط بعد التحقق من السيرفر.',
            ),
            TextFormField(
              decoration: const InputDecoration(labelText: 'رقم الإيصال'),
              autocorrect: false,
              onChanged: (value) => _receipt = value,
              validator: (_) =>
                  RegExp(
                    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
                  ).hasMatch(_id)
                  ? null
                  : 'رقم غير صحيح',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('رجوع'),
        ),
        FilledButton(
          onPressed: () {
            if (_form.currentState?.validate() ?? false) {
              Navigator.pop(context, _id);
            }
          },
          child: const Text('تحقق وأرسل للطابعة'),
        ),
      ],
    );
  }
}
