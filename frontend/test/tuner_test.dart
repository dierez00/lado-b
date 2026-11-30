import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lado_b/app.dart';
import 'package:lado_b/features/catalog/catalog_repository.dart';
import 'package:lado_b/features/discovery/discovery_repository.dart';
import 'package:lado_b/features/discovery/fm_tuner.dart';
import 'package:lado_b/features/discovery/live_radio.dart';
import 'package:lado_b/features/discovery/on_air_view.dart';
import 'package:lado_b/features/discovery/radio_playback.dart';
import 'package:lado_b/features/readiness/health_repository.dart';
import 'package:material_ui/material_ui.dart';

RadioStation _station(int id, String name, String frequency, String stream) =>
    RadioStation(
      id,
      name,
      frequency,
      'Fictional station',
      const Genre(5, 'Science fiction'),
      streams: [
        RadioStream(
          provider: 'Provider $stream',
          streamUrl: 'https://$stream.example.invalid/live',
          homepageUrl: 'https://$stream.example.invalid/',
        ),
      ],
    );

final _lineup = [
  _station(1, 'Orbital Signal', '88.7', 'a'),
  _station(2, 'After Dark', '97.3', 'b'),
  _station(3, 'House Lights', '105.1', 'c'),
];

class _Live implements LiveAudio {
  final started = <String>[];
  final neighbours = <String>[];
  final skipController = StreamController<int>.broadcast();
  @override
  Stream<LiveSignal> get signals => const Stream.empty();
  @override
  Stream<String?> get icyTitles => const Stream.empty();
  @override
  Stream<int> get skips => skipController.stream;
  @override
  Future<void> start(
    Uri url, {
    required String title,
    required String provider,
    LiveTrack? previous,
    LiveTrack? next,
  }) async {
    started.add(url.host.split('.').first);
    neighbours.add('${previous?.title}|${next?.title}');
  }

  @override
  Future<void> stop() async {}
}

class _Clips implements RadioAudio {
  @override
  Future<void> load(String asset) async {}
  @override
  Future<void> play() => Completer<void>().future;
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

class _Repo implements DiscoveryRepository {
  @override
  Future<List<RadioStation>> stations() async => _lineup;
  @override
  Future<List<RadioSegment>> program(int stationId) async => const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Health implements HealthRepository {
  @override
  Future<bool> isReady() async => true;
}

void _viewport(WidgetTester tester, {double width = 390, double scale = 1}) {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

LiveRadio _radio(_Live audio) =>
    LiveRadio(audio: audio, clips: _Clips(), timeout: Duration.zero);

Future<void> _pumpOnAir(WidgetTester tester, LiveRadio radio) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListView(
          children: [
            OnAirView(
              repository: _Repo(),
              live: radio,
              onMovie: (_) {},
              onFrequency: (_) {},
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

SemanticsNode _tunerNode() =>
    find.semantics.byLabel('FM tuner').evaluate().single;

/// The name of the station chip that is selected.
String _chosen(WidgetTester tester) =>
    (tester
                .widgetList<ChoiceChip>(find.byType(ChoiceChip))
                .singleWhere((chip) => chip.selected)
                .label
            as Text)
        .data!;

/// The x position of a frequency on the tuner scale.
double _x(WidgetTester tester, double frequency) {
  final box = tester.getRect(find.byType(FmTuner));
  return box.left + (frequency - fmLow) / (fmHigh - fmLow) * box.width;
}

void main() {
  testWidgets('dragging the needle shows the frequency and snaps on release', (
    tester,
  ) async {
    _viewport(tester);
    final audio = _Live();
    final radio = _radio(audio);
    addTearDown(radio.dispose);
    await _pumpOnAir(tester, radio);
    expect(_chosen(tester), 'Orbital Signal');

    final y = tester.getRect(find.byType(FmTuner)).center.dy;
    final gesture = await tester.startGesture(Offset(_x(tester, 88.7), y));
    await gesture.moveTo(Offset(_x(tester, 98.1), y));
    await tester.pump();
    expect(find.text('98.1 FM'), findsOneWidget, reason: 'live readout');
    expect(audio.started, isEmpty, reason: 'not live, never autoplays');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(_chosen(tester), 'After Dark');
    expect(find.text('98.1 FM'), findsNothing);
    expect(find.text('97.3'), findsWidgets);
  });

  testWidgets('tapping a marker selects that station', (tester) async {
    _viewport(tester);
    final radio = _radio(_Live());
    addTearDown(radio.dispose);
    await _pumpOnAir(tester, radio);
    final y = tester.getRect(find.byType(FmTuner)).center.dy;
    await tester.tapAt(Offset(_x(tester, 105.1) + 6, y));
    await tester.pumpAndSettle();
    expect(_chosen(tester), 'House Lights');
    // Far from every marker: nothing changes.
    await tester.tapAt(Offset(_x(tester, 93.0), y));
    await tester.pumpAndSettle();
    expect(_chosen(tester), 'House Lights');
  });

  testWidgets('while live, dragging, next and previous retune and wrap', (
    tester,
  ) async {
    _viewport(tester);
    final audio = _Live();
    final radio = _radio(audio);
    addTearDown(radio.dispose);
    await _pumpOnAir(tester, radio);
    await tester.tap(find.text('Listen live'));
    await tester.pumpAndSettle();
    expect(audio.started, ['a']);
    expect(audio.neighbours.last, 'House Lights|After Dark');

    await tester.tap(find.byTooltip('Next station'));
    await tester.pumpAndSettle();
    expect(audio.started, ['a', 'b']);
    expect(radio.station?.id, 2);

    final y = tester.getRect(find.byType(FmTuner)).center.dy;
    final gesture = await tester.startGesture(Offset(_x(tester, 97.3), y));
    await gesture.moveTo(Offset(_x(tester, 104), y));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(audio.started, ['a', 'b', 'c']);

    await tester.tap(find.byTooltip('Next station'));
    await tester.pumpAndSettle();
    expect(radio.station?.id, 1, reason: 'the dial wraps after the last');
    await tester.tap(find.byTooltip('Previous station'));
    await tester.pumpAndSettle();
    expect(radio.station?.id, 3, reason: 'and before the first');
    expect(audio.started, ['a', 'b', 'c', 'a', 'c']);
  });

  testWidgets('swiping the station panel changes station', (tester) async {
    _viewport(tester);
    final audio = _Live();
    final radio = _radio(audio);
    addTearDown(radio.dispose);
    await _pumpOnAir(tester, radio);
    await tester.tap(find.text('Listen live'));
    await tester.pumpAndSettle();
    await tester.fling(
      find.text('Fictional station'),
      const Offset(-300, 0),
      900,
    );
    await tester.pumpAndSettle();
    expect(radio.station?.id, 2);
    await tester.fling(
      find.text('Fictional station'),
      const Offset(300, 0),
      900,
    );
    await tester.pumpAndSettle();
    expect(radio.station?.id, 1);
  });

  testWidgets('the tuner is an adjustable control with a spoken value', (
    tester,
  ) async {
    _viewport(tester);
    final handle = tester.ensureSemantics();
    final audio = _Live();
    final radio = _radio(audio);
    addTearDown(radio.dispose);
    await _pumpOnAir(tester, radio);
    final node = _tunerNode();
    expect(node.label, 'FM tuner');
    expect(node.value, 'Orbital Signal, 88.7 FM');
    expect(node.increasedValue, 'After Dark, 97.3 FM');
    expect(node.decreasedValue, 'House Lights, 105.1 FM');
    expect(node.flagsCollection.isSlider, isTrue);

    tester.semantics.increase(find.semantics.byLabel('FM tuner'));
    await tester.pumpAndSettle();
    expect(_tunerNode().value, 'After Dark, 97.3 FM');
    tester.semantics.decrease(find.semantics.byLabel('FM tuner'));
    tester.semantics.decrease(find.semantics.byLabel('FM tuner'));
    await tester.pumpAndSettle();
    expect(_tunerNode().value, 'House Lights, 105.1 FM');
    handle.dispose();
  });

  testWidgets('the tuner fits a 360 dp phone at 130% text', (tester) async {
    _viewport(tester, width: 360, scale: 1.3);
    final radio = _radio(_Live());
    addTearDown(radio.dispose);
    await _pumpOnAir(tester, radio);
    expect(tester.takeException(), isNull);
    expect(find.byType(FmTuner), findsOneWidget);
    expect(tester.getSize(find.byType(FmTuner)).width, greaterThan(180));
    expect(find.byTooltip('Next station'), findsOneWidget);
  });

  test('skips from the notification retune and carry the neighbours', () async {
    final audio = _Live();
    final radio = _radio(audio)..lineup = _lineup;
    addTearDown(radio.dispose);
    await radio.tune(_lineup[0]);
    expect(audio.neighbours, ['House Lights|After Dark']);
    audio.skipController.add(1);
    await Future<void>.delayed(Duration.zero);
    expect(radio.station?.id, 2);
    audio.skipController.add(-1);
    await Future<void>.delayed(Duration.zero);
    audio.skipController.add(-1);
    await Future<void>.delayed(Duration.zero);
    expect(radio.station?.id, 3);
    expect(audio.started, ['a', 'b', 'a', 'c']);

    final alone = _radio(_Live())..lineup = [_lineup[0]];
    addTearDown(alone.dispose);
    await alone.tune(_lineup[0]);
    expect(alone.canSkip, isFalse);
  });

  testWidgets('the mini player skips between stations', (tester) async {
    _viewport(tester);
    final audio = _Live();
    final radio = _radio(audio)..lineup = _lineup;
    addTearDown(radio.dispose);
    await tester.pumpWidget(
      LadoBApp(healthRepository: _Health(), liveRadio: radio),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Next station'), findsNothing);
    await radio.tune(_lineup[0]);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next station'));
    await tester.pumpAndSettle();
    expect(find.text('After Dark · 97.3 FM'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous station'));
    await tester.pumpAndSettle();
    expect(find.text('Orbital Signal · 88.7 FM'), findsOneWidget);
  });

  testWidgets('ON AIR follows a station change made elsewhere', (tester) async {
    _viewport(tester);
    final radio = _radio(_Live());
    addTearDown(radio.dispose);
    await _pumpOnAir(tester, radio);
    await radio.tune(_lineup[0]);
    await radio.skip(1);
    await tester.pumpAndSettle();
    expect(find.text('Provider b'), findsNothing);
    expect(find.text('Streaming Provider b'), findsOneWidget);
  });
}
