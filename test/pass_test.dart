import 'package:behanek/core/db.dart';
import 'package:behanek/core/settings.dart';
import 'package:behanek/export/purchases.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Ol1n Pass unlocks import while it lasts, and locks it again after', () async {
    final db = AppDb(NativeDatabase.memory());
    addTearDown(db.close);
    final settings = AppSettings(db);
    final purchases = Purchases(settings);
    final pass = ValueNotifier(false);
    var notified = 0;
    purchases
      ..addListener(() => notified++)
      ..attachPass(pass);
    expect(purchases.unlocked, isFalse);

    pass.value = true;
    expect(purchases.unlocked, isTrue);
    // Never written to the settings.
    expect(settings.importUnlocked, isFalse);

    pass.value = false;
    expect(purchases.unlocked, isFalse);
    expect(notified, greaterThanOrEqualTo(3));
  });
}
