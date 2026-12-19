// Kontroly ze sady ol1n_telemetry (README „Testovací sada“): slovník ↔
// docs/telemetry.md, žádný volný text, verze ↔ pubspec, bez klíče žádná síť,
// vypnuto = nic, doslovné názvy událostí.

import 'dart:io';

import 'package:behanek/telemetry/telemetry_dictionary.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ol1n_telemetry/ol1n_telemetry.dart';
import 'package:ol1n_telemetry/testing.dart';

const _common = {'unit': 'km'};
const _pause = {'running': false};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('docs/telemetry.md lists exactly the dictionary', () {
    expect(
      telemetryDocProblems(
        behanekDictionary,
        File('docs/telemetry.md').readAsStringSync(),
      ),
      isEmpty,
    );
  });

  test('no property is free text', () {
    expect(telemetryDictionaryProblems(behanekDictionary), isEmpty);
  });

  test('app version matches pubspec.yaml', () {
    expect(
      telemetryVersionProblems(
        kAppVersion,
        File('pubspec.yaml').readAsStringSync(),
      ),
      isEmpty,
    );
  });

  test('the code sends only dictionary events, and every one of them', () {
    // LiveOps events are sent by ol1n_liveops through `meter: Telemetry.track`,
    // so the source scan never sees them; liveops_test.dart covers the wiring.
    final liveOps = TelemetryDictionary.liveOps(
      coreActions: {'run_completed'},
    ).keys.toSet()..add('review_requested');
    final problems = [
      for (final p in telemetryTrackCallProblems(behanekDictionary))
        if (p.startsWith('never sent: '))
          ...() {
            final rest = p
                .substring(12)
                .split(', ')
                .where((e) => !liveOps.contains(e));
            return rest.isEmpty
                ? <String>[]
                : ['never sent: ${rest.join(', ')}'];
          }()
        else
          p,
    ];
    expect(problems, isEmpty);
  });

  test('no key, no network', () async {
    expect(
      await telemetryNoKeyProblems(
        behanekDictionary,
        common: () => _common,
        pauseProps: () => _pause,
      ),
      isEmpty,
    );
  }, skip: const bool.fromEnvironment('TELEMETRY_DEBUG'));

  test('off means nothing', () async {
    expect(
      await telemetryOffProblems(
        behanekDictionary,
        common: () => _common,
        pauseProps: () => _pause,
      ),
      isEmpty,
    );
  });

  test('run duration bands', () {
    expect(runDurationBand(0), '0-9');
    expect(runDurationBand(599), '0-9');
    expect(runDurationBand(600), '10-29');
    expect(runDurationBand(1799), '10-29');
    expect(runDurationBand(1800), '30-59');
    expect(runDurationBand(3600), '60+');
    expect(kRunDurationBands, containsAll(['0-9', '10-29', '30-59', '60+']));
  });
}
