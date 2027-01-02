import 'package:flutter/material.dart';

import 'app_log.dart';
import 'motion.dart';
import 'page_column.dart';

import 'ui.dart' show radiusSheet;
import 'ui_kit.dart';
import 'l10n/tr.dart';

/// The route of a settings or history page: a sheet that rises from the bottom
/// to just below the app's top bar. The top bar stays on show and live (a tap
/// on it reaches the page under, so the language pill and the cog still work);
/// the page under is dimmed as the sheet rises. A sheet
/// opened on top of another (reminders from settings) has no dimming of its own.
class PageSheetRoute<T> extends PopupRoute<T> {
  PageSheetRoute({required this.builder, super.settings});

  /// Builds the page, which draws its own [PageSheet] frame.
  final WidgetBuilder builder;

  static int _open = 0;
  late final int _depth;

  @override
  void install() {
    _depth = _open++;
    super.install();
  }

  @override
  void dispose() {
    _open--;
    super.dispose();
  }

  /// Once the handle is taken hold of, the sheet moves linearly with the
  /// controller, under the finger and in the glide after it, not along the
  /// curves it rises and leaves on.
  bool _linear = false;

  /// The finger takes the handle: a sheet still moving stops where it is.
  void dragStart() {
    final c = controller;
    if (c == null || !isCurrent) return;
    c.stop();
    if (_linear) return;
    // still rising: keep it where it is seen
    final at = c.value < 1 ? Motion.enter.transform(c.value) : 1.0;
    _linear = true;
    c.value = at;
  }

  /// The sheet follows the finger on its handle: [dy] down moves it that far
  /// ([height] is the sheet's own).
  void dragUpdate(double dy, double height) {
    final c = controller;
    if (c == null || height <= 0) return;
    c.value = (c.value - dy / height).clamp(0.0, 1.0);
  }

  /// The finger lifts: a flick carries the sheet on, down to close it or up
  /// to open it; let go slowly, a sheet pulled more than a third of the way
  /// closes and any other settles back open. [velocity] is the finger's, in
  /// pixels a second down, and [height] the sheet's.
  void dragEnd(double velocity, double height) {
    final c = controller;
    if (c == null || !isCurrent || height <= 0) return;
    final close = velocity > 700 || (velocity > -700 && c.value < 0.66);
    final left = close ? c.value : 1 - c.value;
    // the speed of the finger, where it goes the same way
    final speed = (close ? velocity : -velocity) / height;
    try {
      if (close) {
        navigator?.pop();
        // on at the finger's speed, never slower than the button closes it
        final time = speed > 0
            ? Duration(milliseconds: (1000 * left / speed).round())
            : Motion.sheetOut * left;
        c.animateBack(
          0,
          duration: routeTime(
            this,
            time > Motion.sheetOut ? Motion.sheetOut : time,
          ),
          curve: speed > 0 ? Curves.linear : Motion.leave,
        );
      } else if (left > 0) {
        // easeOutCubic starts at three times its average speed
        final time = speed > 0
            ? Duration(milliseconds: (3000 * left / speed).round())
            : Motion.sheet;
        c.animateTo(
          1,
          duration: routeTime(this, time > Motion.sheet ? Motion.sheet : time),
          curve: Motion.enter,
        );
      }
    } catch (e) {
      appLog.w('sheet', 'could not settle: ${e.runtimeType}');
    }
  }

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => false;

  @override
  String? get barrierLabel => tr.gameClose;

  @override
  Duration get transitionDuration => routeTime(this, Motion.sheet);

  @override
  Duration get reverseTransitionDuration => routeTime(this, Motion.sheetOut);

  // no barrier over the whole screen: it would absorb every tap on the top bar
  @override
  Widget buildModalBarrier() => const SizedBox.shrink();

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: _SheetCurve(this, Motion.enter),
      reverseCurve: _SheetCurve(this, Motion.leave),
    );
    // the sheet starts where the top bar ends
    final top = MediaQuery.paddingOf(context).top + topBarInset - 8;
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          top: top,
          child: Stack(
            children: [
              if (_depth == 0)
                Positioned.fill(
                  child: FadeTransition(
                    opacity: curved,
                    child: GestureDetector(
                      key: const ValueKey('sheet-scrim'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => Navigator.maybePop(context),
                      child: ColoredBox(
                        color: Theme.of(context).colorScheme.scrim
                            .withValues(alpha: .55),
                      ),
                    ),
                  ),
                ),
              SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 1),
                  end: Offset.zero,
                ).animate(curved),
                // the dimming fills the window, the sheet is as wide as a page
                child: PageColumn(fill: false, child: child),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// [curve], or none once the handle has moved the sheet.
class _SheetCurve extends Curve {
  const _SheetCurve(this.route, this.curve);
  final PageSheetRoute<dynamic> route;
  final Curve curve;

  @override
  double transformInternal(double t) => route._linear ? t : curve.transform(t);
}

/// The frame of a sheet page: its own top bar (the [title], any [trailing]
/// buttons, a close button) over [child], which fills the rest and scrolls.
/// Radius 28 at the top, the page colour, a handle.
class PageSheet extends StatelessWidget {
  const PageSheet({
    super.key,
    required this.title,
    required this.child,
    this.trailing = const [],
    this.fitTitle = false,
  });

  final String title;

  /// Whether a title too long for its line is drawn smaller, not cut off.
  final bool fitTitle;
  final Widget child;
  final List<Widget> trailing;

  Widget _title() => Text(title, maxLines: 1, overflow: TextOverflow.ellipsis);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, box) => _frame(context, c, box.maxHeight),
    );
  }

  Widget _frame(BuildContext context, ColorScheme c, double height) {
    return Material(
      color: c.surface,
      elevation: 16,
      shadowColor: c.shadow,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(radiusSheet)),
      ),
      clipBehavior: Clip.antiAlias,
      // a Scaffold of its own: a toast shown from a sheet appears on the sheet,
      // not behind it, and the sheet rises above the keyboard
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // the head every sheet has; this handle also drags it
                  SheetHeader(
                    handle: _Handle(sheetHeight: height),
                    title: fitTitle
                        ? FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: _title(),
                          )
                        : _title(),
                    trailing: trailing,
                  ),
                  Expanded(child: child),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The [SheetHandle] of a page sheet, in a target the width of the sheet and 44
/// high. Dragging it moves the sheet ([PageSheetRoute.dragUpdate]); where there
/// is no such route (the frame shown alone) it does nothing.
class _Handle extends StatelessWidget {
  const _Handle({required this.sheetHeight});

  /// The height of the sheet, what a drag is measured against.
  final double sheetHeight;

  @override
  Widget build(BuildContext context) {
    PageSheetRoute<dynamic>? route() {
      final r = ModalRoute.of(context);
      return r is PageSheetRoute ? r : null;
    }

    return GestureDetector(
      key: const ValueKey('sheet-handle'),
      behavior: HitTestBehavior.opaque,
      // a finger put down catches the sheet
      onVerticalDragDown: (_) => route()?.dragStart(),
      onVerticalDragUpdate: (d) => route()?.dragUpdate(d.delta.dy, sheetHeight),
      onVerticalDragEnd: (d) =>
          route()?.dragEnd(d.velocity.pixelsPerSecond.dy, sheetHeight),
      onVerticalDragCancel: () => route()?.dragEnd(0, sheetHeight),
      child: const SheetHandle(),
    );
  }
}
