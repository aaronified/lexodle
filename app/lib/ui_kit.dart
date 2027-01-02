import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';

import 'motion.dart';

import 'app_log.dart';
import 'flick.dart';
import 'page_column.dart';
import 'settings_button.dart';
import 'sheet_language.dart';
import 'tonal.dart';
import 'ui.dart';
import 'l10n/tr.dart';

/// The pieces every screen is built from, so the four rules of the look (space
/// before containment, one edge language, a control rhythm, radius by role) live
/// in one place. Colours come from the theme: the scheme and [AppTones].

/// The height of the row of a page's header: the title (or the tabs), the small
/// info, the settings cog. It is the same on every page, so the cog never moves.
const headerRowHeight = 48.0;

/// The first row of a tab, under the [TopBar]: the title on the left, a small dim
/// [info] before the settings cog (the cog is left out with [settings] false),
/// and a back arrow when [back] is set. [pageMargin] from the sides,
/// [headerRowHeight] high, with no space of its own above: the page places it,
/// so that its text starts where the other tabs' first text does. [title]
/// replaces the text title with any widget (the tabs of the words page). A pushed page has an
/// [AppBar] instead.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    this.text,
    this.title,
    this.info,
    this.back = false,
    this.onBack,
    this.settings = true,
    this.actions = const [],
  }) : assert(text != null || title != null);

  final String? text;
  final Widget? title;
  final Widget? info;
  final bool back;
  final VoidCallback? onBack;
  final bool settings;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: pageMargin),
      child: SizedBox(
        height: headerRowHeight,
        child: Row(
          children: [
            if (back)
              Transform.translate(
                offset: const Offset(-12, 0),
                child: IconButton(
                  key: const ValueKey('header-back'),
                  tooltip: tr.homeBack,
                  icon: const Icon(Icons.arrow_back),
                  onPressed: onBack ?? () => Navigator.maybePop(context),
                ),
              ),
            Expanded(
              child:
                  title ??
                  Text(
                    text!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
            ),
            if (info != null) ...[const SizedBox(width: 8), info!],
            ...actions,
            if (settings) const SettingsButton(),
          ],
        ),
      ),
    );
  }
}

/// The title of a lesson or a drill in its [AppBar], as a game's header has it:
/// the language's [flag] (where the page is for one language), the graduation
/// hat that says this is learn, and the name.
class LearnTitle extends StatelessWidget {
  const LearnTitle(this.text, {super.key, this.flag, this.icon = 'school'});
  final String text;
  final String? flag;

  /// A Tabler name, the school cap unless the page has its own.
  final String icon;

  @override
  Widget build(BuildContext context) {
    final flag = this.flag;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (flag != null) ...[
          FlagBadge(flag, size: 16),
          const SizedBox(width: 8),
        ],
        TablerIcon(
          icon,
          size: headerIconSize,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: barTitleStyle,
          ),
        ),
      ],
    );
  }
}

/// The small dim text beside a title: a date, a language and length.
class HeaderInfo extends StatelessWidget {
  const HeaderInfo(this.text, {super.key, this.leading});
  final String text;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: 6)],
        Text(
          text,
          style: TextStyle(fontSize: captionSize, color: c.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// A label that opens a section: dim, small, with space above it. Sections are
/// told apart by this space and the label, not by a rule.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.first = false, this.top});
  final String text;

  /// The first label of a page has less space above it.
  final bool first;

  /// The space above, in place of the usual, where what is over the label
  /// already leaves some.
  final double? top;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final flat = FlatGroups.on(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(2, top ?? (first ? 12 : 28), 2, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: captionSize,
          letterSpacing: flat ? 2 : 1,
          color: c.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// A square tile with an icon in it: 40 (or 48 with [big]) at radius 10 on the
/// tone above the group, the icon in [color] (the accent by default).
class TonalTile extends StatelessWidget {
  const TonalTile(
    this.icon, {
    super.key,
    this.big = false,
    this.color,
    this.fill,
  });

  /// A Tabler icon name from assets/icons.
  final String icon;
  final bool big;
  final Color? color;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final size = big ? 48.0 : 40.0;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fill ?? tonesOf(context).s2,
        borderRadius: BorderRadius.circular(radiusElement),
      ),
      child: Center(
        child: TablerIcon(icon, size: big ? 26 : 22, color: color ?? c.primary),
      ),
    );
  }
}

/// One row of a [GroupedList]: an optional leading widget (a [TonalTile]), a
/// title and a line under it, and a trailing widget; with an [onTap] it shows a
/// chevron unless [chevron] is false.
class GroupRow {
  const GroupRow({
    this.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.chevron = true,
    this.crossAxisStart = false,
    this.below,
    this.selected = false,
  });

  /// The row is the choice in force: the green fill and its ink.
  final bool selected;

  final Key? key;
  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;

  /// Aligns the row to the top, for a row with several lines.
  final bool crossAxisStart;

  /// More content under the title and its line (a bar, dots).
  final Widget? below;
}

/// A group of rows on one tonal surface, told apart by 2 pixels of page colour,
/// not by lines: the outer corners are round (the container radius) and the
/// inner ones nearly square, so the corners stay concentric.
class GroupedList extends StatelessWidget {
  const GroupedList({super.key, required this.rows, this.bare = false});
  final List<GroupRow> rows;

  /// Inside a [FlatCard] of its own: no edge of its own, just the rows told
  /// apart by hairlines (only when the groups are flat).
  final bool bare;

  static const _inner = Radius.circular(4);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tones = tonesOf(context);
    if (FlatGroups.on(context) && bare) {
      return Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(height: 1, thickness: 1, color: c.outlineVariant),
            _flatRow(context, rows[i], c),
          ],
        ],
      );
    }
    if (FlatGroups.on(context)) {
      return FlatCard(
        children: [for (final r in rows) _flatRow(context, r, c)],
      );
    }
    const outer = Radius.circular(radiusContainer);
    final n = rows.length;
    return Column(
      children: [
        for (var i = 0; i < n; i++) ...[
          if (i > 0) const SizedBox(height: 2),
          _row(
            context,
            rows[i],
            BorderRadius.only(
              topLeft: i == 0 ? outer : _inner,
              topRight: i == 0 ? outer : _inner,
              bottomLeft: i == n - 1 ? outer : _inner,
              bottomRight: i == n - 1 ? outer : _inner,
            ),
            tones,
            c,
          ),
        ],
      ],
    );
  }

  /// A row of a [FlatCard]: no fill of its own, the card's hairlines tell the
  /// rows apart.
  Widget _flatRow(BuildContext context, GroupRow r, ColorScheme c) {
    final body = _body(r, c);
    return Material(
      key: r.key,
      color: r.selected ? c.secondaryContainer : Colors.transparent,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: r.selected ? c.onSecondaryContainer : null),
        child: r.onTap == null ? body : InkWell(onTap: r.onTap, child: body),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    GroupRow r,
    BorderRadius radius,
    AppTones tones,
    ColorScheme c,
  ) {
    final body = _body(r, c);
    return Material(
      key: r.key,
      color: r.selected ? c.secondaryContainer : tones.s1,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: r.selected ? c.onSecondaryContainer : null),
        child: r.onTap == null ? body : InkWell(onTap: r.onTap, child: body),
      ),
    );
  }

  Widget _body(GroupRow r, ColorScheme c) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          crossAxisAlignment: r.crossAxisStart
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            if (r.leading != null) ...[r.leading!, const SizedBox(width: 14)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  DefaultTextStyle.merge(
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                    child: r.title,
                  ),
                  if (r.subtitle != null)
                    DefaultTextStyle.merge(
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: r.selected
                            ? c.onSecondaryContainer.withValues(alpha: .8)
                            : c.onSurfaceVariant,
                      ),
                      child: r.subtitle!,
                    ),
                  if (r.below != null) r.below!,
                ],
              ),
            ),
            if (r.trailing != null) ...[
              const SizedBox(width: 8),
              DefaultTextStyle.merge(
                style: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
                child: r.trailing!,
              ),
            ],
            if (r.onTap != null && r.chevron) ...[
              const SizedBox(width: 6),
              Icon(Icons.chevron_right, size: 20, color: c.onSurfaceVariant),
            ],
          ],
        ),
      ),
    );
  }
}

/// A row of big numbers over small labels, on one tonal card: games, won,
/// streak, best.
class StatsStrip extends StatelessWidget {
  const StatsStrip(this.stats, {super.key, this.keyPrefix, this.ids});

  /// The key names, when the labels are translated (the labels otherwise).
  final List<String>? ids;

  /// Each: the number, its label, and a colour for the number (or null).
  final List<(String, String, Color?)> stats;

  /// When given, each number has the key '$keyPrefix-$label' (the tests find it).
  final String? keyPrefix;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final labelStyle = TextStyle(
      fontSize: captionSize,
      color: c.onSurfaceVariant,
    );
    Widget stat(int i) {
      final (number, label, color) = stats[i];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            number,
            key: keyPrefix == null
                ? null
                : ValueKey('$keyPrefix-${ids?[i] ?? label}'),
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              height: 1.2,
              color: color,
            ),
          ),
          Text(label, style: labelStyle),
        ],
      );
    }

    Widget row(int from, int count) => Row(
      // at normal size centred, as a strip with a two-line label always was
      crossAxisAlignment: largerText(context)
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        for (var i = from; i < from + count; i++)
          Expanded(child: i < stats.length ? stat(i) : const SizedBox.shrink()),
      ],
    );
    if (!largerText(context)) return row(0, stats.length);
    // at large text fewer go in a row, so no label breaks inside its word
    return LayoutBuilder(
      builder: (context, box) {
        var per = stats.length;
        final widest = [
          for (final (_, label, _) in stats)
            longestWordWidth(context, label, labelStyle),
        ].fold(0.0, (a, b) => a > b ? a : b);
        while (per > 1 && widest + 4 > box.maxWidth / per) {
          per = (per / 2).ceil();
        }
        return Column(
          children: [
            for (var i = 0; i < stats.length; i += per) ...[
              if (i > 0) const SizedBox(height: 10),
              row(i, per),
            ],
          ],
        );
      },
    );
  }
}

/// A card: one thing that is a group (a streak, some stats, a goal) on a tonal
/// fill at the container radius, with no edge.
class TonalCard extends StatelessWidget {
  const TonalCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? tonesOf(context).s1,
        borderRadius: BorderRadius.circular(radiusContainer),
      ),
      child: child,
    );
  }
}

/// One thing to choose in a [ChoiceSlider]: its [value], the [label] shown, and
/// an icon (a Tabler name, drawn in the accent) or any [leading] widget (a flag).
class ChoiceItem<T> {
  const ChoiceItem({
    required this.value,
    required this.label,
    this.icon,
    this.leading,
    this.sub,
    this.name,
    this.popupLeading,
    this.pill,
  });

  final T value;
  final String label;
  final String? icon;
  final Widget? leading;

  /// A dim line under the name in the popup list (a language's other name).
  final String? sub;

  /// The name in the popup when it is not the label (a language's own name
  /// where the slider shows its code).
  final String? name;

  /// What leads the row in the popup when it is not the slider's [leading]
  /// (a bigger flag).
  final Widget? popupLeading;

  /// The text in a [ChoiceSlider.pill] when it is not the label (a language's
  /// full name, lower case).
  final String? pill;
}

/// A tick box at the right of a row: filled green with a check when on.
class TickBox extends StatelessWidget {
  const TickBox(this.on, {super.key});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: on ? c.secondaryContainer : tonesOf(context).s3,
        borderRadius: BorderRadius.circular(radiusInner),
      ),
      child: on
          ? Icon(Icons.check, size: 18, color: c.onSecondaryContainer)
          : null,
    );
  }
}

/// A segmented track: the choices side by side, the chosen one in the green.
/// Each item: its label, whether it is chosen, its tap and its key.
class SegmentTrack extends StatelessWidget {
  const SegmentTrack({
    super.key,
    required this.items,
    this.sizes,
    this.wrap = false,
    this.dimmed = const {},
  });

  /// The segments drawn faint: they cannot be chosen now (a tap says why).
  final Set<int> dimmed;

  /// At large text, goes to two rows (or one choice a row) rather than shrink
  /// a label that does not fit its segment.
  final bool wrap;

  final List<(String, bool, VoidCallback, Key)> items;

  /// The size of each label, where they differ (the text sizes).
  final List<double>? sizes;

  Widget _segment(ColorScheme c, int i) {
    final item = items[i];
    return Semantics(
      selected: item.$2,
      button: true,
      child: InkWell(
        key: item.$4,
        borderRadius: BorderRadius.circular(radiusInner),
        onTap: item.$3,
        child: Container(
          height: 42,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: item.$2 ? c.secondaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(radiusInner),
          ),
          // (a long word in another language shrinks, not wraps)
          child: OneLine(
            item.$1,
            alignment: Alignment.center,
            style: TextStyle(
              fontSize: sizes?[i],
              fontWeight: item.$2 ? FontWeight.bold : null,
              color: item.$2
                  ? c.onSecondaryContainer
                  : c.onSurface.withValues(alpha: dimmed.contains(i) ? .38 : 1),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(ColorScheme c, int from, int count) => Row(
    spacing: 3,
    children: [
      for (var i = from; i < from + count; i++)
        Expanded(
          child: i < items.length ? _segment(c, i) : const SizedBox.shrink(),
        ),
    ],
  );

  Widget _rows(BuildContext context, ColorScheme c) {
    if (!wrap || !largerText(context)) return _row(c, 0, items.length);
    return LayoutBuilder(
      builder: (context, box) {
        const bold = TextStyle(fontWeight: FontWeight.bold);
        final widest = [
          for (final (i, item) in items.indexed)
            lineWidth(context, item.$1, bold.copyWith(fontSize: sizes?[i])),
        ].fold(0.0, (a, b) => a > b ? a : b);
        var per = items.length;
        while (per > 1 && widest + 6 > (box.maxWidth - 3 * (per - 1)) / per) {
          per = (per / 2).ceil();
        }
        return Column(
          spacing: 3,
          children: [
            for (var i = 0; i < items.length; i += per) _row(c, i, per),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(8),
        // the hard border of high contrast
        border: isHighContrast(c) ? Border.all(color: c.outlineVariant) : null,
      ),
      child: _rows(context, c),
    );
  }
}

/// The handle of a sheet: 36 by 4, 12 from the top, in a box 44 high.
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    width: double.infinity,
    child: Align(
      alignment: Alignment.topCenter,
      child: Container(
        margin: const EdgeInsets.only(top: 12),
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: tonesOf(context).s3,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    ),
  );
}

/// The head of every sheet, so their titles and close crosses stand at one
/// height: the handle, then the title row with any [trailing] buttons and the
/// cross.
class SheetHeader extends StatelessWidget {
  const SheetHeader({
    super.key,
    required this.title,
    this.handle = const SheetHandle(),
    this.trailing = const [],
    this.closeKey = const ValueKey('sheet-close'),
    this.onClose,
  });

  /// The title, in [sheetTitleStyle].
  final Widget title;

  /// The handle over the row (a page sheet's also drags it).
  final Widget handle;
  final List<Widget> trailing;
  final Key closeKey;

  /// What the cross does; pops the sheet when null.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      handle,
      Padding(
        padding: const EdgeInsets.fromLTRB(pageMargin, 0, 8, sheetTopGap),
        child: Row(
          children: [
            Expanded(
              child: DefaultTextStyle.merge(
                style: sheetTitleStyle,
                child: title,
              ),
            ),
            ...trailing,
            IconButton(
              key: closeKey,
              tooltip: tr.gameClose,
              icon: const Icon(Icons.close),
              onPressed: onClose ?? () => Navigator.maybePop(context),
            ),
          ],
        ),
      ),
    ],
  );
}

/// Opens a sheet that comes up from the foot of the screen: as high as its
/// content needs, and never under the status bar.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  sheetAnimationStyle: sheetMotion(context),
  builder: builder,
);

/// The frame of every sheet that picks something: a [SheetHeader], then [child]
/// scrolling under it. The sheet itself (radius 28) comes from the theme.
class SheetFrame extends StatelessWidget {
  const SheetFrame({
    super.key,
    required this.title,
    required this.child,
    this.note,
    this.header,
    this.closeKey = const ValueKey('sheet-close'),
  });
  final String title;

  /// The key of the close icon.
  final Key closeKey;
  final Widget child;

  /// A dim line under the title.
  final String? note;

  /// Stays in place above the [child] as it scrolls.
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title: Text(title), closeKey: closeKey),
          if (note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 8),
              child: Text(
                note!,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: c.onSurfaceVariant,
                ),
              ),
            ),
          if (header != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: pageMargin),
              child: header,
            ),
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                pageMargin,
                header == null ? 0 : sheetTopGap,
                pageMargin,
                16,
              ),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// The popup of a slider: its choices as one grouped list, the one on show in
/// green with a check. Returns the value tapped, or null when closed. [footer]
/// is one more row under the list in a group of its own (a way to edit the
/// choices).
Future<T?> showPickerSheet<T>(
  BuildContext context, {
  required String title,
  required List<ChoiceItem<T>> items,
  required T selected,
  GroupRow? footer,
  String keyPrefix = 'pick',
}) => showAppSheet<T>(
  context,
  builder: (sheet) {
    final c = Theme.of(sheet).colorScheme;
    return SheetFrame(
      title: title,
      closeKey: ValueKey('$keyPrefix-close'),
      child: Column(
        key: ValueKey('$keyPrefix-sheet'),
        children: [
          GroupedList(
            rows: [
              for (final it in items)
                GroupRow(
                  key: ValueKey('$keyPrefix-${it.value}'),
                  selected: it.value == selected,
                  leading: it.icon != null
                      ? TonalTile(it.icon!)
                      : (it.popupLeading ?? it.leading) == null
                      ? null
                      : LeadTile((it.popupLeading ?? it.leading)!),
                  title: Text(it.name ?? it.label),
                  subtitle: it.sub == null || it.sub!.isEmpty
                      ? null
                      : Text(it.sub!),
                  trailing: it.value == selected
                      ? Icon(
                          Icons.check,
                          size: 22,
                          color: c.onSecondaryContainer,
                        )
                      : null,
                  chevron: false,
                  onTap: () => Navigator.pop(sheet, it.value),
                ),
            ],
          ),
          if (footer != null) ...[
            const SizedBox(height: 12),
            GroupedList(
              rows: [
                GroupRow(
                  key: footer.key,
                  leading: footer.leading,
                  title: footer.title,
                  subtitle: footer.subtitle,
                  // the popup closes, then the footer's own sheet opens
                  onTap: () {
                    Navigator.pop(sheet);
                    footer.onTap?.call();
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  },
);

/// A 40 pixel tonal tile around a widget (a flag), as [TonalTile] is around an
/// icon.
class LeadTile extends StatelessWidget {
  const LeadTile(this.child, {super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: tonesOf(context).s2,
      borderRadius: BorderRadius.circular(radiusElement),
    ),
    child: Center(child: child),
  );
}

/// The one control for choosing one of several things (a mode, a language, a
/// medal): an arrow either side, the name with its icon between them, dots under
/// it, and a swipe. It wraps round at both ends: next on the last choice goes
/// to the first, and previous on the first to the last. With one choice there
/// are no arrows, only the name, centred. [id] names
/// the keys: the slider itself, and `$id-prev`, `$id-next` and `$id-dots`.
class ChoiceSlider<T> extends StatefulWidget {
  const ChoiceSlider({
    super.key,
    required this.id,
    required this.items,
    required this.selected,
    required this.onChanged,
    this.compact = false,
    this.dots = true,
    this.onTapName,
    this.title,
    this.footer,
    this.caption,
    this.float = false,
    this.pill = false,
  });

  /// A small line under every name in the bar (what the slider is for).
  final String? caption;

  /// Whether the bar floats: a soft shadow under it.
  final bool float;

  /// The slider as a small round pill for the top bar: 48 high, fully round, the
  /// full name of the choice, floating on the top bar's shadows. It is as wide
  /// as its parent makes it ([pillWidth] in a [TopBar]).
  final bool pill;

  /// Called when the name in the middle is tapped; without it a tap opens the
  /// popup list of the choices.
  final VoidCallback? onTapName;

  /// The title of that popup ('choose' without one), and an extra row under
  /// its list.
  final String? title;
  final GroupRow? footer;

  final String id;
  final List<ChoiceItem<T>> items;
  final T selected;
  final ValueChanged<T> onChanged;

  /// 48 high at the element radius, for a row beside another control.
  final bool compact;

  /// Whether the dots show under the slider.
  final bool dots;

  @override
  State<ChoiceSlider<T>> createState() => _ChoiceSliderState<T>();
}

/// The slider follows the finger: the name moves with the drag and the next
/// one comes in from the side; on release it settles on the next choice when
/// the drag went far or fast enough, and otherwise slides back. It wraps round
/// at both ends; with one choice the drag is resisted.
class _ChoiceSliderState<T> extends State<ChoiceSlider<T>>
    with SingleTickerProviderStateMixin {
  static const _time = Duration(milliseconds: 180);
  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: _time,
  );

  /// The choice on show while it is not the selected one: during a glide, and
  /// after a finger caught it, until it is reported.
  int? _held;
  int _origin = 0;
  bool _gliding = false, _caught = false;
  double _dx = 0;
  double _width = 0;
  Animation<double>? _tween;

  @override
  void initState() {
    super.initState();
    _settle.addListener(() {
      final t = _tween;
      if (t == null) return;
      setState(() {
        if (!_gliding) {
          _dx = t.value;
          return;
        }
        // the choice nearest to where the glide is, and how far off it is
        final k = t.value.round();
        _held = (_origin + k) % widget.items.length;
        _dx = (k - t.value) * (_width <= 0 ? 200.0 : _width);
      });
    });
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  int get _at {
    final held = _held;
    if (held != null && held < widget.items.length) return held;
    final i = widget.items.indexWhere((x) => x.value == widget.selected);
    return i < 0 ? 0 : i;
  }

  /// Whether there is another choice to go to: every way round, unless there
  /// is only one.
  bool get _moves => widget.items.length > 1;

  /// The index [by] steps from the choice, wrapping round at both ends.
  int _step(int by) {
    final n = widget.items.length;
    return n == 0 ? 0 : (_at + by) % n;
  }

  void _go(int by) {
    if (!_moves) return;
    final to = _step(by);
    if (_held != null) {
      _settle.stop();
      setState(() {
        _held = null;
        _caught = false;
        _dx = 0;
      });
    }
    widget.onChanged(widget.items[to].value);
  }

  /// Draws the new choice at rest and reports the one it landed on.
  void _land(int to) {
    if (!mounted) return;
    _tween = null;
    _gliding = false;
    // the choice is made when the name has come to rest; the new name is
    // drawn at 0 where the one that slid in stopped, so nothing jumps
    final moved =
        to < widget.items.length && widget.items[to].value != widget.selected;
    setState(() {
      _held = null;
      _dx = 0;
    });
    if (!moved) return;
    try {
      widget.onChanged(widget.items[to].value);
    } catch (e) {
      appLog.w('slider', 'choice failed ${e.runtimeType}');
    }
  }

  /// Slides the name from where it is to [target], then lands on [to].
  void _slide(double target, int to) {
    _tween = Tween<double>(
      begin: _dx,
      end: target,
    ).animate(CurvedAnimation(parent: _settle, curve: Curves.easeOut));
    _settle.duration = _time;
    _settle.forward(from: 0).whenComplete(() => _land(to));
  }

  /// A hard flick: on over [steps] choices in direction [dir].
  void _glide(int dir, int steps, double w, double velocity) {
    final n = widget.items.length;
    _origin = _at;
    final to = (_origin + dir * steps) % n;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return _land(to);
    final from = -_dx / w;
    final path = Tween<double>(begin: from, end: (dir * steps).toDouble());
    _tween = path
        .chain(CurveTween(curve: Curves.easeOutCubic))
        .animate(_settle);
    _gliding = true;
    _settle.duration = glideTime((dir * steps - from) * w, velocity, _time);
    _settle.forward(from: 0).whenComplete(() => _land(to));
  }

  /// A finger put down stops a glide on the nearest choice.
  void _catch(PointerDownEvent _) {
    if (!_gliding) return;
    _settle.stop();
    _tween = null;
    _gliding = false;
    _caught = true;
  }

  /// A finger that caught a glide and left without dragging settles it.
  void _lift(PointerEvent _) {
    if (!_caught) return;
    scheduleMicrotask(() {
      if (!mounted || !_caught) return;
      _caught = false;
      _slide(0, _at);
    });
  }

  void _start(DragStartDetails d) {
    _settle.stop();
    _tween = null;
  }

  void _update(DragUpdateDetails d) {
    _caught = false;
    // one choice resists: the name follows only a third of the way
    final delta = d.delta.dx;
    final blocked = !_moves;
    setState(() {
      _dx += blocked ? delta / 3 : delta;
      final w = _width <= 0 ? 200.0 : _width;
      _dx = _dx.clamp(-w, w);
    });
  }

  void _end(DragEndDetails d) {
    // caught and let go without dragging: the nearest choice
    if (_caught) {
      _caught = false;
      return _slide(0, _at);
    }
    final w = _width <= 0 ? 200.0 : _width;
    final v = d.primaryVelocity ?? 0;
    var by = 0;
    if (_dx.abs() > w * 0.3 || v.abs() > 300) {
      // the direction of the drag, or of the flick when it goes the other way
      final dir = v.abs() > 300 ? (v < 0 ? 1 : -1) : (_dx < 0 ? 1 : -1);
      if (_moves) by = dir;
    }
    if (by != 0 && v.abs() > 300) {
      final steps = flickSteps(v, widget.items.length - 1);
      if (steps > 1) return _glide(by, steps, w, v);
    }
    _slide(by == 0 ? 0.0 : -by * w, _step(by));
  }

  Future<void> _openPicker() async {
    // the tap that caught a glide opens nothing
    if (_caught) return;
    try {
      final items = widget.items;
      if (items.length < 2 && widget.footer == null) return;
      final picked = await showPickerSheet<T>(
        context,
        title: widget.title ?? tr.homeChoose,
        items: items,
        selected: widget.selected,
        footer: widget.footer,
      );
      if (picked != null && picked != widget.selected) {
        widget.onChanged(picked);
      }
    } catch (e) {
      appLog.w('slider', 'popup failed ${e.runtimeType}');
    }
  }

  Widget _name(ChoiceItem<T> item, ColorScheme c, {bool tap = false}) {
    final row = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (item.icon != null) ...[
          TablerIcon(item.icon!, size: 22, color: c.primary),
          const SizedBox(width: 8),
        ] else if (item.leading != null) ...[
          item.leading!,
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            widget.pill ? (item.pill ?? item.label) : item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: widget.pill ? 15 : 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
    final cap = widget.caption;
    Widget shown = cap == null
        ? row
        : Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              row,
              Text(
                cap,
                maxLines: 1,
                style: TextStyle(
                  fontSize: captionSize,
                  color: c.onSurfaceVariant,
                ),
              ),
            ],
          );
    // the pill is 48 high in the top bar: its two lines stop growing there
    if (widget.pill && cap != null) {
      shown = MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: shown,
      );
    }
    if (!tap) return shown;
    return InkWell(
      key: ValueKey('${widget.id}-name'),
      borderRadius: BorderRadius.circular(radiusElement),
      onTap: widget.onTapName ?? _openPicker,
      child: shown,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tones = tonesOf(context);
    final items = widget.items;
    final id = widget.id;
    if (items.isEmpty) return const SizedBox.shrink();
    final at = _at;
    final item = items[at];
    // the compact bar is 48 at the normal text size and grows with the text
    final scaled = 48 * MediaQuery.textScalerOf(context).scale(10) / 10;
    final compactH = scaled > 48 ? scaled : 48.0;
    final barH = widget.pill ? 48.0 : (widget.compact ? compactH : 52.0);
    final arrowH = widget.pill ? 48.0 : (widget.compact ? compactH : 48.0);
    Widget arrow(Key key, IconData icon, String label, int by) {
      // (no tooltip: a phone has no hover, and a long press is hidden)
      return Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        // 48 by 48 to touch, in the pill as in the bar
        child: SizedBox(
          width: 48,
          height: arrowH,
          child: IconButton(
            key: key,
            padding: EdgeInsets.zero,
            icon: Icon(icon, size: 22),
            color: c.onSurface,
            onPressed: () => _go(by),
          ),
        ),
      );
    }

    final bar = Container(
      key: ValueKey(id),
      height: barH,
      padding: EdgeInsets.symmetric(horizontal: widget.pill ? 2 : 4),
      decoration: BoxDecoration(
        color: tones.s1,
        borderRadius: BorderRadius.circular(
          widget.pill ? 24 : (widget.compact ? radiusElement : radiusContainer),
        ),
        boxShadow: widget.pill
            ? topBarShadow(context)
            : (widget.float ? stripShadow(context) : null),
      ),
      child: Row(
        children: [
          // one choice: no arrows, the name centred in the same width
          if (items.length > 1)
            arrow(
              ValueKey('$id-prev'),
              Icons.chevron_left,
              tr.sharedPrevious,
              -1,
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                _width = box.maxWidth;
                final w = box.maxWidth;
                return ClipRect(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (_dx > 0 && _moves)
                        Transform.translate(
                          offset: Offset(_dx - w, 0),
                          child: SizedBox(
                            width: w,
                            child: _name(items[_step(-1)], c),
                          ),
                        ),
                      if (_dx < 0 && _moves)
                        Transform.translate(
                          offset: Offset(_dx + w, 0),
                          child: SizedBox(
                            width: w,
                            child: _name(items[_step(1)], c),
                          ),
                        ),
                      Transform.translate(
                        offset: Offset(_dx, 0),
                        child: SizedBox(
                          width: w,
                          height: double.infinity,
                          child: _name(item, c, tap: true),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          if (items.length > 1)
            arrow(ValueKey('$id-next'), Icons.chevron_right, tr.sharedNext, 1),
        ],
      ),
    );

    final slider = Semantics(
      container: true,
      label: tr.homeChoose,
      value: item.label,
      increasedValue: _moves ? items[_step(1)].label : null,
      decreasedValue: _moves ? items[_step(-1)].label : null,
      onIncrease: _moves ? () => _go(1) : null,
      onDecrease: _moves ? () => _go(-1) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        // the name follows the finger from where it touched down, not from
        // where the drag was told apart from a tap
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: _start,
        onHorizontalDragUpdate: _update,
        onHorizontalDragEnd: _end,
        onHorizontalDragCancel: () {
          // (a catching tap cancels the drag before it is a tap: leave it caught)
          if (!_caught && _dx != 0) _end(DragEndDetails());
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            bar,
            if (widget.dots && items.length > 1) ...[
              const SizedBox(height: 8),
              // the dots only show where the choice is; a screen reader has
              // the slider's own value
              ExcludeSemantics(
                child: Row(
                  key: ValueKey('$id-dots'),
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == at ? c.onSurface : tones.s3,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return Listener(
      onPointerDown: _catch,
      onPointerUp: _lift,
      onPointerCancel: _lift,
      child: slider,
    );
  }
}

/// The soft shadow of a control that floats over the page: dark and wide on a
/// dark page, lighter on a light one.
List<BoxShadow> floatShadow(BuildContext context) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  return [
    BoxShadow(
      color: theme.colorScheme.shadow.withValues(alpha: dark ? .55 : .16),
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
  ];
}

/// The shadows of the free play strip: a darker one above, a soft one, and a
/// long one below in the page colour so the dots under it read over the list.
List<BoxShadow> stripShadow(BuildContext context) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final c = theme.colorScheme;
  return [
    BoxShadow(
      color: c.shadow.withValues(alpha: dark ? .75 : .24),
      blurRadius: 24,
      spreadRadius: -6,
      offset: const Offset(0, -12),
    ),
    BoxShadow(
      color: c.shadow.withValues(alpha: dark ? .55 : .16),
      blurRadius: 16,
      offset: const Offset(0, 4),
    ),
    BoxShadow(
      color: c.surface.withValues(alpha: .92),
      blurRadius: 26,
      spreadRadius: 8,
      offset: const Offset(0, 34),
    ),
  ];
}

/// The shadows of the top bar's pill and cog: a small soft one and a short one
/// below in the page colour, lighter than the strip's.
List<BoxShadow> topBarShadow(BuildContext context) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final c = theme.colorScheme;
  return [
    BoxShadow(
      color: c.shadow.withValues(alpha: (dark ? .55 : .16) * .55),
      blurRadius: 8,
      offset: const Offset(0, 2),
    ),
    BoxShadow(
      color: c.surface.withValues(alpha: .7),
      blurRadius: 12,
      spreadRadius: -2,
      offset: const Offset(0, 10),
    ),
  ];
}

/// The width of the language pill: the full name of the longest language the
/// app has (Nederlands, 10 characters) with its flag and both arrows, each
/// 48 wide to touch.
const pillWidth = 228.0;

/// What a page's list leaves clear at the top for the [TopBar] it scrolls under:
/// 16 above the row, 48 for the row, 8 below.
const topBarInset = 72.0;

/// The top bar of the tab screens and the sheets: no background. The [slider]
/// (a [ChoiceSlider] pill, [pillWidth] wide) on the left and, at the right, the
/// [trailing] widgets and the settings cog float on shadows; a strong shadow
/// from the very top of the screen darkens what scrolls under them. The page
/// puts it over its list with [UnderTopBar].
class TopBar extends StatelessWidget {
  const TopBar({
    super.key,
    required this.slider,
    this.trailing = const [],
    this.settings = true,
  });

  final Widget slider;
  final List<Widget> trailing;
  final bool settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final edge = theme.colorScheme.shadow.withValues(alpha: dark ? .88 : .34);
    return SizedBox(
      height: topBarInset - 8,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // the strong shadow at the top edge of the screen, from side to side
          // of the window
          Positioned(
            left: -PageColumn.marginOf(context),
            right: -PageColumn.marginOf(context),
            top: 0,
            height: 110,
            child: IgnorePointer(
              child: DecoratedBox(
                key: const ValueKey('top-edge-shadow'),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      edge,
                      edge.withValues(alpha: edge.a * .45),
                      Colors.transparent,
                    ],
                    stops: const [0, .45, 1],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(
              children: [
                SizedBox(
                  width: pillWidth,
                  // a history, achievements or playstyle sheet takes the pill
                  // over as its language choice, with an all stop
                  child: ListenableBuilder(
                    listenable: sheetLanguage,
                    builder: (context, _) => sheetLanguage.active
                        ? const SheetLanguagePill()
                        : slider,
                  ),
                ),
                const Spacer(),
                ...trailing,
                if (settings) const SettingsButton(floating: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// [child] filling the page with [bar] floating over its top: the child's list
/// starts [topBarInset] down and scrolls under the bar.
class UnderTopBar extends StatelessWidget {
  const UnderTopBar({super.key, required this.bar, required this.child});
  final Widget bar;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: child),
      Positioned(left: 0, right: 0, top: 0, child: bar),
    ],
  );
}

/// The bar at the foot of the shell: flat, on the page colour, a hairline above
/// it; the tab on show is bold with a 2 pixel line in the accent on the hairline.
/// [icons] gives each tab its outlined and its filled icon.
class FlatTabBar extends StatelessWidget {
  const FlatTabBar({
    super.key,
    required this.ids,
    this.labels,
    required this.icons,
    required this.selected,
    required this.onSelect,
  });

  final List<String> ids;

  /// What each tab says, when not its id (the interface language).
  final List<String>? labels;
  final Map<String, (IconData, IconData)> icons;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    // frosted glass: the page scrolls under it (the shell extends the body)
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.surface.withValues(alpha: .58),
            border: Border(top: BorderSide(color: c.outlineVariant)),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 62,
              child: Row(
                children: [
                  for (var i = 0; i < ids.length; i++)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: i == selected,
                        label: labels?[i] ?? ids[i],
                        excludeSemantics: true,
                        child: InkWell(
                          key: ValueKey('tab-${ids[i]}-button'),
                          onTap: () => onSelect(i),
                          child: Stack(
                            alignment: Alignment.topCenter,
                            children: [
                              if (i == selected)
                                Positioned(
                                  top: -1,
                                  left: 14,
                                  right: 14,
                                  child: Container(
                                    height: 2,
                                    decoration: BoxDecoration(
                                      color: c.primary,
                                      borderRadius: BorderRadius.circular(1),
                                    ),
                                  ),
                                ),
                              Padding(
                                padding: const EdgeInsets.only(top: 9),
                                child: Column(
                                  children: [
                                    Icon(
                                      i == selected
                                          ? icons[ids[i]]!.$2
                                          : icons[ids[i]]!.$1,
                                      size: 24,
                                      color: i == selected
                                          ? c.onSurface
                                          : c.onSurfaceVariant,
                                    ),
                                    const SizedBox(height: 2),
                                    // a long word shrinks to its tab
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        labels?[i] ?? ids[i],
                                        style: TextStyle(
                                          fontSize: captionSize,
                                          letterSpacing: .5,
                                          fontWeight: i == selected
                                              ? FontWeight.w700
                                              : null,
                                          color: i == selected
                                              ? c.onSurface
                                              : c.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What floats over the foot of the boards of a game, above the keyboard: the
/// hints bought ([picks]), the [status] (the tries left, plain flat text, with
/// no glow: only a tight halo in the page colour) and under it the [pills] (the timer and the hint pill, each with its
/// own float shadow), in a field with no background of its own: only a fade of
/// the page colour so the text reads over the tiles behind it. The boards run
/// on under it, so they need [BoardFloat.room] below their last row.
class BoardFloat extends StatefulWidget {
  const BoardFloat({
    super.key,
    required this.status,
    required this.pills,
    this.picks,
    this.onHeight,
  });
  final Widget status;
  final Widget pills;
  final Widget? picks;

  /// Called with the height of the float whenever it changes (a hint bought
  /// makes it taller): the page leaves that much room under its boards, so
  /// nothing of the boards is ever hidden behind it.
  final ValueChanged<double>? onHeight;

  /// The room the boards leave under their last row until the float has been
  /// measured.
  static const room = 112.0;

  /// How far under the top of the float its words start: above them it only
  /// fades the page out.
  static const fade = 30.0;

  @override
  State<BoardFloat> createState() => _BoardFloatState();
}

class _BoardFloatState extends State<BoardFloat> {
  final _key = GlobalKey();
  double? _last;

  @override
  Widget build(BuildContext context) {
    // report the height after the frame, once it is known
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final h =
          (_key.currentContext?.findRenderObject() as RenderBox?)?.size.height;
      if (h != null && h != _last) {
        _last = h;
        widget.onHeight?.call(h);
      }
    });
    final c = Theme.of(context).colorScheme;
    // a tight halo in the page colour: it reads over the tiles behind it, and
    // shows no blurry glow on the flat page
    final shadows = [Shadow(color: c.surface, blurRadius: 3)];
    return DecoratedBox(
      key: _key,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            c.surface.withValues(alpha: 0),
            c.surface.withValues(alpha: .7),
            c.surface.withValues(alpha: .94),
          ],
          stops: const [0, .3, .62],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: BoardFloat.fade),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.picks != null) widget.picks!,
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 28),
              child: Center(
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: c.onSurface, shadows: shadows),
                  child: widget.status,
                ),
              ),
            ),
            const SizedBox(height: 6),
            // a toast sits above the pills, never over them or the keys
            ToastAnchor(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: widget.pills,
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

/// Settings draws its groups flat: one hairline card per group, rows told apart
/// by hairlines, no fills. Any [GroupedList] or [SectionLabel] below it follows.
class FlatGroups extends InheritedWidget {
  const FlatGroups({super.key, required super.child});

  /// Whether the groups below are drawn flat.
  static bool on(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FlatGroups>() != null;

  @override
  bool updateShouldNotify(FlatGroups old) => false;
}

/// A line of text that never takes a second one: too long for its room (a long
/// translation, large text), it is drawn smaller.
class OneLine extends StatelessWidget {
  const OneLine(
    this.text, {
    super.key,
    this.style,
    this.alignment = Alignment.centerLeft,
  });
  final String text;
  final TextStyle? style;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: alignment,
    child: Text(text, style: style, maxLines: 1, softWrap: false),
  );
}

/// A hairline card (radius 6) of [children], with a hairline between them.
class FlatCard extends StatelessWidget {
  const FlatCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final line = BorderSide(color: c.outlineVariant);
    return Container(
      decoration: BoxDecoration(
        color: tonesOf(context).s1,
        border: Border.fromBorderSide(line),
        borderRadius: BorderRadius.circular(radiusFlat),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(height: 1, thickness: 1, color: c.outlineVariant),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// The height of a [DotSlider]'s track row.
const dotSliderRowHeight = 28.0;

/// A number setting on a line: the title at the left, the chosen label (bold)
/// and its hint at the right, and under them a hairline track with a dot for
/// every stop. The track and the dots up to the chosen stop are the accent, and
/// a flat accent thumb, ringed by the colour it sits on, marks the chosen one. A
/// tap or a drag on the track picks the nearest stop. Greyed and still when not
/// [enabled]: a tap anywhere then calls [onDisabledTap]. The track row is keyed
/// `slider-$title`, each dot `slider-$title-dot-$i`, the thumb
/// `slider-$title-thumb`.
class DotSlider<T> extends StatelessWidget {
  const DotSlider({
    super.key,
    required this.title,
    this.id,
    required this.items,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
    this.onDisabledTap,
  });

  final String title;

  /// The key name, when the title is translated (the title otherwise).
  final String? id;

  /// Each stop: its value, its label and a hint (empty for none).
  final List<(T, String, String)> items;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool enabled;
  final VoidCallback? onDisabledTap;

  /// How far the first and the last stop sit in from the sides.
  static const inset = 14.0;
  static const dotSize = 6.0;
  static const thumbSize = 14.0;

  int get _index {
    final i = items.indexWhere((e) => e.$1 == selected);
    return i < 0 ? 0 : i;
  }

  void _pick(int i) {
    try {
      final k = i.clamp(0, items.length - 1);
      final value = items[k].$1;
      if (value != selected) onChanged(value);
    } catch (e) {
      appLog.w('dot-slider', 'could not change the value: ${e.runtimeType}');
    }
  }

  void _at(double dx, double width) {
    if (items.length < 2) return;
    final track = width - 2 * inset;
    if (track <= 0) return;
    final t = ((dx - inset) / track).clamp(0.0, 1.0);
    _pick((t * (items.length - 1)).round());
  }

  void _tapDisabled() {
    try {
      onDisabledTap?.call();
    } catch (e) {
      appLog.w('dot-slider', 'could not tap while off: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tones = tonesOf(context);
    if (items.isEmpty) return const SizedBox.shrink();
    final idx = _index;
    final it = items[idx];
    final last = items.length - 1;
    // off, the words take a solid grey that still reads (#307); only the
    // track fades
    final off = enabled ? null : disabledArrowColor(c);
    final dim = off ?? c.onSurface.withValues(alpha: dimAlpha);
    // the thumb's ring is the colour of what it sits on: the page, or a
    // dialog's or a sheet's own surface
    final under = context.findAncestorWidgetOfExactType<Material>()?.color;
    final ring = under == null || under.a == 0 ? c.surface : under;
    final track = LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth.isFinite ? box.maxWidth : 200.0;
        final w = (width - 2 * inset).clamp(0.0, double.infinity);
        double xOf(int k) => inset + (last == 0 ? 0 : w * k / last);
        final x = xOf(idx);
        const mid = dotSliderRowHeight / 2;
        return GestureDetector(
          key: ValueKey('slider-${id ?? title}'),
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (d) => _at(d.localPosition.dx, width) : null,
          onHorizontalDragStart: enabled
              ? (d) => _at(d.localPosition.dx, width)
              : null,
          onHorizontalDragUpdate: enabled
              ? (d) => _at(d.localPosition.dx, width)
              : null,
          child: SizedBox(
            width: width,
            height: dotSliderRowHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // the hairline track
                Positioned(
                  left: inset,
                  width: w,
                  top: mid - .5,
                  height: 1,
                  child: ColoredBox(color: tones.line),
                ),
                // the chosen part
                Positioned(
                  left: inset,
                  width: x - inset,
                  top: mid - 1,
                  height: 2,
                  child: ColoredBox(color: c.primary),
                ),
                for (var k = 0; k <= last; k++)
                  Positioned(
                    left: xOf(k) - dotSize / 2,
                    top: mid - dotSize / 2,
                    width: dotSize,
                    height: dotSize,
                    child: DecoratedBox(
                      key: ValueKey('slider-${id ?? title}-dot-$k'),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: k <= idx ? c.primary : tones.line,
                      ),
                    ),
                  ),
                // a flat thumb with no halo, ringed by its surface so the dots
                // beside it stand apart
                Positioned(
                  left: x - thumbSize / 2,
                  top: mid - thumbSize / 2,
                  width: thumbSize,
                  height: thumbSize,
                  child: DecoratedBox(
                    key: ValueKey('slider-${id ?? title}-thumb'),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.primary,
                      boxShadow: [BoxShadow(color: ring, spreadRadius: 3)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            // the title gives way first on a narrow line, so the value
            // and its hint always show whole
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: captionSize,
                  letterSpacing: 1.5,
                  color: dim,
                ),
              ),
            ),
            Text(
              it.$2,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: off,
              ),
            ),
            if (it.$3.isNotEmpty) ...[
              const SizedBox(width: 6),
              Text(
                it.$3,
                style: TextStyle(fontSize: captionSize, color: dim),
              ),
            ],
          ],
        ),
        ExcludeSemantics(
          child: Opacity(opacity: enabled ? 1 : .35, child: track),
        ),
      ],
    );
    final live = enabled && last > 0;
    final labelled = Semantics(
      container: true,
      slider: true,
      enabled: enabled,
      label: title,
      value: it.$2,
      increasedValue: items[(idx + 1).clamp(0, last)].$2,
      decreasedValue: items[(idx - 1).clamp(0, last)].$2,
      onIncrease: live && idx < last ? () => _pick(idx + 1) : null,
      onDecrease: live && idx > 0 ? () => _pick(idx - 1) : null,
      child: body,
    );
    if (enabled) return labelled;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tapDisabled,
      child: AbsorbPointer(child: labelled),
    );
  }
}
