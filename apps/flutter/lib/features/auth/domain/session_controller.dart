import 'dart:async';

import 'package:flutter/foundation.dart';

import 'operator_account.dart';
import 'subscription_access.dart';

abstract interface class SessionGateway {
  Future<OperatorAccount> signIn({
    required String identifier,
    required String secret,
  });

  Future<SubscriptionDecision> checkAccess(OperatorAccount account);

  Future<OperatorAccount?> restore();

  Future<void> close();

  Future<void> release();
}

abstract interface class DeviceActivationGateway {
  Future<OperatorAccount> activateDevice(String code);
}

/// Saved credentials remain intact when the staging service cannot be reached.
class SessionRestoreDeferred implements Exception {
  const SessionRestoreDeferred();
}

enum SessionPhase { signedOut, checking, active, denied, unavailable }

/// A dispatched request may have committed despite a missing or rejected
/// response. Reconcile the original request before creating another.
class WriteOutcomeUnknown implements Exception {
  const WriteOutcomeUnknown();
}

/// A single-account session. No offline authorization.
class SessionController extends ChangeNotifier {
  SessionController(this._gateway);

  final SessionGateway _gateway;
  OperatorAccount? _account;
  SessionPhase _phase = SessionPhase.signedOut;
  SubscriptionAccess? _denial;
  bool _busy = false;
  bool _quietCheck = false;
  bool _disposed = false;
  bool _explicitLogout = false;
  bool _restoreDeferred = false;
  int _generation = 0;
  Stopwatch? _freshness;
  Duration? _validFor;
  Timer? _expiry;

  SessionPhase get phase {
    if (_phase == SessionPhase.active &&
        (_freshness == null || _freshness!.elapsed >= _validFor!)) {
      return SessionPhase.unavailable;
    }
    return _phase;
  }

  OperatorAccount? get account =>
      phase == SessionPhase.active ? _account : null;

  SubscriptionAccess? get denial => _denial;

  bool get busy => _busy;
  bool get visiblyBusy => _busy && !_quietCheck;

  bool get hasSession => _account != null;
  bool get restoreDeferred => _restoreDeferred;

  Future<void> signIn({required String identifier, required String secret}) =>
      _open(() => _gateway.signIn(identifier: identifier, secret: secret));

  Future<void> activateDevice(String code) async {
    final Object gateway = _gateway;
    if (gateway is! DeviceActivationGateway) return;
    await _open(() => gateway.activateDevice(code));
  }

  Future<void> _open(Future<OperatorAccount> Function() load) async {
    if (_busy || _disposed || _phase != SessionPhase.signedOut) return;
    _explicitLogout = false;
    _busy = true;
    _restoreDeferred = false;
    final generation = ++_generation;
    _setPhase(SessionPhase.checking);
    try {
      final account = await load();
      if (!_current(generation)) return;
      _account = account;
      await _check(generation);
    } catch (_) {
      if (_current(generation)) {
        await _closeSafely();
      }
      if (_current(generation)) {
        _account = null;
        _setPhase(SessionPhase.signedOut);
      }
    } finally {
      if (!_current(generation)) await _finishInvalidatedOperation();
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> restore() async {
    if (_busy || _disposed || _phase != SessionPhase.signedOut) return;
    _explicitLogout = false;
    _busy = true;
    final generation = ++_generation;
    _restoreDeferred = false;
    _setPhase(SessionPhase.checking);
    try {
      final account = await _gateway.restore();
      if (!_current(generation)) return;
      if (account == null) {
        _setPhase(SessionPhase.signedOut);
        return;
      }
      _account = account;
      await _check(generation);
    } on SessionRestoreDeferred {
      if (_current(generation)) {
        _account = null;
        _restoreDeferred = true;
        _setPhase(SessionPhase.signedOut);
      }
    } catch (_) {
      if (_current(generation)) await _closeSafely();
      if (_current(generation)) {
        _account = null;
        _setPhase(SessionPhase.signedOut);
      }
    } finally {
      if (!_current(generation)) await _finishInvalidatedOperation();
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> revalidate({bool quiet = false}) async {
    if (_busy || _disposed || _account == null) return;
    final keepActivePage = quiet && phase == SessionPhase.active;
    _busy = true;
    _quietCheck = keepActivePage;
    final generation = _generation;
    // Preserve an already verified page while its existing lease is fresh.
    // _check and the expiry timer still close access on denial or stale data.
    if (!keepActivePage) _setPhase(SessionPhase.checking);
    try {
      await _check(generation, quiet: keepActivePage);
    } catch (_) {
      if (_current(generation)) _setPhase(SessionPhase.unavailable);
    } finally {
      final invalidated = !_current(generation);
      if (invalidated) await _finishInvalidatedOperation();
      _busy = false;
      _quietCheck = false;
      if (!_disposed &&
          (!keepActivePage || invalidated || phase != SessionPhase.active)) {
        notifyListeners();
      }
    }
  }

  /// Serialize read-only requests with authentication and subscription checks.
  /// A result is never returned after logout, disposal or denied access.
  Future<T> readAuthorized<T>(
    Future<T> Function(OperatorAccount account) read,
  ) async {
    final account = this.account;
    if (_busy || _disposed || account == null) {
      throw StateError('Session not available');
    }
    _busy = true;
    final generation = _generation;
    notifyListeners();
    try {
      await _check(generation);
      if (!_current(generation) || this.account == null) {
        throw StateError('Session not available');
      }
      final result = await read(account);
      if (!_current(generation)) {
        throw StateError('Session changed');
      }
      await _check(generation);
      if (!_current(generation) || this.account == null) {
        throw StateError('Session not available');
      }
      return result;
    } catch (_) {
      if (_current(generation) && _phase == SessionPhase.active) {
        _setPhase(SessionPhase.unavailable);
      }
      rethrow;
    } finally {
      if (!_current(generation)) await _finishInvalidatedOperation();
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Owner-only staging write boundary. No transport is enabled by this method.
  /// The caller must retain its immutable idempotent intent until reconciled.
  Future<T> writeAuthorized<T>(
    Future<T> Function(OperatorAccount account) dispatch,
  ) async {
    if (account?.role != OperatorRole.owner) {
      throw StateError('Owner authorization required');
    }
    var dispatched = false;
    try {
      return await readAuthorized((verified) {
        if (verified.role != OperatorRole.owner) {
          throw StateError('Owner authorization required');
        }
        dispatched = true;
        return dispatch(verified);
      });
    } catch (_) {
      if (dispatched) throw const WriteOutcomeUnknown();
      rethrow;
    }
  }

  Future<void> _check(int generation, {bool quiet = false}) async {
    final watch = Stopwatch()..start();
    final decision = await _gateway.checkAccess(_account!);
    if (!_current(generation)) return;
    _denial = decision.access;
    if (decision.access == SubscriptionAccess.active &&
        decision.remaining != null &&
        decision.remaining! > Duration.zero &&
        watch.elapsed < SubscriptionDecision.maxAge) {
      final freshnessBudget = SubscriptionDecision.maxAge - watch.elapsed;
      _validFor = decision.remaining! < freshnessBudget
          ? decision.remaining!
          : freshnessBudget;
      _freshness = Stopwatch()..start();
      _expiry?.cancel();
      _expiry = Timer(_validFor!, () {
        if (_current(generation)) _setPhase(SessionPhase.unavailable);
      });
      if (!quiet || _phase != SessionPhase.active) {
        _setPhase(SessionPhase.active);
      }
    } else {
      _setPhase(
        decision.access == SubscriptionAccess.expired ||
                decision.access == SubscriptionAccess.suspended
            ? SessionPhase.denied
            : SessionPhase.unavailable,
      );
    }
  }

  /// Lock immediately; a later in-flight result cannot unlock this account.
  Future<void> signOut() async {
    if (_disposed) return;
    _explicitLogout = true;
    ++_generation;
    _account = null;
    _restoreDeferred = false;
    _denial = null;
    _freshness = null;
    _validFor = null;
    _setPhase(SessionPhase.signedOut);
    if (!_busy) {
      _busy = true;
      try {
        await _closeSafely();
      } finally {
        _busy = false;
        if (!_disposed) notifyListeners();
      }
    }
  }

  bool _current(int generation) => !_disposed && generation == _generation;

  Future<void> _finishInvalidatedOperation() =>
      _disposed && !_explicitLogout ? _releaseSafely() : _closeSafely();

  Future<void> _closeSafely() async {
    try {
      await _gateway.close();
    } catch (_) {
      // Local access is already denied. Never reveal a server error or token.
    }
  }

  Future<void> _releaseSafely() async {
    try {
      await _gateway.release();
    } catch (_) {
      // No local access after disposal.
    }
  }

  void _setPhase(SessionPhase value) {
    if (value != SessionPhase.active) {
      _expiry?.cancel();
      _expiry = null;
    }
    _phase = value;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _expiry?.cancel();
    ++_generation;
    _account = null;
    if (!_busy) _releaseSafely();
    super.dispose();
  }
}
