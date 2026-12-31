import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'account.dart' show offerServerUpdate;
import 'after_dark.dart';
import 'arrow_scroll.dart';
import 'auto_backup.dart';
import 'clock.dart';
import 'equations.dart';
import 'haptics.dart';
import 'l10n/tr.dart';
import 'licences.dart';
import 'modes.dart' show GameMode;
import 'packs.dart' show WordPack;
import 'page_column.dart';
import 'players.dart';
import 'words.dart' show WordBank;
import 'colour_vision.dart';
import 'routes.dart';
import 'scroll_shadows.dart';
import 'reader_detect.dart';
import 'reminders.dart';
import 'shortcuts_overlay.dart';
import 'stats.dart';
import 'store.dart';
import 'sync.dart';
import 'tiles/ids.dart';
import 'tiles/look.dart';
import 'update_check.dart';
import 'update_section.dart';
import 'app_log.dart';
import 'tonal.dart';
import 'ui.dart'
    show
        captionSize,
        tabularFigures,
        radiusContainer,
        radiusElement,
        radiusSheet;
import 'wiktionary.dart' show Wiktionary;

/// The look of the app: flat tonal surfaces on a generated tonal ramp (see
/// tonal.dart), lowercase monospace text. Four rules shape every widget: space
/// before containment (groups are told apart by distance and tone, not lines),
/// one edge language (a surface is filled or outlined, not both), a control
/// rhythm (heights 36, 40, 48, 56) and radius by role (see ui.dart).
///
/// The scheme, and the tones above the page, come from [schemeOf] and
/// [AppTones]; nothing here is written as a colour.
const _radius = BorderRadius.all(Radius.circular(radiusElement));

/// [t] with figures of one width, so timers and scores do not jitter.
TextTheme _tabular(TextTheme t) {
  TextStyle? f(TextStyle? s) => s?.copyWith(fontFeatures: tabularFigures);
  return t.copyWith(
    displayLarge: f(t.displayLarge),
    displayMedium: f(t.displayMedium),
    displaySmall: f(t.displaySmall),
    headlineLarge: f(t.headlineLarge),
    headlineMedium: f(t.headlineMedium),
    headlineSmall: f(t.headlineSmall),
    titleLarge: f(t.titleLarge),
    titleMedium: f(t.titleMedium),
    titleSmall: f(t.titleSmall),
    bodyLarge: f(t.bodyLarge),
    bodyMedium: f(t.bodyMedium),
    bodySmall: f(t.bodySmall),
    labelLarge: f(t.labelLarge),
    labelMedium: f(t.labelMedium),
    labelSmall: f(t.labelSmall),
  );
}

/// The theme for [b]; [black] is the dark one on true black (for OLED screens).
ThemeData buildTheme(
  Brightness b, {
  bool black = false,
  bool contrast = false,
  ColourVision vision = ColourVision.off,
  // the family of the font chosen; null is the default one
  String? font,
}) {
  final family = font ?? tileFonts[defaultTileFont]!.family;
  // Fira Sans first: it has the Cyrillic letters (a language's name in a list)
  // that the Latin fonts lack, and JetBrains Mono the signs
  final fallback = family == monoFont
      ? null
      : const [cyrillicFallback, monoFont];
  final ground = b == Brightness.light
      ? Ground.cream
      : (black ? Ground.black : Ground.night);
  final scheme = schemeOf(ground, contrast: contrast, vision: vision);
  final tones = AppTones.of(ground, contrast: contrast);
  const shape = RoundedRectangleBorder(borderRadius: _radius);
  const container = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(radiusContainer)),
  );
  final labelStyle = TextStyle(
    fontFamily: family,
    fontFamilyFallback: fallback,
    fontWeight: FontWeight.bold,
    letterSpacing: 1,
    fontSize: 15,
    fontFeatures: tabularFigures,
  );
  final theme = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    extensions: [tones],
    scaffoldBackgroundColor: scheme.surface,
    canvasColor: scheme.surface,
    cardColor: scheme.surface,
    // a dialog is a filled container with no edge
    dialogTheme: DialogThemeData(
      backgroundColor: tones.s1,
      surfaceTintColor: Colors.transparent,
      shadowColor: scheme.shadow,
      elevation: 12,
      shape: container,
      constraints: const BoxConstraints(minWidth: 280, maxWidth: columnWidth),
    ),
    // a sheet is the page colour, raised by a shadow, rounded at the top; its
    // handle is its own (SheetHeader), so every sheet's title stands alike
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: null,
      surfaceTintColor: Colors.transparent,
      shadowColor: scheme.shadow,
      elevation: 16,
      showDragHandle: false,
      constraints: const BoxConstraints(maxWidth: columnWidth),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(radiusSheet)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: tones.s1,
      surfaceTintColor: Colors.transparent,
      shadowColor: scheme.shadow,
      elevation: 8,
      shape: container,
    ),
    fontFamily: family,
    fontFamilyFallback: fallback,
    // Material's own small text (12 and 11) is raised to the app's floor
    textTheme: const TextTheme(
      bodySmall: TextStyle(fontSize: captionSize),
      labelMedium: TextStyle(fontSize: captionSize),
      labelSmall: TextStyle(fontSize: captionSize),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: family,
        fontFamilyFallback: fallback,
        fontWeight: FontWeight.bold,
        fontSize: 22,
        color: scheme.onSurface,
      ),
    ),
    // the action of a screen: the pink fill
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        minimumSize: const Size(0, 48),
        textStyle: labelStyle,
      ),
    ),
    // every other button is a tonal fill with no edge
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        minimumSize: const Size(0, 48),
        side: BorderSide.none,
        backgroundColor: tones.s2,
        foregroundColor: scheme.onSurface,
        textStyle: labelStyle,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: shape,
        textStyle: TextStyle(
          fontFamily: family,
          fontFamilyFallback: fallback,
          letterSpacing: 1,
        ),
      ),
    ),
    // a field is a tonal fill; focused, it gets the pink ring
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: tones.s1,
      border: const OutlineInputBorder(
        borderRadius: _radius,
        borderSide: BorderSide.none,
      ),
      enabledBorder: const OutlineInputBorder(
        borderRadius: _radius,
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: _radius,
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    cardTheme: CardThemeData(
      color: tones.s1,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: container,
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide.none,
      backgroundColor: tones.s1,
      selectedColor: scheme.secondaryContainer,
    ),
    // off is a track a tone above the card with a dim knob, on is the green
    // track with its own knob
    switchTheme: SwitchThemeData(
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      trackOutlineWidth: const WidgetStatePropertyAll(0),
      // a disabled switch is faded so it does not look like an off one
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.disabled)
            ? scheme.onSurface.withValues(alpha: 0.12)
            : s.contains(WidgetState.selected)
            ? scheme.secondary
            : tones.s3,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.disabled)
            ? scheme.onSurface.withValues(alpha: 0.38)
            : s.contains(WidgetState.selected)
            ? scheme.onSecondary
            : scheme.onSurfaceVariant,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: shape,
        side: BorderSide.none,
        backgroundColor: tones.s1,
        selectedBackgroundColor: scheme.secondaryContainer,
        selectedForegroundColor: scheme.onSecondaryContainer,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: tones.s3,
      linearMinHeight: 6,
    ),
  );
  return theme.copyWith(
    textTheme: _tabular(theme.textTheme),
    primaryTextTheme: _tabular(theme.primaryTextTheme),
  );
}

final appState = AppState();

/// The messenger of the whole app, so a toast can be shown from outside a
/// screen (the one that says a newer version is out).
final appMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// The navigator of the whole app, so a tapped notification can open a daily.
final appNavigatorKey = GlobalKey<NavigatorState>();

/// Keeps the games of a signed-in player the same on every device. What others
/// played is joined in only while the tabs are all there is on screen, as a game
/// or a review open over them holds on to rows of the history.
final appSync = Sync(appState)
  ..mayJoin = () => !(appNavigatorKey.currentState?.canPop() ?? false);

/// The friends, the leaderboards and the versus games of a signed-in player.
final players = Players(appSync, appState);

/// Whether the words for adults are open to the player.
final afterDark = AfterDark(appSync);

/// What the friends and everyone add up to, for a signed-in player.
final socialStats = SocialStats(appSync, appState, players);

/// Tells [appSync] when the last page over the tabs has closed.
class SyncGate extends NavigatorObserver {
  void _closed() {
    if (navigator?.canPop() ?? true) return;
    appSync.pagesClosed();
    offerServerUpdate();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _closed();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _closed();
}

/// Opens the pack for adults to who switched it on.
Future<void> startAfterDark() {
  WordPack.adultsMay = () => afterDark.open;
  afterDark.addListener(() {
    appState.afterDarkChanged();
    if (players.signedIn) unawaited(players.loadVersus());
  });
  return afterDark.start();
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerLicences();
  appLog.i('app', 'main starts');
  unawaited(appLog.start(version: appVersion));
  // in a browser: the labels of a screen reader, once there is one
  detectScreenReader();
  // the Wiktionary entries kept more than seven days are deleted now
  unawaited(Wiktionary.store?.prune());
  appState
      .load()
      .then((_) {
        // a new version keeps a copy of what it found, then looks for a newer one
        unawaited(AutoBackup.afterUpgrade(appState));
        _watchEquations();
        // reminders: a tapped notification opens that mode's daily; the plan is rebuilt now and on every change
        Reminders.onOpen = (m) {
          appState.setup(mode: m);
          appNavigatorKey.currentState?.pushNamed(Routes.daily);
        };
        Reminders.start();
        appSync.addListener(offerServerUpdate);
        unawaited(
          players
              .start()
              .then((_) => socialStats.start())
              .then((_) => startAfterDark())
              .then((_) => appSync.start()),
        );
        return checkForUpdateAtLaunch();
      })
      .then(_toastIfNewer);
  // ask the server the time (for the daily); the screens redraw when it answers,
  // since the date they show may change by it
  TrustedClock.sync().then((ok) {
    if (ok) appState.refresh();
  });
  WidgetsBinding.instance.addObserver(AppResume());
  runApp(const LexodleApp());
}

/// Scores the opening of the equations mode as soon as it is in use (chosen, or
/// already the mode at launch, or its length changed), on the worker thread.
void _watchEquations() {
  GameMode? mode;
  int? length;
  void check() {
    final now = appState.mode, n = appState.eqLength;
    final fresh = equationsNewlyInUse(mode, length, now, n);
    mode = now;
    length = n;
    if (!fresh) return;
    WordBank.languages().then((langs) {
      final lang = langs.firstWhere(
        (l) => l.code == appState.lang,
        orElse: () => langs.first,
      );
      return warmEquations(lang, n);
    });
  }

  appState.addListener(check);
  check();
}

/// Says in a toast that [version], found by the check at launch, is out, once
/// the app has a screen to show it on.
Future<void> _toastIfNewer(String? version) async {
  if (version == null) return;
  for (var i = 0; i < 50 && appMessengerKey.currentState == null; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  showUpdateToast(version);
}

/// Coming back to the app after it was left, perhaps over midnight: the day it
/// shows (the daily, the streak and its week) may have changed, so everything
/// that reads the date is drawn again, and the server's time is asked for
/// again if the last answer is old.
class AppResume with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    appState.refresh();
    unawaited(appSync.sync());
    unawaited(players.catchUp());
    if (!TrustedClock.isFresh()) {
      TrustedClock.sync().then((_) => appState.refresh());
    }
  }
}

class LexodleApp extends StatefulWidget {
  /// [initialRoute] is for tests; the app starts at the address it was opened
  /// at (the browser's, on the web).
  const LexodleApp({super.key, this.initialRoute, this.observers = const []});
  final String? initialRoute;
  final List<NavigatorObserver> observers;

  @override
  State<LexodleApp> createState() => _LexodleAppState();
}

class _LexodleAppState extends State<LexodleApp> with WidgetsBindingObserver {
  late final _observers = [...widget.observers, SyncGate()];

  @override
  void initState() {
    super.initState();
    applyUiLang(appState.uiLang);
    uiLocale.addListener(_languageChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    uiLocale.removeListener(_languageChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The phone's language was changed while the app is open.
  @override
  void didChangeLocales(List<Locale>? locales) => applyUiLang(appState.uiLang);

  /// Strings come from [tr], which no widget depends on, so every widget is
  /// built again. Their state, and so the screens open, stay as they are.
  void _languageChanged() {
    void rebuild() {
      if (!mounted) return;
      try {
        void visit(Element e) {
          e.markNeedsBuild();
          e.visitChildren(visit);
        }

        visit(context as Element);
      } catch (e) {
        appLog.w('l10n', 'could not redraw the app: ${e.runtimeType}');
      }
    }

    // nothing may be marked while the tree is being built
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      scheduler.addPostFrameCallback((_) => rebuild());
    } else {
      rebuild();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final font = tileFonts[fontInUse]!;
        // the size a font is drawn at, on top of the one chosen in settings
        final textScale = appState.textScale * font.scale;
        return MaterialApp(
          title: 'lexodle',
          locale: uiLocale.value,
          supportedLocales: [for (final code in enabledUiLangs) Locale(code)],
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          scaffoldMessengerKey: appMessengerKey,
          navigatorKey: appNavigatorKey,
          debugShowCheckedModeBanner: false,
          theme: buildTheme(
            Brightness.light,
            contrast: appState.contrast,
            vision: appState.colourVision,
            font: font.family,
          ),
          darkTheme: buildTheme(
            Brightness.dark,
            black: appState.blackTheme,
            contrast: appState.contrast,
            vision: appState.colourVision,
            font: font.family,
          ),
          themeMode: appState.themeMode,
          initialRoute: widget.initialRoute,
          // a mouse drags a list as a finger does
          scrollBehavior: const AppScrollBehavior(),
          navigatorObservers: _observers,
          // up and down scroll whatever the mouse is over, on every screen
          // and a press anywhere gives a short vibration on a phone
          // and Alt held shows the shortcuts and gestures
          builder: (context, child) => MediaQuery.withClampedTextScaling(
            // the text size chosen in settings, on top of the device's
            minScaleFactor: textScale,
            maxScaleFactor: textScale,
            child: ShortcutsOverlay(
              child: TapHaptics(child: ArrowScroll(child: child!)),
            ),
          ),
          onGenerateRoute: onGenerateRoute,
          onGenerateInitialRoutes: onGenerateInitialRoutes,
        );
      },
    );
  }
}

/// Scrolling by dragging, with a mouse or a pen as well as a finger (Flutter's
/// default leaves the mouse to the wheel and the scroll bar), and the Material
/// stretch at the ends of every list on every platform, as on Android 12.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => StretchingOverscrollIndicator(
    axisDirection: details.direction,
    clipBehavior: details.decorationClipBehavior ?? Clip.hardEdge,
    child: child,
  );

  /// Flutter's own scroll bar (on a computer only), and a shadow on each edge
  /// with more beyond it.
  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final bar = super.buildScrollbar(context, child, details);
    return axisDirectionToAxis(details.direction) == Axis.vertical
        ? ScrollShadows(direction: details.direction, child: bar)
        : bar;
  }

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
    PointerDeviceKind.stylus,
    PointerDeviceKind.trackpad,
  };
}
