import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:ol1n_pass/ol1n_pass.dart';

import '../l10n/l10n.dart';
import 'purchases.dart';

/// Ol1n Pass in Běhánek: unlocks GPX import next to the app's own purchase.
/// Builds without the RevenueCat keys have no Pass at all: no SDK start, no
/// button. The Firebase tester APK is built without them.
class PassAccess {
  PassAccess._();

  static const _iosKey = String.fromEnvironment('RC_IOS_KEY');
  static const _androidKey = String.fromEnvironment('RC_ANDROID_KEY');
  static const _keychainGroup = String.fromEnvironment('PASS_KEYCHAIN_GROUP');

  static bool get available =>
      !kIsWeb &&
      switch (defaultTargetPlatform) {
        TargetPlatform.iOS => _iosKey.isNotEmpty,
        TargetPlatform.android => _androidKey.isNotEmpty,
        _ => false,
      };

  /// Starts the Pass SDK. Not awaited by main(): import follows
  /// [PassService.hasPass] whenever it arrives.
  static Future<void> init() async {
    if (!available) return;
    await PassService.instance.init(const PassConfig(
      appSlug: 'behanek',
      revenueCatApiKeyIos: _iosKey,
      revenueCatApiKeyAndroid: _androidKey,
      iosKeychainAccessGroup: _keychainGroup,
    ));
  }

  /// Wires the Pass into [purchases] when this build has one.
  static void attach(Purchases purchases) {
    if (!available) return;
    final pass = PassService.instance;
    purchases.attachPass(pass.hasPass, restore: pass.restore);
  }

  static Future<void> showPaywall(BuildContext context, Purchases purchases) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => ListenableBuilder(
          listenable: purchases,
          builder: (context, _) {
            final product = purchases.product;
            return PassPaywall(
              appUnlock: product == null || purchases.unlocked
                  ? null
                  : PassAppUnlock(
                      title: context.l.import_title,
                      price: product.price,
                      onBuy: purchases.buy,
                    ),
              // Yearly is not sold, and link codes need pass-api.
              showYearly: false,
              showLinkCode: false,
            );
          },
        ),
      );
}

/// Opens the Pass paywall; nothing when the build has no Pass.
class PassButton extends StatelessWidget {
  const PassButton({super.key, required this.purchases});

  final Purchases purchases;

  @override
  Widget build(BuildContext context) {
    if (!PassAccess.available) return const SizedBox.shrink();
    return TextButton(
      onPressed: () => PassAccess.showPaywall(context, purchases),
      child: const Text('OL1N PASS',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 2)),
    );
  }
}
