import 'package:flutter/widgets.dart';

/// Google's own button, which only a web page has.
Widget googleButton({
  required String clientId,
  required void Function(String idToken) onPick,
  required bool dark,
  required String lang,
}) => const SizedBox.shrink();

/// Google's script, and its window that asks for a permission: only a web page
/// needs them.
Future<void> loadGoogle() async {}
Future<String?> googleToken(
  String clientId,
  String scope,
  String email,
) async => null;

/// Loads the page again: there is none here.
void reloadPage() {}
