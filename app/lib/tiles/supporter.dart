/// The Play Store version's one-time purchase. The GitHub version (the
/// default) never asks for it: everything there is unlocked by achievements.
///
/// FOR THE PLAY BUILD: build with `--dart-define=STORE=play`, add Google Play
/// Billing, and at start set [Supporter.purchase] to a function that runs the
/// purchase flow and returns whether it went through; also call
/// `appState.setSupporter(true)` when the store reports an earlier purchase
/// (restore on a new phone: it is not part of a backup), and `false` on a
/// refund. With [Supporter.canBuy] false the app shows no purchase button.
library;

import '../app_log.dart';
import '../main.dart';

/// Whether this is the Play Store build.
const playStore = String.fromEnvironment('STORE') == 'play';

class Supporter {
  const Supporter._();

  /// The billing flow, when one is wired.
  static Future<bool> Function()? purchase;

  static bool get owned => appState.supporter;

  static bool get canBuy => purchase != null && !owned;

  /// Runs the purchase; true once it is owned.
  static Future<bool> buy() async {
    final run = purchase;
    if (run == null) return owned;
    try {
      if (await run()) appState.setSupporter(true);
    } catch (e) {
      appLog.w('supporter', 'the purchase failed: ${e.runtimeType}');
    }
    return owned;
  }
}
