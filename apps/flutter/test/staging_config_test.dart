import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/core/config/app_config.dart';
import 'package:moldatk_flutter/features/auth/data/staging_config.dart';

void main() {
  const stagingRef = 'abcdefghijklmnopqrst';
  const productionRef = 'adluynhkikoodjljoxeu';

  StagingConfig config({
    AppEnvironment environment = AppEnvironment.staging,
    String ref = stagingRef,
    String? url,
    String key = 'sb_publishable_testfixture',
  }) => StagingConfig.validate(
    environment: environment,
    projectRef: ref,
    url: url ?? 'https://$ref.supabase.co',
    publishableKey: key,
  );

  test('live preview requires explicit flag and exact production project', () {
    StagingConfig live({bool enabled = true, String ref = productionRef}) =>
        StagingConfig.validateLiveReadOnly(
          environment: AppEnvironment.production,
          enabled: enabled,
          projectRef: ref,
          url: 'https://$ref.supabase.co',
          publishableKey: 'sb_publishable_fixture',
        );
    expect(live().liveReadOnly, isTrue);
    expect(() => live(enabled: false), throwsFormatException);
    expect(() => live(ref: stagingRef), throwsFormatException);
    expect(live().assertStagingRpcAllowed, throwsStateError);
    expect(config().liveReadOnly, isFalse);
    expect(config().assertStagingRpcAllowed, returnsNormally);
  });

  test('accepts a dedicated HTTPS staging project', () {
    expect(config().url, 'https://$stagingRef.supabase.co');
  });

  test('rejects production and privileged or malformed configurations', () {
    expect(() => config(ref: productionRef), throwsFormatException);
    expect(
      () => config(environment: AppEnvironment.production),
      throwsFormatException,
    );
    expect(() => config(key: 'sb_secret_testfixture'), throwsFormatException);
    expect(
      () => config(url: 'http://$stagingRef.supabase.co'),
      throwsFormatException,
    );
    expect(() => config(url: 'https://example.com'), throwsFormatException);
  });

  group('self-hosted Codunia staging', () {
    const host = 'moldatk-stage-api.codunia.com';

    String fixtureKey(String role) {
      final payload = base64Url
          .encode(utf8.encode(jsonEncode({'role': role})))
          .replaceAll('=', '');
      return 'e30.$payload.c2ln';
    }

    StagingConfig selfHosted({
      AppEnvironment environment = AppEnvironment.staging,
      bool enabled = true,
      String expectedHost = host,
      String url = 'https://$host',
      String key = 'sb_publishable_fixture',
    }) => StagingConfig.validateSelfHosted(
      environment: environment,
      enabled: enabled,
      expectedHost: expectedHost,
      url: url,
      publishableKey: key,
    );

    test('accepts explicit staging host and public client keys', () {
      expect(selfHosted().url, 'https://$host');
      expect(selfHosted(key: fixtureKey('anon')).url, 'https://$host');
    });

    test('rejects production, untrusted host and privileged keys', () {
      expect(() => selfHosted(enabled: false), throwsFormatException);
      expect(
        () => selfHosted(environment: AppEnvironment.production),
        throwsFormatException,
      );
      expect(
        () => selfHosted(expectedHost: 'cloud.codunia.com'),
        throwsFormatException,
      );
      expect(
        () => selfHosted(url: 'https://$host.evil.example'),
        throwsFormatException,
      );
      expect(() => selfHosted(url: 'http://$host'), throwsFormatException);
      expect(() => selfHosted(url: 'https://$host:443'), throwsFormatException);
      expect(
        () => selfHosted(url: 'https://$host/rest/v1'),
        throwsFormatException,
      );
      expect(
        () => selfHosted(key: fixtureKey('service_role')),
        throwsFormatException,
      );
      expect(() => selfHosted(key: 'sb_secret_fixture'), throwsFormatException);
    });
  });
}
