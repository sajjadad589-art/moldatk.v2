import 'dart:convert';

import '../../../core/config/app_config.dart';

/// A separate staging project must be explicitly configured. Production is
/// deliberately blocked until release and tenant isolation tests are complete.
class StagingConfig {
  const StagingConfig._(
    this.url,
    this.publishableKey, {
    this.liveReadOnly = false,
  });

  final bool liveReadOnly;

  bool get requiresDeviceActivation =>
      !liveReadOnly && url == 'https://moldatk-stage-api.codunia.com';

  static const productionRef = 'adluynhkikoodjljoxeu';
  static const liveReadOnlyEnabled = bool.fromEnvironment(
    'ENABLE_LIVE_READONLY',
  );

  final String url;
  final String publishableKey;

  factory StagingConfig.validate({
    required AppEnvironment environment,
    required String projectRef,
    required String url,
    required String publishableKey,
  }) {
    final uri = Uri.tryParse(url);
    if (environment != AppEnvironment.staging ||
        !RegExp(r'^[a-z0-9]{20}$').hasMatch(projectRef) ||
        projectRef == productionRef ||
        uri == null ||
        uri.scheme != 'https' ||
        uri.host != '$projectRef.supabase.co' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.hasQuery ||
        uri.hasFragment ||
        !RegExp(r'^sb_publishable_[A-Za-z0-9_-]+$').hasMatch(publishableKey)) {
      throw const FormatException('Invalid staging configuration');
    }
    return StagingConfig._('https://$projectRef.supabase.co', publishableKey);
  }

  /// Self-hosted testing only. The exact staging host must be supplied
  /// at build time and use a dedicated Codunia staging DNS name.
  factory StagingConfig.validateSelfHosted({
    required AppEnvironment environment,
    required bool enabled,
    required String expectedHost,
    required String url,
    required String publishableKey,
  }) {
    final origin = 'https://$expectedHost';
    if (environment != AppEnvironment.staging ||
        !enabled ||
        !RegExp(
          r'^moldatk-(stage|staging)(-[a-z0-9]+)*\.codunia\.com$',
        ).hasMatch(expectedHost) ||
        (url != origin && url != '$origin/') ||
        !_isPublicClientKey(publishableKey)) {
      throw const FormatException('Invalid self-hosted staging configuration');
    }
    return StagingConfig._(origin, publishableKey);
  }

  // Key-shape checks prevent accidental use of a privileged client key.
  // The gateway still verifies signatures and authorization.
  static bool _isPublicClientKey(String key) {
    if (RegExp(r'^sb_publishable_[A-Za-z0-9_-]+$').hasMatch(key)) {
      return true;
    }
    if (key.length > 4096 ||
        !RegExp(
          r'^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$',
        ).hasMatch(key)) {
      return false;
    }
    try {
      final parts = key.split('.');
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return payload is Map && payload['role'] == 'anon';
    } on FormatException {
      return false;
    }
  }

  /// Explicit, separately packaged preview of the existing production project.
  /// The ordinary staging constructor and production default remain locked.
  factory StagingConfig.validateLiveReadOnly({
    required AppEnvironment environment,
    required bool enabled,
    required String projectRef,
    required String url,
    required String publishableKey,
  }) {
    if (environment != AppEnvironment.production ||
        !enabled ||
        projectRef != productionRef ||
        url != 'https://$productionRef.supabase.co' ||
        !RegExp(r'^sb_publishable_[A-Za-z0-9_-]+$').hasMatch(publishableKey)) {
      throw const FormatException('Invalid live read-only configuration');
    }
    return StagingConfig._(url, publishableKey, liveReadOnly: true);
  }

  factory StagingConfig.liveReadOnlyFromBuild() =>
      StagingConfig.validateLiveReadOnly(
        environment: AppConfig.fromBuild().environment,
        enabled: liveReadOnlyEnabled,
        projectRef: const String.fromEnvironment('LIVE_PROJECT_REF'),
        url: const String.fromEnvironment('SUPABASE_URL'),
        publishableKey: const String.fromEnvironment(
          'SUPABASE_PUBLISHABLE_KEY',
        ),
      );

  void assertStagingRpcAllowed() {
    if (liveReadOnly) throw StateError('Live read-only RPC prohibited');
  }

  factory StagingConfig.fromBuild() {
    if (const bool.fromEnvironment('ENABLE_SELF_HOSTED_STAGING')) {
      return StagingConfig.validateSelfHosted(
        environment: AppConfig.fromBuild().environment,
        enabled: true,
        expectedHost: const String.fromEnvironment('STAGING_API_HOST'),
        url: const String.fromEnvironment('SUPABASE_URL'),
        publishableKey: const String.fromEnvironment(
          'SUPABASE_PUBLISHABLE_KEY',
        ),
      );
    }
    return StagingConfig.validate(
      environment: AppConfig.fromBuild().environment,
      projectRef: const String.fromEnvironment('STAGING_PROJECT_REF'),
      url: const String.fromEnvironment('SUPABASE_URL'),
      publishableKey: const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
    );
  }
}
