import 'dart:math';

import 'package:flutter/material.dart';

/// The widest a page, a sheet or a dialog of the app gets: a phone is narrower
/// than this, so only a tablet, a phone on its side and a browser window have
/// room beside it.
const columnWidth = 480.0;

/// The one width of the app: [child] in the middle of the window, at most
/// [columnWidth] wide, with its bars, buttons and toasts. What it holds is told
/// that this is the width of the screen ([MediaQuery]), so a widget that asks
/// for it lays itself out in the column too.
///
/// Every [AppPageRoute] and [PageSheetRoute] puts its page in one, so a new
/// screen needs nothing of its own. A bottom sheet and a dialog get the same
/// width from the theme (see main.dart).
class PageColumn extends StatelessWidget {
  const PageColumn({super.key, this.fill = true, required this.child});

  /// Whether the room beside the column is in the page colour (a page), or left
  /// open to what is under it (a sheet).
  final bool fill;
  final Widget child;

  /// The width of the window round the column [context] is in, or of the screen
  /// when it is in none.
  static double windowWidthOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Window>()?.width ??
      MediaQuery.sizeOf(context).width;

  /// The room on each side of the column [context] is in, up to the edge of the
  /// window; none on a phone.
  static double marginOf(BuildContext context) =>
      max(0, windowWidthOf(context) - MediaQuery.sizeOf(context).width) / 2;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final width = min(media.size.width, columnWidth);
    final margin = (media.size.width - width) / 2;
    // a notch at the side takes from the margin before it takes from the column
    EdgeInsets inside(EdgeInsets e) => e.copyWith(
      left: max(0, e.left - margin),
      right: max(0, e.right - margin),
    );
    // (the same widgets at every width: a window made wider keeps the page's
    // state)
    final column = Align(
      child: SizedBox(
        width: width,
        height: double.infinity,
        child: _Window(
          width: windowWidthOf(context),
          child: MediaQuery(
            data: media.copyWith(
              size: Size(width, media.size.height),
              padding: inside(media.padding),
              viewPadding: inside(media.viewPadding),
              viewInsets: inside(media.viewInsets),
            ),
            child: child,
          ),
        ),
      ),
    );
    return fill
        ? ColoredBox(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: column,
          )
        : column;
  }
}

/// How wide the window is, for what is in a [PageColumn].
class _Window extends InheritedWidget {
  const _Window({required this.width, required super.child});
  final double width;

  @override
  bool updateShouldNotify(_Window old) => old.width != width;
}
