import 'package:flutter/widgets.dart';

/// Google's own button, which only a web page has.
Widget googleButton({
  required String clientId,
  required void Function(String idToken) onPick,
  required bool dark,
  required String lang,
}) => const SizedBox.shrink();

/// Loads the page again: there is none here.
void reloadPage() {}
