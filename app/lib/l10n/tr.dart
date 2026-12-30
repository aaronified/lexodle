import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/widgets.dart' show WidgetsBinding;

import '../app_log.dart';
import 'gen/app_localizations.dart';

export 'gen/app_localizations.dart' show AppLocalizations;

/// Every interface language the app has strings for, each named in itself.
const uiLangNames = {
  'en': 'english',
  'es': 'español',
  'fr': 'français',
  'de': 'deutsch',
  'it': 'italiano',
  'pt': 'português',
  'nl': 'nederlands',
  'pl': 'polski',
  'sv': 'svenska',
  'da': 'dansk',
  'nb': 'norsk',
  'tr': 'türkçe',
  'ro': 'română',
  'cs': 'čeština',
  'id': 'indonesia',
  'hu': 'magyar',
  'ca': 'català',
  'ru': 'русский',
  'uk': 'українська',
};

/// The interface languages on offer; the "app language" setting appears when
/// there is more than one. Tests may narrow it.
List<String> enabledUiLangs = uiLangNames.keys.toList();

/// The locale the interface is in; the app rebuilds when it changes.
final uiLocale = ValueNotifier<Locale>(const Locale('en'));

AppLocalizations _tr = lookupAppLocalizations(const Locale('en'));

/// The interface's strings, for code with or without a BuildContext. Read it
/// when the string is shown; do not keep the result.
AppLocalizations get tr => _tr;

/// Puts the interface in [chosen], or, when that is null (or not on offer), in
/// the first of the phone's languages on offer, and in English if none is.
void applyUiLang(String? chosen) {
  try {
    final code = chosen != null && enabledUiLangs.contains(chosen)
        ? chosen
        : _phoneLang();
    final locale = Locale(code ?? 'en');
    _tr = lookupAppLocalizations(locale);
    uiLocale.value = locale;
  } catch (e) {
    appLog.w('l10n', 'could not set the language: ${e.runtimeType}');
  }
}

/// The first of the phone's languages that is on offer, or null.
String? _phoneLang() {
  PlatformDispatcher dispatcher;
  try {
    // the binding's, which a test can set
    dispatcher = WidgetsBinding.instance.platformDispatcher;
  } catch (_) {
    // no binding yet (a plain unit test): the engine's own
    dispatcher = PlatformDispatcher.instance;
  }
  final locales = dispatcher.locales;
  for (final l in locales) {
    if (enabledUiLangs.contains(l.languageCode)) return l.languageCode;
  }
  return null;
}
