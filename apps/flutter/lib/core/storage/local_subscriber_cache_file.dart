import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../features/auth/data/secure_session_store.dart';
import '../../features/auth/data/staging_config.dart';
import 'encrypted_subscriber_cache.dart';

/// Opens the private, persistent encrypted cache for a single operation.
/// A missing key must never silently replace an existing database.
class LocalSubscriberCacheFile {
  LocalSubscriberCacheFile(
    this._config,
    this._storage, {
    Future<Directory> Function()? directory,
  }) : _directory = directory ?? getApplicationSupportDirectory;

  final StagingConfig _config;
  final SecretStorage _storage;
  final Future<Directory> Function() _directory;
  bool _busy = false;

  Future<T> use<T>(
    Future<T> Function(EncryptedSubscriberCache cache) operation,
  ) async {
    if (_busy) throw StateError('Local database busy');
    _busy = true;
    Database? db;
    try {
      final project = Uri.parse(_config.url).host;
      final dir = await _directory();
      await dir.create(recursive: true);
      final path =
          '${dir.path}${Platform.pathSeparator}moldatk-cache-$project.sqlite';
      final keyName = 'moldatk.cache-key.v1.$project';
      var raw = await _storage.read(keyName);
      if (raw == null) {
        if (await File(path).exists()) {
          throw StateError('Existing cache key unavailable');
        }
        final key = await AesGcm.with256bits().newSecretKey();
        raw = base64Encode(await key.extractBytes());
        await _storage.write(keyName, raw);
        if (await _storage.read(keyName) != raw) {
          throw StateError('Cache key not persisted');
        }
      }
      final bytes = base64Decode(raw);
      if (bytes.length != 32) {
        throw const FormatException('Invalid cache key');
      }
      db = sqlite3.open(path);
      return await operation(
        EncryptedSubscriberCache(db, _config, SecretKey(bytes)),
      );
    } finally {
      try {
        db?.close();
      } finally {
        _busy = false;
      }
    }
  }
}
