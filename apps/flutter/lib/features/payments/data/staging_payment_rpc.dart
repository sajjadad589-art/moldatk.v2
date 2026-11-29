import 'dart:convert';
import 'dart:io';

import '../../auth/data/staging_config.dart';
import '../../auth/domain/operator_account.dart';
import '../domain/payment_command.dart';
import '../../cashbox/domain/cashbox_reset_command.dart';
import '../../settings/domain/line_settings_command.dart';
import '../domain/payment_reversal_command.dart';
import '../../subscribers/domain/subscriber_profile_command.dart';
import '../../subscribers/domain/subscriber_create_intent.dart';
import '../../subscribers/domain/subscriber_line_command.dart';
import '../../subscribers/domain/subscriber_service_command.dart';
import '../../settings/domain/month_activation_command.dart';
import '../../settings/domain/initial_tariff_command.dart';
import '../../settings/domain/active_tariff_preview_request.dart';
import '../../settings/domain/empty_active_tariff_command.dart';

enum PaymentRpcOperation { collect, status }

/// Explicitly gated HTTPS transport for future hosted staging only.
/// The fixture RPCs are not installed on a hosted project yet.
class StagingPaymentRpc {
  const StagingPaymentRpc(this._config);

  final StagingConfig _config;
  static const enabled = bool.fromEnvironment('ENABLE_STAGING_PAYMENT_RPC');
  static const _timeout = Duration(seconds: 20);

  static String functionName(PaymentRpcOperation operation) =>
      switch (operation) {
        PaymentRpcOperation.collect => 'flutter_stage_collect_payment_v1',
        PaymentRpcOperation.status => 'flutter_stage_payment_status_v1',
      };

  Future<Object?> call({
    required PaymentRpcOperation operation,
    required OperatorAccount account,
    required PaymentCommand command,
    required String accessToken,
  }) async {
    if (!enabled) throw StateError('Staging payment RPC disabled');
    command.assertAccount(account);
    return _request(
      functionName(operation),
      command.headers,
      command.arguments,
      accessToken,
    );
  }

  static const profileEnabled = bool.fromEnvironment(
    'ENABLE_STAGING_PROFILE_RPC',
  );

  Future<Object?> editProfile({
    required OperatorAccount account,
    required SubscriberProfileCommand command,
    required String accessToken,
  }) async {
    if (!profileEnabled) throw StateError('Staging profile RPC disabled');
    command.assertAccount(account);
    return _request(
      'flutter_stage_edit_subscriber_profile_v1',
      command.headers,
      command.arguments,
      accessToken,
    );
  }

  static const createEnabled = bool.fromEnvironment(
    'ENABLE_STAGING_CREATE_RPC',
  );

  Future<Object?> createSubscriber({
    required OperatorAccount account,
    required SubscriberCreateIntent intent,
    required String accessToken,
  }) async {
    if (!createEnabled) throw StateError('Staging creation RPC disabled');
    intent.assertAccount(account);
    return _request(
      'flutter_stage_create_subscriber_v1',
      intent.headers,
      intent.arguments,
      accessToken,
    );
  }

  static const lineEnabled = bool.fromEnvironment('ENABLE_STAGING_LINE_RPC');

  Future<Object?> moveSubscriber({
    required OperatorAccount account,
    required SubscriberLineCommand command,
    required String accessToken,
  }) async {
    if (!lineEnabled) throw StateError('Staging line RPC disabled');
    command.assertAccount(account);
    return _request(
      'flutter_stage_move_subscriber_line_v1',
      command.headers,
      command.arguments,
      accessToken,
    );
  }

  static const reversalEnabled = bool.fromEnvironment(
    'ENABLE_STAGING_REVERSAL_RPC',
  );

  Future<Object?> reversePayment({
    required OperatorAccount account,
    required PaymentReversalCommand command,
    required String accessToken,
  }) async {
    if (!reversalEnabled) throw StateError('Staging reversal RPC disabled');
    command.assertAccount(account);
    return _request(
      'flutter_stage_reverse_payment_v1',
      command.headers,
      command.arguments,
      accessToken,
    );
  }

  static const cashboxResetEnabled = bool.fromEnvironment(
    'ENABLE_STAGING_CASHBOX_RESET_RPC',
  );

  Future<Object?> observeCashbox({
    required OperatorAccount account,
    required int epoch,
    required String accessToken,
  }) async {
    if (!cashboxResetEnabled ||
        account.role != OperatorRole.owner ||
        epoch < 0) {
      throw StateError('Staging cashbox observation disabled');
    }
    return _request(
      'flutter_stage_cashbox_observation_v1',
      {'x-moldatk-sync-epoch': epoch.toString()},
      {'p_expected_epoch': epoch},
      accessToken,
    );
  }

  Future<Object?> resetCashbox({
    required OperatorAccount account,
    required CashboxResetCommand command,
    required String accessToken,
  }) async {
    if (!cashboxResetEnabled) {
      throw StateError('Staging cashbox reset disabled');
    }
    command.assertAccount(account);
    return _request(
      'flutter_stage_reset_cashbox_v1',
      command.headers,
      command.arguments,
      accessToken,
    );
  }

  static const lineSettingsEnabled = bool.fromEnvironment(
    'ENABLE_STAGING_LINE_SETTINGS_RPC',
  );

  Future<Object?> saveLineSettings({
    required OperatorAccount account,
    required LineSettingsCommand command,
    required String accessToken,
  }) async {
    if (!lineSettingsEnabled) {
      throw StateError('Staging line settings RPC disabled');
    }
    command.assertAccount(account);
    return _request(
      'flutter_stage_save_line_settings_v1',
      command.headers,
      command.arguments,
      accessToken,
    );
  }

  static const serviceEnabled = bool.fromEnvironment(
    'ENABLE_STAGING_SERVICE_RPC',
  );

  Future<Object?> editService({
    required OperatorAccount account,
    required SubscriberServiceCommand command,
    required String accessToken,
  }) async {
    if (!serviceEnabled) throw StateError('Staging service RPC disabled');
    command.assertAccount(account);
    return _request(
      'flutter_stage_edit_service_v1',
      command.headers,
      command.arguments,
      accessToken,
    );
  }

  static const monthPreviewEnabled = bool.fromEnvironment(
    'ENABLE_STAGING_MONTH_PREVIEW_RPC',
  );
  static const monthActivationEnabled = bool.fromEnvironment(
    'ENABLE_STAGING_MONTH_ACTIVATION_RPC',
  );

  Future<Object?> previewMonth({
    required OperatorAccount account,
    required MonthPreviewRequest command,
    required String accessToken,
  }) async {
    if (!monthPreviewEnabled) throw StateError('Month preview disabled');
    command.assertAccount(account);
    return _request(
      'flutter_stage_preview_month_v1',
      command.headers,
      command.arguments,
      accessToken,
    );
  }

  Future<Object?> activateMonth({
    required OperatorAccount account,
    required MonthActivationCommand command,
    required String accessToken,
  }) async {
    if (!monthPreviewEnabled || !monthActivationEnabled) {
      throw StateError('Month activation disabled');
    }
    command.assertAccount(account);
    return _request(
      'flutter_stage_activate_month_v1',
      command.headers,
      command.arguments,
      accessToken,
    );
  }

  static const initialTariffEnabled = bool.fromEnvironment(
    'ENABLE_STAGING_INITIAL_TARIFF_RPC',
  );

  Future<Object?> initialTariff({
    required OperatorAccount account,
    required InitialTariffCommand command,
    required String accessToken,
  }) async {
    if (!initialTariffEnabled) throw StateError('Initial tariff disabled');
    command.assertAccount(account);
    return _request(
      'flutter_stage_initial_tariff_v1',
      command.headers,
      command.arguments,
      accessToken,
    );
  }

  static const activeTariffPreviewEnabled = bool.fromEnvironment(
    'ENABLE_STAGING_ACTIVE_TARIFF_PREVIEW_RPC',
  );

  Future<Object?> previewActiveTariff({
    required OperatorAccount account,
    required ActiveTariffPreviewRequest command,
    required String accessToken,
  }) async {
    if (!activeTariffPreviewEnabled) {
      throw StateError('Active tariff preview disabled');
    }
    command.assertAccount(account);
    return _request(
      'flutter_stage_preview_active_tariff_v1',
      command.headers,
      command.arguments,
      accessToken,
    );
  }

  static const emptyActiveTariffEditEnabled = bool.fromEnvironment(
    'ENABLE_STAGING_EMPTY_ACTIVE_TARIFF_EDIT_RPC',
  );

  static const unpaidActiveTariffEditEnabled = bool.fromEnvironment(
    'ENABLE_STAGING_UNPAID_ACTIVE_TARIFF_EDIT_RPC',
  );

  Future<Object?> previewUnpaidActiveTariff({
    required OperatorAccount account,
    required ActiveTariffPreviewRequest command,
    required String accessToken,
  }) async {
    if (!activeTariffPreviewEnabled || !unpaidActiveTariffEditEnabled) {
      throw StateError('Unpaid tariff preview disabled');
    }
    command.assertAccount(account);
    return _request(
      'flutter_stage_preview_unpaid_active_tariff_v1',
      command.headers,
      command.arguments,
      accessToken,
    );
  }

  Future<Object?> editEmptyActiveTariff({
    required OperatorAccount account,
    required EmptyActiveTariffCommand command,
    required String accessToken,
  }) async {
    if (!activeTariffPreviewEnabled ||
        (command.isUnpaid
            ? !unpaidActiveTariffEditEnabled
            : !emptyActiveTariffEditEnabled)) {
      throw StateError('Active tariff edit disabled');
    }
    command.assertAccount(account);
    return _request(
      command.isUnpaid
          ? 'flutter_stage_edit_unpaid_active_tariff_v1'
          : 'flutter_stage_edit_empty_active_tariff_v1',
      command.headers,
      command.arguments,
      accessToken,
    );
  }

  Future<Object?> _request(
    String function,
    Map<String, String> headers,
    Map<String, Object?> arguments,
    String accessToken,
  ) async {
    _config.assertStagingRpcAllowed();
    if (accessToken.isEmpty) throw StateError('Missing access token');
    final uri = Uri.parse('${_config.url}/rest/v1/rpc/$function');
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final request = await client.postUrl(uri).timeout(_timeout);
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      request.headers.set('apikey', _config.publishableKey);
      request.headers.set('Authorization', 'Bearer $accessToken');
      for (final header in headers.entries) {
        request.headers.set(header.key, header.value);
      }
      request.write(jsonEncode(arguments));
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw StateError('Payment RPC rejected or unavailable');
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(_timeout)) {
        bytes.addAll(chunk);
        if (bytes.length > 512000) {
          throw const FormatException('Payment response too large');
        }
      }
      return jsonDecode(utf8.decode(bytes));
    } finally {
      client.close(force: true);
    }
  }
}
