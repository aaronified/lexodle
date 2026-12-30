import 'package:flutter/widgets.dart';
import 'package:google_identity_services_web/id.dart';
import 'package:google_identity_services_web/loader.dart';
import 'package:web/web.dart' as web;

import 'app_log.dart';

/// Google's script, asked for once, and only when its button is to be shown: a
/// page that never shows it asks Google for nothing.
Future<void>? _ready;
void Function(String idToken)? _onPick;

Future<void> _load(String clientId) async {
  await loadWebSdk();
  id.initialize(
    IdConfiguration(
      client_id: clientId,
      callback: (CredentialResponse r) {
        final token = r.credential;
        if (token == null) {
          appLog.w('google', 'no token: ${r.error}');
        } else {
          _onPick?.call(token);
        }
      },
    ),
  );
}

/// Google's own button (it allows no other in a page). It opens its account
/// picker and [onPick] is given the token of the account.
Widget googleButton({
  required String clientId,
  required void Function(String idToken) onPick,
  required bool dark,
  required String lang,
}) {
  _onPick = onPick;
  return FutureBuilder<void>(
    future: _ready ??= _load(clientId),
    // (as high as the button, so the card does not jump when it comes)
    builder: (_, snap) => SizedBox(
      height: 44,
      child: snap.connectionState != ConnectionState.done || snap.hasError
          ? null
          : HtmlElementView.fromTagName(
              key: ValueKey('google-$dark-$lang'),
              tagName: 'div',
              onElementCreated: (element) => id.renderButton(
                element,
                GsiButtonConfiguration(
                  theme: dark ? ButtonTheme.filled_black : ButtonTheme.outline,
                  size: ButtonSize.large,
                  text: ButtonText.signin_with,
                  locale: lang,
                ),
              ),
            ),
    ),
  );
}

/// Loads the page again, for the newest version.
void reloadPage() => web.window.location.reload();
