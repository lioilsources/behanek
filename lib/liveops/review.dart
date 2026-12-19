import 'package:ol1n_liveops/ol1n_liveops.dart';
import 'package:ol1n_telemetry/ol1n_telemetry.dart';

import '../telemetry/telemetry_dictionary.dart';

/// Numeric App Store id (`apple_id` in StoreMetrics `apps.yaml`); the
/// "Rate the app" row opens its write-review page.
const kAppStoreId = '6831092922';

/// The app's core action (`core_action` in `apps.yaml`): a saved recorded run.
const kRunCompleted = 'run_completed';

/// Review prompt through `ol1n_liveops`. The package decides when the native
/// dialog may show; the app only reports the success moment. No own star
/// dialog, no "do you like the app?" question, no reward.
Future<void> initLiveOps(TelemetryStore store) => Ol1nLiveOps.init(
  LiveOpsConfig(
    app: kTelemetryApp,
    appVersion: kAppVersion,
    appStoreId: kAppStoreId,
    store: _TelemetryBackedStore(store),
    meter: Telemetry.track,
  ),
);

/// A recorded run was saved: count the core action, then offer the review
/// moment (the package waits 1.5 s, past the transition to the run detail).
ReviewVerdict runCompleted() {
  Ol1nLiveOps.coreAction(kRunCompleted);
  return Ol1nLiveOps.review.happyMoment(kRunCompleted);
}

/// The same key-value file store as telemetry, under its own directory.
class _TelemetryBackedStore implements LiveOpsStore {
  _TelemetryBackedStore(this._inner);

  final TelemetryStore _inner;

  @override
  Future<String?> read(String key) => _inner.read(key);

  @override
  Future<void> write(String key, String value) => _inner.write(key, value);

  @override
  Future<void> remove(String key) => _inner.remove(key);
}
