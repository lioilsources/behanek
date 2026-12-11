import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ol1n_telemetry/ol1n_telemetry.dart';

import '../audio/audio_cues.dart';
import '../core/db.dart';
import '../core/settings.dart';
import '../pacer/cue.dart';
import '../pacer/form_model.dart';
import '../telemetry/telemetry_dictionary.dart';
import 'geo.dart';
import 'live_status.dart';
import 'location_source.dart';
import 'run_tracker.dart';

enum Phase { idle, countdown, active, stopped }

/// Čím pacer dnes měří: formou z historie, nebo duchem konkrétního běhu.
sealed class PacerChoice {
  const PacerChoice();
}

class FormPacer extends PacerChoice {
  const FormPacer();
}

class GhostPacer extends PacerChoice {
  final RunRow run;
  const GhostPacer(this.run);
}

/// Řídí jeden běh: GPS -> tracker -> průběžné ukládání -> cue v intervalech.
class RunController extends ChangeNotifier {
  final AppDb db;
  final AppSettings settings;
  final AudioCues audio;

  /// Live Activity (iOS) / živá notifikace (Android).
  final LiveRunStatus live;

  RunController(this.db, this.settings, this.audio, {LiveRunStatus? live})
      : live = live ?? LiveRunStatus();

  Phase phase = Phase.idle;
  int countdown = 0;
  RunTracker? tracker;
  int? _runId;
  int _flushed = 0;

  StreamSubscription<GpsFix>? _gps;
  Timer? _ticker;
  GpsFix? lastFix;

  FormProfile? profile;
  Ghost? ghost;
  PacerChoice pacer = const FormPacer();
  double _nextCueAt = 0;

  /// Měření: jeden běh od startu po uložení / zahození (`run_start` / `run_end`).
  TelemetryFlow? _flow;
  bool _resumedAfterStop = false;

  DateTime get now => DateTime.now();

  bool get hasGpsFix => lastFix != null && lastFix!.accuracy <= 25;

  /// Zapne GPS na obrazovce Běh, aby byl signál, než běžec zmáčkne start.
  Future<LocationAccess> warmUp() async {
    final access = await LocationSource.ensurePermission();
    if (access != LocationAccess.granted) return access;
    _gps ??= LocationSource.stream().listen(_onFix, onError: (_) {});
    unawaited(live.prepare());
    profile = FormProfile.build(await db.pastRuns(), now);
    notifyListeners();
    return access;
  }

  /// Opuštění obrazovky bez startu — GPS zase vypnout.
  Future<void> coolDown() async {
    if (phase != Phase.idle) return;
    await _gps?.cancel();
    _gps = null;
    lastFix = null;
  }

  Future<void> choosePacer(PacerChoice c) async {
    pacer = c;
    ghost = null;
    if (c is GhostPacer) {
      Telemetry.feature('ghost');
      ghost = Ghost(c.run.id, c.run.startedAt, await db.pointsOf(c.run.id));
    }
    notifyListeners();
  }

  /// Minulé běhy se startem do 300 m od současné polohy — kandidáti na ducha.
  Future<List<RunRow>> ghostCandidates(List<RunRow> runs) async {
    final fix = lastFix;
    if (fix == null) return [];
    final out = <RunRow>[];
    for (final r in runs.take(100)) {
      final p = await db.firstPointOf(r.id);
      if (p == null) continue;
      final d = haversineM(fix.lat, fix.lon, p.lat, p.lon);
      if (d <= 300) out.add(r);
    }
    return out;
  }

  Future<void> start() async {
    if (phase != Phase.idle) return;
    phase = Phase.countdown;
    _resumedAfterStop = false;
    _flow = Telemetry.flow(
      'run',
      {
        'pacer': pacer is GhostPacer
            ? 'ghost'
            : profile == null
                ? 'none'
                : 'form',
        'pacer_goal': settings.pacerTarget.name,
        'cues': settings.cueMode.name,
        'cue_interval': '${settings.cueIntervalS}',
        'auto_pause': settings.autoPause,
        'metronome': settings.metronome,
      },
      _runEndProps,
    );
    await audio.setLanguage(settings.cueLang);
    for (countdown = 3; countdown > 0; countdown--) {
      notifyListeners();
      unawaited(audio.countdownBeep());
      await Future.delayed(const Duration(seconds: 1));
      if (phase != Phase.countdown) return; // zrušeno během odpočtu
    }
    unawaited(audio.countdownBeep(last: true).then((_) => audio.releaseFocus()));
    final startedAt = now;
    tracker = RunTracker(startedAt: startedAt, autoPauseEnabled: settings.autoPause);
    _runId = await db.startRun(startedAt);
    _flushed = 0;
    _nextCueAt = settings.cueIntervalS.toDouble();
    phase = Phase.active;
    if (settings.metronome) audio.startMetronome(settings.metronomeBpm);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _pushLive(force: true);
    notifyListeners();
  }

  /// Vlastnosti `run_end`: jen pásmo času v pohybu, žádná vzdálenost ani poloha.
  Map<String, Object> _runEndProps() => {
        'duration_band': runDurationBand(tracker?.movingTimeS(now) ?? 0),
        'resumed': _resumedAfterStop,
      };

  void _endFlow(String result) {
    _flow?.end(result, _runEndProps());
    _flow = null;
  }

  void cancelCountdown() {
    if (phase == Phase.countdown) {
      _endFlow('cancel');
      phase = Phase.idle;
      notifyListeners();
    }
  }

  void _onFix(GpsFix fix) {
    lastFix = fix;
    final tr = tracker;
    if (phase == Phase.active && tr != null) {
      final before = tr.state;
      tr.addFix(fix);
      if (before != tr.state) _onStateChanged(tr.state);
    }
    notifyListeners();
  }

  void _onStateChanged(RunState s) {
    _pushLive(force: true);
    if (s == RunState.running && settings.metronome) {
      audio.startMetronome(settings.metronomeBpm);
    } else if (s != RunState.running) {
      audio.stopMetronome();
    }
  }

  void togglePause() {
    final tr = tracker;
    if (tr == null || phase != Phase.active) return;
    if (tr.state == RunState.running) {
      Telemetry.feature('manual_pause');
      tr.pause(now);
    } else {
      tr.resume(now);
    }
    _onStateChanged(tr.state);
    notifyListeners();
  }

  Future<void> _tick() async {
    final tr = tracker;
    if (tr == null) return;
    if (tr.points.length - _flushed >= 10) await _flush();
    final moving = tr.movingTimeS(now);
    if (tr.state == RunState.running && moving >= _nextCueAt) {
      _nextCueAt += settings.cueIntervalS;
      unawaited(audio.play(currentCue(), settings.cueMode));
    }
    _pushLive();
    notifyListeners();
  }

  /// Stav běhu do Live Activity / notifikace. Bez `force` se posílá nejvýš jednou za pár sekund.
  void _pushLive({bool force = false}) {
    final tr = tracker;
    if (tr == null || (phase != Phase.active && phase != Phase.stopped)) return;
    unawaited(live.update(
      distanceM: tr.distanceM,
      movingTimeS: tr.movingTimeS(now),
      paceSPerKm: tr.state == RunState.running ? tr.currentPace : null,
      paused: tr.state != RunState.running,
      unit: settings.unit,
      force: force,
    ));
  }

  double? get targetPace {
    final p = profile;
    final tr = tracker;
    if (p == null || tr == null || pacer is! FormPacer) return null;
    final f = settings.pacerTarget == PacerTarget.improve ? 0.98 : 1.0;
    return p.withFactor(f).targetPaceAt(tr.distanceM);
  }

  /// Kladné = napřed před duchem.
  double? get ghostDeltaM {
    final g = ghost;
    final tr = tracker;
    if (g == null || tr == null) return null;
    return tr.distanceM - g.distanceAt(tr.movingTimeS(now));
  }

  Cue currentCue() {
    final tr = tracker!;
    return CueBuilder(settings.cueLang, settings.unit).build(
      distanceM: tr.distanceM,
      movingTimeS: tr.movingTimeS(now),
      currentPace: tr.currentPace,
      targetPace: targetPace,
      ghostDeltaM: ghostDeltaM,
    );
  }

  Future<void> _flush() async {
    final tr = tracker;
    final id = _runId;
    if (tr == null || id == null) return;
    final pending = tr.points.sublist(_flushed);
    _flushed = tr.points.length;
    await db.appendPoints(id, pending);
  }

  /// Slide-to-stop: zastaví záznam, čeká na rozhodnutí uložit / zahodit / pokračovat.
  void stop() {
    final tr = tracker;
    if (tr == null) return;
    if (tr.state == RunState.running) tr.pause(now);
    audio.stopMetronome();
    phase = Phase.stopped;
    _pushLive(force: true);
    notifyListeners();
  }

  void continueRun() {
    if (phase != Phase.stopped) return;
    _resumedAfterStop = true;
    phase = Phase.active;
    tracker?.resume(now);
    _onStateChanged(RunState.running);
    notifyListeners();
  }

  Future<int?> save() async {
    final tr = tracker;
    final id = _runId;
    if (tr == null || id == null) return null;
    await _flush();
    final stats = tr.finish(now);
    if (tr.points.length < 2) {
      _endFlow('too_short');
      await db.discardRun(id);
      await _reset();
      return null;
    }
    await db.finishRun(id, stats, endedAt: now);
    _endFlow('ok');
    // První uložený vlastní běh = první skutečný užitek appky.
    Telemetry.activation();
    await _reset();
    return id;
  }

  Future<void> discard() async {
    final id = _runId;
    _endFlow('discard');
    if (id != null) await db.discardRun(id);
    await _reset();
  }

  Future<void> _reset() async {
    _ticker?.cancel();
    _ticker = null;
    audio.stopMetronome();
    await _gps?.cancel();
    _gps = null;
    await live.end();
    tracker = null;
    _runId = null;
    lastFix = null;
    ghost = null;
    pacer = const FormPacer();
    phase = Phase.idle;
    notifyListeners();
  }
}
