import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lado_b/app.dart';
import 'package:lado_b/features/readiness/health_repository.dart';
import 'package:material_ui/material_ui.dart';

class _Health implements HealthRepository {
  final first = Completer<bool>();
  int checks = 0;

  @override
  Future<bool> isReady() => switch (++checks) {
    1 => first.future,
    _ => Future.value(true),
  };
}

void main() {
  testWidgets('shows loading, failure and a successful retry', (tester) async {
    final health = _Health();
    await tester.pumpWidget(LadoBApp(healthRepository: health));
    expect(find.text('Checking connection'), findsOneWidget);

    health.first.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('Service unavailable'), findsOneWidget);

    await tester.ensureVisible(find.text('Try again'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Service connected'), findsOneWidget);
    expect(health.checks, 2);
  });

  testWidgets('a build without a secure API address says so, without retry', (
    tester,
  ) async {
    final health = _Health();
    await tester.pumpWidget(
      LadoBApp(healthRepository: health, apiConfigured: false),
    );
    await tester.pumpAndSettle();
    expect(find.text('Secure connection required'), findsOneWidget);
    expect(
      find.textContaining('needs a secure HTTPS API address'),
      findsOneWidget,
    );
    expect(find.text('Service unavailable'), findsNothing);
    expect(find.textContaining('Start the local API'), findsNothing);
    expect(find.text('Try again'), findsNothing);
    expect(health.checks, 0);
  });

  testWidgets('opens the shell without simulating movie results', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final health = _Health()..first.complete(true);
    await tester.pumpWidget(LadoBApp(healthRepository: health));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    await tester.tap(find.text('Movies'));
    await tester.pumpAndSettle();
    expect(
      find.text('The movie catalog is not available in this preview.'),
      findsOneWidget,
    );
  });

  testWidgets('supports narrow phones and large text without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final health = _Health()..first.complete(true);

    await tester.pumpWidget(LadoBApp(healthRepository: health));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('uses a navigation rail on a wide device', (tester) async {
    tester.view.physicalSize = const Size(900, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final health = _Health()..first.complete(true);

    await tester.pumpWidget(LadoBApp(healthRepository: health));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });
}
