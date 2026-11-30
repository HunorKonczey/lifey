import 'dart:async';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:lifey/core/health/health_service.dart';

/// LIF-227: on Health Connect, a read that fails for a missing permission
/// re-requests authorization, which opens the permission screen. That may
/// happen at most once per app run; otherwise a user who denied everything
/// gets the screen back on every resume.
void main() {
  test('a denied read re-requests authorization once, and later denied reads do not ask again', () async {
    final health = _DeniedHealth();
    final service = _HealthConnectService(health);

    expect(await service.todaySteps(), isNull);
    expect(await service.todaySteps(), isNull);
    expect(await service.recentDailyVitals(since: DateTime(2026, 11, 1)), isEmpty);

    expect(health.authorizationRequests, 1);
  });

  test('reads failing while the one request is open wait for it, then retry instead of asking again', () async {
    final health = _DeniedHealth()..authorizationGate = Completer<void>();
    final service = _HealthConnectService(health);

    final first = service.todaySteps();
    final second = service.todaySteps();
    await pumpEventQueue();
    // The user grants steps on the permission screen.
    health.denied = false;
    health.authorizationGate!.complete();

    expect(await Future.wait([first, second]), [1200, 1200]);
    expect(health.authorizationRequests, 1);
  });

  test('a read that works after the re-request returns its value', () async {
    final health = _DeniedHealth()..grantOnRequest = true;
    final service = _HealthConnectService(health);

    expect(await service.todaySteps(), 1200);
    expect(health.authorizationRequests, 1);
  });

  test('the user asking from the settings still opens the request after the automatic one', () async {
    final health = _DeniedHealth();
    final service = _HealthConnectService(health);

    await service.todaySteps();
    await service.requestVitalsImportPermissions();

    expect(health.authorizationRequests, 2);
  });

  test('an error that is not about permissions never asks', () async {
    final health = _DeniedHealth()..errorCode = 'UNAVAILABLE';
    final service = _HealthConnectService(health);

    expect(await service.todaySteps(), isNull);
    expect(health.authorizationRequests, 0);
  });

  test('outside Health Connect a denied read never asks', () async {
    final health = _DeniedHealth();
    final service = _HealthConnectService(health, healthConnect: false);

    expect(await service.todaySteps(), isNull);
    expect(health.authorizationRequests, 0);
  });
}

/// Fails every read with [errorCode] while [denied], and counts the
/// authorization requests.
class _DeniedHealth extends Health {
  bool denied = true;
  bool grantOnRequest = false;
  String errorCode = 'PERMISSION_DENIED';
  int authorizationRequests = 0;
  Completer<void>? authorizationGate;

  @override
  Future<void> configure() async {}

  @override
  Future<bool> requestAuthorization(List<HealthDataType> types, {List<HealthDataAccess>? permissions}) async {
    authorizationRequests++;
    await authorizationGate?.future;
    if (grantOnRequest) denied = false;
    return true;
  }

  Never _deny(HealthDataType type) =>
      throw HealthPlatformException(type, PlatformException(code: errorCode, message: 'denied'));

  @override
  Future<int> getTotalStepsInInterval(DateTime startTime, DateTime endTime, {bool includeManualEntry = true}) async {
    if (denied) _deny(HealthDataType.STEPS);
    return 1200;
  }

  @override
  Future<List<HealthDataPoint>> getHealthDataFromTypes({
    required List<HealthDataType> types,
    Map<HealthDataType, HealthDataUnit>? preferredUnits,
    required DateTime startTime,
    required DateTime endTime,
    List<RecordingMethod> recordingMethodsToFilter = const [],
    int? limit,
  }) async {
    if (denied) _deny(types.first);
    return const [];
  }
}

/// The test host has no health store; this one behaves like Android with
/// Health Connect installed.
class _HealthConnectService extends HealthService {
  _HealthConnectService(super.health, {this.healthConnect = true});

  final bool healthConnect;

  @override
  bool get isAvailable => true;

  @override
  bool get usesHealthConnect => healthConnect;
}
