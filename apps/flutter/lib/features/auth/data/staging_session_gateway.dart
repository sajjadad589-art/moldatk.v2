import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../payments/data/staging_payment_rpc.dart';
import '../../payments/domain/payment_command.dart';
import '../../cashbox/data/cashbox_reader.dart';
import '../../cashbox/domain/cashbox_snapshot.dart';
import '../../cashbox/domain/cashbox_reset_command.dart';
import '../../settings/domain/line_settings_command.dart';
import '../../reports/data/monthly_report_reader.dart';
import '../../reports/domain/monthly_report.dart';
import '../../payments/domain/payment_reversal_command.dart';
import '../../subscribers/data/subscriber_detail_reader.dart';
import '../../subscribers/data/subscriber_draft_reader.dart';
import '../../subscribers/data/subscriber_reader.dart';
import '../../subscribers/domain/subscriber.dart';
import '../../subscribers/domain/subscriber_detail.dart';
import '../../subscribers/domain/subscriber_profile_command.dart';
import '../../subscribers/domain/subscriber_create_intent.dart';
import '../../subscribers/domain/subscriber_line_command.dart';
import '../../subscribers/domain/subscriber_service_command.dart';
import '../../settings/domain/month_activation_command.dart';
import '../../settings/domain/initial_tariff_command.dart';
import '../../settings/domain/active_tariff_preview_request.dart';
import '../../settings/domain/empty_active_tariff_command.dart';
import '../../settings/domain/unpaid_active_tariff_preview.dart';
import '../../subscribers/domain/subscriber_draft.dart';
import '../domain/device_activation_code.dart';
import '../domain/operator_account.dart';
import '../domain/session_controller.dart';
import '../domain/subscription_access.dart';
import 'secure_session_store.dart';
import 'staging_config.dart';

/// Staging only. Only a refresh credential is persisted in secure storage.
class StagingSessionGateway implements SessionGateway, DeviceActivationGateway {
  StagingSessionGateway(this._config)
    : _store = SecureSessionStore(_config, const PlatformSecretStorage());

  final StagingConfig _config;
  final SecureSessionStore _store;
  SupabaseClient? _client;

  @override
  Future<OperatorAccount> signIn({
    required String identifier,
    required String secret,
  }) async {
    if (_config.requiresDeviceActivation) {
      throw const FormatException('Device activation required');
    }
    await close();
    if (identifier.trim().isEmpty || secret.isEmpty) {
      throw const FormatException('Missing credentials');
    }
    final client = SupabaseClient(
      _config.url,
      _config.publishableKey,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    _client = client;
    try {
      final reply = await client.functions.invoke(
        'moldatk-auth',
        body: {
          'action': 'password-login',
          'identifier': identifier.trim(),
          'secret': secret,
        },
      );
      final data = reply.data;
      if (data is! Map || data['ok'] != true) {
        throw const FormatException('Invalid sign-in response');
      }
      final account = OperatorAccount.fromJson(data['account']);
      final accessToken = _token(data['accessToken']);
      final refreshToken = _token(data['refreshToken']);
      final session = await client.auth.setSession(
        refreshToken,
        accessToken: accessToken,
      );
      if (!identical(_client, client) ||
          session.session?.user.id != account.userId) {
        throw const FormatException('Session identity mismatch');
      }
      await _persist(client, account.userId);
      return account;
    } catch (_) {
      await close();
      rethrow;
    }
  }

  @override
  Future<OperatorAccount> activateDevice(String code) async {
    final token = parseDeviceActivationCode(code);
    if (!_config.requiresDeviceActivation || token == null) {
      throw const FormatException('Invalid device activation code');
    }
    await close();
    final client = SupabaseClient(
      _config.url,
      _config.publishableKey,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    _client = client;
    try {
      final reply = await client.functions.invoke(
        'moldatk-device-activation',
        body: {'token': token},
      );
      final data = reply.data;
      if (data is! Map || data['ok'] != true) {
        throw const FormatException('Activation rejected');
      }
      final userId = _token(data['userId']);
      final session = await client.auth.setSession(
        _token(data['refreshToken']),
        accessToken: _token(data['accessToken']),
      );
      if (!identical(_client, client) || session.session?.user.id != userId) {
        throw const FormatException('Session identity mismatch');
      }
      final account = await _loadCurrentAccount(client, userId);
      await _persist(client, userId);
      return account;
    } catch (_) {
      await close();
      rethrow;
    }
  }

  @override
  Future<OperatorAccount?> restore() async {
    await release();
    if (_config.liveReadOnly) return null;
    SavedRefreshCredential? saved;
    try {
      saved = await _store.load();
    } catch (_) {
      if (_config.requiresDeviceActivation) {
        throw const SessionRestoreDeferred();
      }
      rethrow;
    }
    if (saved == null) return null;
    final client = SupabaseClient(
      _config.url,
      _config.publishableKey,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    _client = client;
    try {
      final restored = await client.auth.setSession(saved.refreshToken);
      if (restored.session?.user.id != saved.userId) {
        throw const FormatException('Stored identity mismatch');
      }
      // Preserve the rotated token if Auth succeeds but the profile request
      // temporarily fails. Never serve account records before revalidation.
      if (_config.requiresDeviceActivation) {
        await _persist(client, saved.userId);
      }
      final account = await _loadCurrentAccount(client, saved.userId);
      if (!_config.requiresDeviceActivation) {
        await _persist(client, account.userId);
      }
      return account;
    } catch (error) {
      if (_config.requiresDeviceActivation &&
          !_permanentRestoreFailure(error)) {
        await release();
        throw const SessionRestoreDeferred();
      }
      await close();
      rethrow;
    }
  }

  static bool _permanentRestoreFailure(Object error) =>
      error is FormatException ||
      (error is AuthException &&
          (error.statusCode == '400' ||
              error.statusCode == '401' ||
              error.statusCode == '403')) ||
      (error is PostgrestException && error.code == 'PGRST116');

  Future<OperatorAccount> _loadCurrentAccount(
    SupabaseClient client,
    String expectedUserId,
  ) async {
    final identity = await client.auth.getUser();
    if (identity.user?.id != expectedUserId) {
      throw const FormatException('Invalid authenticated identity');
    }
    final profile = await client
        .from('profiles')
        .select('id,role,generator_id,is_active')
        .eq('id', expectedUserId)
        .single();
    final role = profile['role'];
    final generatorId = profile['generator_id'];
    if (profile['is_active'] != true ||
        generatorId is! String ||
        generatorId.isEmpty ||
        (role != 'generator_admin' && role != 'employee')) {
      throw const FormatException('Account unavailable');
    }
    if (role == 'employee') {
      final collector = await client
          .from('generator_collectors')
          .select('id,generator_id,is_active')
          .eq('id', expectedUserId)
          .eq('generator_id', generatorId)
          .single();
      if (collector['is_active'] != true) {
        throw const FormatException('Collector unavailable');
      }
    }
    final generator = await client
        .from('generators')
        .select('id,name,status')
        .eq('id', generatorId)
        .single();
    if (generator['id'] != generatorId) {
      throw const FormatException('Generator mismatch');
    }
    return OperatorAccount.fromJson({
      'userId': expectedUserId,
      'generatorId': generatorId,
      'generatorName': generator['name'] ?? 'مولدتك',
      'role': role == 'employee' ? 'collector' : 'generator_admin',
    });
  }

  Future<void> _persist(SupabaseClient client, String userId) async {
    final session = client.auth.currentSession;
    if (!identical(client, _client) || session?.user.id != userId) {
      throw const FormatException('Invalid session');
    }
    if (_config.liveReadOnly) return;
    await _store.save(
      SavedRefreshCredential(
        userId: userId,
        refreshToken: _token(session?.refreshToken),
      ),
    );
  }

  @override
  Future<SubscriptionDecision> checkAccess(OperatorAccount account) async {
    final client = _client;
    if (client == null || client.auth.currentUser?.id != account.userId) {
      return SubscriptionDecision.unavailable;
    }
    if (client.auth.currentSession?.isExpired == true) {
      final refreshed = await client.auth.refreshSession();
      if (refreshed.session?.user.id != account.userId) {
        return SubscriptionDecision.unavailable;
      }
      if (_config.requiresDeviceActivation) {
        await _persist(client, account.userId);
      }
    }
    final timer = Stopwatch()..start();
    final current = await _loadCurrentAccount(client, account.userId);
    if (current.generatorId != account.generatorId ||
        current.role != account.role) {
      return SubscriptionDecision.unavailable;
    }
    await _persist(client, account.userId);
    final result = await client.rpc('get_my_subscription_access_state');
    if (!identical(client, _client)) return SubscriptionDecision.unavailable;
    return SubscriptionDecision.evaluate(
      response: result,
      expectedGeneratorId: account.generatorId,
      elapsed: timer.elapsed,
    );
  }

  /// Call only through SessionController.readAuthorized.
  Future<SubscriberPage> readSubscribers(
    OperatorAccount account,
    String? afterId, {
    int pageSize = 50,
  }) async {
    final client = _client;
    if (client == null || client.auth.currentUser?.id != account.userId) {
      throw StateError('Session unavailable');
    }
    final page = await SubscriberReader.authenticated(
      client,
    ).readPage(account: account, afterId: afterId, pageSize: pageSize);
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Session changed');
    }
    return page;
  }

  /// Call only through SessionController.readAuthorized.
  Future<SubscriberDraftContext> readDraftOptions(
    OperatorAccount account,
  ) async {
    final client = _client;
    if (client == null || client.auth.currentUser?.id != account.userId) {
      throw StateError('Session unavailable');
    }
    final options = await SubscriberDraftReader(client).read(account);
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Session changed');
    }
    return options;
  }

  /// Owner-only; always call through SessionController.readAuthorized.
  Future<SubscriberDetail> readSubscriberDetail(
    OperatorAccount account,
    String subscriberId,
  ) async {
    final client = _client;
    if (client == null || client.auth.currentUser?.id != account.userId) {
      throw StateError('Session unavailable');
    }
    final detail = await SubscriberDetailReader(
      client,
    ).read(account, subscriberId);
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Session changed');
    }
    return detail;
  }

  /// Called only from the serialized, owner-authorized coordinator.
  Future<Object?> collectPayment(
    OperatorAccount account,
    PaymentCommand command,
  ) => _paymentRpc(account, command, PaymentRpcOperation.collect);

  Future<Object?> lookupPayment(
    OperatorAccount account,
    PaymentCommand command,
  ) => _paymentRpc(account, command, PaymentRpcOperation.status);

  Future<Object?> _paymentRpc(
    OperatorAccount account,
    PaymentCommand command,
    PaymentRpcOperation operation,
  ) async {
    command.assertAccount(account);
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Payment session unavailable');
    }
    final value = await StagingPaymentRpc(_config).call(
      operation: operation,
      account: account,
      command: command,
      accessToken: session.accessToken,
    );
    if (!identical(_client, client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Payment session changed');
    }
    return value;
  }

  Future<Object?> editSubscriberProfile(
    OperatorAccount account,
    SubscriberProfileCommand command,
  ) async {
    command.assertAccount(account);
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Profile session unavailable');
    }
    final result = await StagingPaymentRpc(_config).editProfile(
      account: account,
      command: command,
      accessToken: session.accessToken,
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Profile session changed');
    }
    return result;
  }

  Future<Object?> readCreationEpoch(OperatorAccount account) async {
    final client = _client;
    if (client == null || client.auth.currentUser?.id != account.userId) {
      throw StateError('Creation session unavailable');
    }
    final value = await client.rpc(
      'get_generator_sync_state',
      params: {'p_generator_id': account.generatorId},
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Creation session changed');
    }
    return value;
  }

  Future<Object?> createSubscriber(
    OperatorAccount account,
    SubscriberCreateIntent intent,
  ) async {
    intent.assertAccount(account);
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Creation session unavailable');
    }
    final value = await StagingPaymentRpc(_config).createSubscriber(
      account: account,
      intent: intent,
      accessToken: session.accessToken,
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Creation session changed');
    }
    return value;
  }

  Future<Object?> moveSubscriber(
    OperatorAccount account,
    SubscriberLineCommand command,
  ) async {
    command.assertAccount(account);
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Line session unavailable');
    }
    final value = await StagingPaymentRpc(_config).moveSubscriber(
      account: account,
      command: command,
      accessToken: session.accessToken,
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Line session changed');
    }
    return value;
  }

  Future<Object?> reversePayment(
    OperatorAccount account,
    PaymentReversalCommand command,
  ) async {
    command.assertAccount(account);
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Reversal session unavailable');
    }
    final value = await StagingPaymentRpc(_config).reversePayment(
      account: account,
      command: command,
      accessToken: session.accessToken,
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Reversal session changed');
    }
    return value;
  }

  Future<CashboxResetCommand> prepareCashboxReset(
    OperatorAccount account,
  ) async {
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Cashbox reset session unavailable');
    }
    final epoch = SubscriberDraftReader.decodeEpoch(
      await readCreationEpoch(account),
    );
    final value = await StagingPaymentRpc(_config).observeCashbox(
      account: account,
      epoch: epoch,
      accessToken: session.accessToken,
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Cashbox reset session changed');
    }
    return CashboxResetCommand.prepare(
      account: account,
      epoch: epoch,
      observation: value,
    );
  }

  Future<Object?> resetCashbox(
    OperatorAccount account,
    CashboxResetCommand command,
  ) async {
    command.assertAccount(account);
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Cashbox reset session unavailable');
    }
    final value = await StagingPaymentRpc(_config).resetCashbox(
      account: account,
      command: command,
      accessToken: session.accessToken,
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Cashbox reset session changed');
    }
    return value;
  }

  Future<CashboxSnapshot> readCashbox(OperatorAccount account) async {
    final client = _client;
    if (client == null || client.auth.currentUser?.id != account.userId) {
      throw StateError('Cashbox session unavailable');
    }
    final result = await CashboxReader(
      readCreationEpoch,
      (verified) async => client.rpc(
        'get_generator_cashbox',
        params: {'p_generator_id': verified.generatorId},
      ),
    ).read(account);
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Cashbox session changed');
    }
    return result;
  }

  Future<MonthlyReport?> readActiveMonthlyReport(
    OperatorAccount account,
  ) async {
    final client = _client;
    if (client == null ||
        account.role != OperatorRole.owner ||
        client.auth.currentUser?.id != account.userId ||
        _config.liveReadOnly) {
      throw StateError('Active report unavailable');
    }
    Future<String?> tariff() async {
      final rows = await client
          .from('generator_monthly_tariffs')
          .select('id,generator_id,tiers')
          .eq('generator_id', account.generatorId)
          .eq('is_current_active', true)
          .limit(2);
      return SubscriberDetailReader.decodeTariff(rows, account.generatorId);
    }

    final before = await tariff();
    if (before == null) return null;
    final month = (jsonDecode(before) as Map)['id'] as String;
    final report = await readMonthlyReport(account, month);
    if (await tariff() != before ||
        !identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Active report changed');
    }
    return report;
  }

  Future<MonthlyReport?> readMonthlyReport(
    OperatorAccount account,
    String month,
  ) async {
    final client = _client;
    if (client == null || client.auth.currentUser?.id != account.userId) {
      throw StateError('Report session unavailable');
    }
    final result = await MonthlyReportReader(readCreationEpoch, (
      verified,
      month,
      cursor,
      limit,
    ) async {
      var query = client
          .from('generator_monthly_accounts')
          .select(
            'id,generator_id,subscriber_id,month_id,amperes,month_charge,'
            'carried_debt,paid_amount,remaining_amount,status,is_exempted',
          )
          .eq('generator_id', verified.generatorId)
          .eq('month_id', month);
      if (cursor != null) query = query.gt('id', cursor);
      return await query.order('id').limit(limit);
    }).read(account, month);
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Report session changed');
    }
    return result;
  }

  Future<Object?> saveLineSettings(
    OperatorAccount account,
    LineSettingsCommand command,
  ) async {
    command.assertAccount(account);
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Line settings session unavailable');
    }
    final value = await StagingPaymentRpc(_config).saveLineSettings(
      account: account,
      command: command,
      accessToken: session.accessToken,
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Line settings session changed');
    }
    return value;
  }

  Future<Object?> editService(
    OperatorAccount account,
    SubscriberServiceCommand command,
  ) async {
    command.assertAccount(account);
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Service edit session unavailable');
    }
    final value = await StagingPaymentRpc(_config).editService(
      account: account,
      command: command,
      accessToken: session.accessToken,
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Service edit session changed');
    }
    return value;
  }

  Future<MonthBillingPreview> previewMonth(
    OperatorAccount account,
    MonthPreviewRequest command,
  ) async {
    command.assertAccount(account);
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Month session unavailable');
    }
    final response = await StagingPaymentRpc(_config).previewMonth(
      account: account,
      command: command,
      accessToken: session.accessToken,
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Month session changed');
    }
    return MonthBillingPreview.decode(command, response);
  }

  Future<Object?> activateMonth(
    OperatorAccount account,
    MonthActivationCommand command,
  ) async {
    command.assertAccount(account);
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Month session unavailable');
    }
    final response = await StagingPaymentRpc(_config).activateMonth(
      account: account,
      command: command,
      accessToken: session.accessToken,
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Month session changed');
    }
    return response;
  }

  Future<ActiveTariffPreview> previewActiveTariff(
    OperatorAccount account,
    ActiveTariffPreviewRequest command,
  ) async {
    command.assertAccount(account);
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Active tariff session unavailable');
    }
    final response = await StagingPaymentRpc(_config).previewActiveTariff(
      account: account,
      command: command,
      accessToken: session.accessToken,
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Active tariff session changed');
    }
    return ActiveTariffPreview.decode(command, response);
  }

  Future<UnpaidActiveTariffPreview> previewUnpaidActiveTariff(
    OperatorAccount account,
    ActiveTariffPreviewRequest command,
  ) async {
    command.assertAccount(account);
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Active tariff session unavailable');
    }
    final response = await StagingPaymentRpc(_config).previewUnpaidActiveTariff(
      account: account,
      command: command,
      accessToken: session.accessToken,
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Active tariff session changed');
    }
    return UnpaidActiveTariffPreview.decode(command, response);
  }

  Future<Object?> editEmptyActiveTariff(
    OperatorAccount account,
    EmptyActiveTariffCommand command,
  ) async {
    command.assertAccount(account);
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Active tariff edit session unavailable');
    }
    final response = await StagingPaymentRpc(_config).editEmptyActiveTariff(
      account: account,
      command: command,
      accessToken: session.accessToken,
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Active tariff edit session changed');
    }
    return response;
  }

  Future<Object?> initialTariff(
    OperatorAccount account,
    InitialTariffCommand command,
  ) async {
    command.assertAccount(account);
    final client = _client;
    final session = client?.auth.currentSession;
    if (client == null ||
        session == null ||
        session.isExpired ||
        session.user.id != account.userId) {
      throw StateError('Initial tariff session unavailable');
    }
    final response = await StagingPaymentRpc(_config).initialTariff(
      account: account,
      command: command,
      accessToken: session.accessToken,
    );
    if (!identical(client, _client) ||
        client.auth.currentUser?.id != account.userId) {
      throw StateError('Initial tariff session changed');
    }
    return response;
  }

  @override
  Future<void> close() async {
    final client = _client;
    _client = null;
    try {
      await _store.clear();
    } finally {
      if (client != null) {
        try {
          if (client.auth.currentSession != null) {
            await client.auth.signOut(scope: SignOutScope.local);
          }
        } finally {
          await client.dispose();
        }
      }
    }
  }

  @override
  Future<void> release() async {
    final client = _client;
    _client = null;
    if (client != null) await client.dispose();
  }

  static String _token(Object? value) {
    if (value is! String || value.isEmpty) {
      throw const FormatException('Missing session token');
    }
    return value;
  }
}
