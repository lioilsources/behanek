// Review prompt wiring: a saved run counts the core action and reaches the
// package's happyMoment. The rules themselves are tested in ol1n_liveops.
import 'package:behanek/liveops/review.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ol1n_liveops/ol1n_liveops.dart';

class _NoStore implements ReviewPlatform {
  int requests = 0;
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<void> requestReview() async => requests++;
  @override
  Future<void> openStoreListing({String? appStoreId}) async {}
}

void main() {
  test('runCompleted counts run_completed and asks happyMoment', () async {
    final sent = <(String, Map<String, Object>)>[];
    final platform = _NoStore();
    await Ol1nLiveOps.init(
      LiveOpsConfig(
        app: 'behanek',
        appVersion: '1.0.0',
        appStoreId: kAppStoreId,
        store: MemoryLiveOpsStore(),
        meter: (e, p) => sent.add((e, p)),
      ),
      platform: platform,
      observeLifecycle: false,
    );

    final verdict = runCompleted();

    expect(
      sent.any((s) => s.$1 == 'core_action' && s.$2['action'] == kRunCompleted),
      isTrue,
    );
    // A fresh install is never prompted; the package decided, not the app.
    expect(verdict, ReviewVerdict.fewActiveDays);
    expect(platform.requests, 0);
  });
}
