import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import 'app_log.dart';
import 'web_account_stub.dart'
    if (dart.library.js_interop) 'web_account_web.dart';

/// Picking a Google account to sign in with, on Android. A web page shows
/// Google's own button instead (web_account_web.dart). What comes back is a
/// token that says who the player is; it is good for an hour and is only shown
/// to Lexodle's server.
class GoogleAccount {
  /// What the app uses; tests put a fake one here.
  static GoogleAccount current = GoogleAccount();

  /// Google's ID for Lexodle's web sign-in, which the server knows too
  /// (server/wrangler.jsonc). It is not a secret. Without it there is no way to
  /// sign in, and nothing about it is shown.
  static String webClientId =
      '683371979139-6sd0c8q531tagqel2h6nkdhje1hgq80t.apps.googleusercontent.com';

  static const _channel = MethodChannel('io.github.aaronified.lexodle/google');
  Future<void>? _ready;
  Future<Uint8List?>? _mark;

  /// Whether the player can sign in here.
  static bool get offered =>
      webClientId.isNotEmpty &&
      (kIsWeb || defaultTargetPlatform == TargetPlatform.android);

  Future<GoogleSignInPlatform> _google() async {
    final google = GoogleSignInPlatform.instance;
    await (_ready ??= google.init(InitParameters(serverClientId: webClientId)));
    return google;
  }

  /// Opens Google's account picker: the token of the account, or null when the
  /// player closed it.
  Future<String?> pick() async {
    try {
      final google = await _google();
      final r = await google.authenticate(const AuthenticateParameters());
      return r.authenticationTokens.idToken;
    } on GoogleSignInException catch (e) {
      // (Google says "canceled" for some mistakes in its setup too)
      appLog.i('google', 'no account: ${e.code.name}');
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  /// The permission to read the age group of the account, and nothing else.
  static const ageScope =
      'https://www.googleapis.com/auth/profile.agerange.read';

  /// Gets ready to ask for it: a web page may open Google's window only at once
  /// on a tap, so its script has to be there before.
  Future<void> readyForAge() async {
    if (kIsWeb) await loadGoogle();
  }

  /// Asks the player to let Lexodle read the age group of the [account] they
  /// signed in with: a token for that, good for an hour, or null when they said
  /// no. Lexodle's server alone uses it, once (server/src/adult.js).
  Future<String?> ageToken(String? account, String email) async {
    try {
      if (kIsWeb) return await googleToken(webClientId, ageScope, email);
      final google = await _google();
      final r = await google.clientAuthorizationTokensForScopes(
        ClientAuthorizationTokensForScopesParameters(
          request: AuthorizationRequestDetails(
            scopes: const [ageScope],
            userId: account,
            email: email,
            promptIfUnauthorized: true,
          ),
        ),
      );
      return r?.accessToken;
    } on GoogleSignInException catch (e) {
      appLog.i('google', 'no age group: ${e.code.name}');
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  /// Forgets the account picked, so that the next time asks again.
  Future<void> forget() async {
    if (kIsWeb) return;
    try {
      await (await _google()).signOut(const SignOutParams());
    } catch (e) {
      appLog.w('google', 'could not forget the account: ${e.runtimeType}');
    }
  }

  /// Google's mark for its button, from Google's own library on the phone.
  Future<Uint8List?> mark() => _mark ??= _readMark();

  Future<Uint8List?> _readMark() async {
    try {
      return await _channel.invokeMethod<Uint8List>('mark');
    } catch (e) {
      appLog.w('google', 'no mark for the button: ${e.runtimeType}');
      return null;
    }
  }
}
