import 'dart:math';

import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderSliver;

import 'about_story.dart';
import 'app_log.dart';
import 'motion.dart';

import 'page_sheet.dart';
import 'routes.dart';

import 'ui.dart';
import 'l10n/tr.dart';

/// One package (or bundled thing) and the licence texts that name it.
class PackageLicence {
  const PackageLicence(this.name, this.texts);
  final String name;
  final List<String> texts;

  /// The letter it is filed under: its first letter, upper case, or `#` for
  /// a name that does not start with one.
  String get initial {
    if (name.isEmpty) return '#';
    final c = name[0].toUpperCase();
    return RegExp(r'[A-Z]').hasMatch(c) ? c : '#';
  }
}

/// Every licence the app knows (Flutter's own, the packages', and what
/// registerLicences adds), by the thing it names, sorted by name.
Future<List<PackageLicence>> loadLicences() async {
  final byName = <String, List<String>>{};
  await for (final e in LicenseRegistry.licenses) {
    final text = [for (final p in e.paragraphs) p.text].join('\n\n');
    for (final name in e.packages) {
      (byName[name] ??= []).add(text);
    }
  }
  final out = [for (final e in byName.entries) PackageLicence(e.key, e.value)]
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return out;
}

/// About the app and its licences: one scroll under the title bar. What the app
/// is comes first ([AboutStory]); then the packages in alphabetical order with a
/// letter heading each, under a search box that stays at the top once reached,
/// with a strip of letters down the right edge to jump by (touch it and slide,
/// as in a contacts list).
class LicencesPage extends StatefulWidget {
  const LicencesPage({super.key, this.load, this.open});

  /// How the licences are read (tests give their own).
  final Future<List<PackageLicence>> Function()? load;

  /// How a link is opened (tests give their own).
  final Future<bool> Function(Uri uri)? open;

  @override
  State<LicencesPage> createState() => _LicencesPageState();
}

class _LicencesPageState extends State<LicencesPage> {
  static const _tileH = 56.0, _headH = 34.0, _endH = 24.0;

  final _scroll = ScrollController();
  final _search = TextEditingController();

  /// The sliver just before the search box, and the search box with the count:
  /// where the list starts and how much of the top the box takes.
  final _markKey = GlobalKey();
  final _headKey = GlobalKey();

  /// [_listStart] and [_headHeight] as last measured, for the build to use.
  double? _start, _head;

  List<PackageLicence>? _all;
  String _query = '';
  String? _bubble; // the letter shown while the strip is touched

  @override
  void initState() {
    super.initState();
    _read();
    _measureLater();
  }

  Future<void> _read() async {
    var read = const <PackageLicence>[];
    try {
      read = await (widget.load ?? loadLicences)();
    } catch (e) {
      appLog.w('about', 'could not read the licences: ${e.runtimeType}');
    }
    if (mounted) setState(() => _all = read);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  List<PackageLicence> get _shown {
    final all = _all ?? const [];
    final q = _query.trim().toLowerCase();
    return q.isEmpty
        ? all
        : [
            for (final p in all)
              if (p.name.toLowerCase().contains(q)) p,
          ];
  }

  /// The rows of the list: a heading for each letter, then its packages.
  List<Object> _rows(List<PackageLicence> shown) {
    final rows = <Object>[];
    String? last;
    for (final p in shown) {
      if (p.initial != last) {
        last = p.initial;
        rows.add(last);
      }
      rows.add(p);
    }
    return rows;
  }

  static double _heightOf(Object row) => row is String ? _headH : _tileH;

  /// How far [letter]'s heading is below the top of the list.
  double _offsetOf(List<Object> rows, String letter) {
    var y = 0.0;
    for (final r in rows) {
      if (r == letter) break;
      y += _heightOf(r);
    }
    return y;
  }

  /// The scroll offset at which the search box reaches the top, and the list
  /// starts right under it; null before the page is laid out.
  double? get _listStart {
    try {
      final o = _markKey.currentContext?.findRenderObject();
      return o is RenderSliver ? o.constraints.precedingScrollExtent : null;
    } catch (e) {
      appLog.w('about', 'could not find the list: ${e.runtimeType}');
      return null;
    }
  }

  /// The height of the search box with the count.
  double? get _headHeight {
    try {
      final o = _headKey.currentContext?.findRenderObject();
      return o is RenderBox && o.hasSize ? o.size.height : null;
    } catch (e) {
      appLog.w('about', 'could not measure the search: ${e.runtimeType}');
      return null;
    }
  }

  /// Measures after the frame (a box cannot be measured while the page is
  /// being laid out) and builds again if something moved.
  void _measureLater() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final start = _listStart, head = _headHeight;
      if (start == _start && head == _head) return;
      setState(() {
        _start = start;
        _head = head;
      });
    });
  }

  void _scrollTo(double offset) {
    if (!_scroll.hasClients) return;
    _scroll.jumpTo(min(offset, _scroll.position.maxScrollExtent));
  }

  void _jump(List<Object> rows, String letter) {
    final start = _listStart;
    if (start != null) _scrollTo(start + _offsetOf(rows, letter));
  }

  /// A new search shows its results from the top, under the search box.
  void _find(String query) {
    setState(() => _query = query);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final start = _listStart;
      if (mounted && start != null) _scrollTo(start);
    });
  }

  /// The content has changed height (the list arrived, the learn card shows
  /// another mode, the text size changed): the strip is placed again.
  bool _onMetrics(ScrollMetricsNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) _measureLater();
    return false;
  }

  Widget _searchBox(ColorScheme c, TextStyle dim, int shown) => ColoredBox(
    key: _headKey,
    color: c.surface,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(pageMargin, 4, pageMargin, 6),
          child: TextField(
            key: const ValueKey('licences-search'),
            controller: _search,
            decoration: InputDecoration(
              hintText: tr.homeSearchLicences,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      key: const ValueKey('licences-search-clear'),
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        _find('');
                      },
                    ),
              isDense: true,
            ),
            onChanged: _find,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(pageMargin, 0, pageMargin, 4),
          child: Text(
            _all == null
                ? tr.homeReadingLicences
                : tr.restCountOf(shown, _all!.length),
            key: const ValueKey('licences-count'),
            style: dim,
          ),
        ),
      ],
    ),
  );

  Widget _row(BuildContext context, Object r) {
    final c = Theme.of(context).colorScheme;
    if (r is String) {
      return SizedBox(
        key: ValueKey('licence-header-$r'),
        height: _headH,
        child: Padding(
          padding: const EdgeInsets.only(left: pageMargin, top: 12),
          child: Text(
            r,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: c.primary,
            ),
          ),
        ),
      );
    }
    final p = r as PackageLicence;
    return SizedBox(
      height: _tileH,
      child: InkWell(
        key: ValueKey('licence-tile-${p.name}'),
        onTap: () {
          try {
            Navigator.push(
              context,
              AppPageRoute<void>(
                // its own address, so the browser's back and forward keep it
                settings: RouteSettings(name: '${Routes.about}/${p.name}'),
                builder: (_) => _LicenceText(p),
              ),
            );
          } catch (e) {
            appLog.w('about', 'could not open a licence: ${e.runtimeType}');
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: pageMargin),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              p.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ),
      ),
    );
  }

  Widget _strip(ColorScheme c, List<Object> rows, List<String> letters) =>
      LayoutBuilder(
        builder: (context, box) {
          String at(double dy) {
            final i = (dy / box.maxHeight * letters.length).floor();
            return letters[i.clamp(0, letters.length - 1)];
          }

          void touch(double dy) {
            final letter = at(dy);
            setState(() => _bubble = letter);
            _jump(rows, letter);
          }

          // raw pointer events, so the letter shows the moment a finger is down
          // and follows it, with no wait to tell a tap from a drag
          void release() => setState(() => _bubble = null);
          return GestureDetector(
            // a drag on the strip is the strip's, not the page's scroll
            onVerticalDragUpdate: (_) {},
            child: Listener(
              key: const ValueKey('licences-index'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => touch(e.localPosition.dy),
              onPointerMove: (e) => touch(e.localPosition.dy),
              onPointerUp: (_) => release(),
              onPointerCancel: (_) => release(),
              child: Column(
                children: [
                  for (final l in letters)
                    Expanded(
                      // smaller where there is no room for all of them
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          l,
                          key: ValueKey('licences-index-$l'),
                          style: TextStyle(
                            fontSize: captionSize,
                            fontWeight: FontWeight.bold,
                            color: l == _bubble
                                ? c.primary
                                : c.onSurface.withValues(alpha: .6),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = TextStyle(
      fontSize: captionSize,
      height: 1.5,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );
    final shown = _shown;
    final rows = _rows(shown);
    final letters = [
      for (final r in rows)
        if (r is String) r,
    ];

    Widget list() {
      if (_all == null) {
        return const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
        );
      }
      // nothing was read (the failure is in the log): no search to blame
      if (shown.isEmpty && _query.trim().isEmpty) {
        return const SliverToBoxAdapter();
      }
      if (shown.isEmpty) {
        return SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(pageMargin, 32, pageMargin, 32),
            child: Text(
              tr.homeNoLicence(_query),
              key: const ValueKey('licences-empty'),
              textAlign: TextAlign.center,
              style: dim,
            ),
          ),
        );
      }
      return SliverPadding(
        padding: const EdgeInsets.only(right: 28),
        sliver: SliverVariedExtentList(
          key: const ValueKey('licences-list'),
          itemExtentBuilder: (i, _) =>
              i < rows.length ? _heightOf(rows[i]) : null,
          delegate: _Rows(
            rows.fold(0.0, (h, r) => h + _heightOf(r)),
            (context, i) => _row(context, rows[i]),
            childCount: rows.length,
          ),
        ),
      );
    }

    return PageSheet(
      title: tr.settingsAboutLicences,
      fitTitle: true,
      child: LayoutBuilder(
        builder: (context, box) {
          // a search with few results still has room to keep its box at the top
          final listHeight = rows.fold(0.0, (h, r) => h + _heightOf(r));
          final room = _query.isEmpty
              ? 0.0
              : max(0.0, box.maxHeight - (_head ?? 90) - listHeight - _endH);
          return Stack(
            children: [
              Positioned.fill(
                child: NotificationListener<ScrollMetricsNotification>(
                  onNotification: _onMetrics,
                  child: CustomScrollView(
                    key: const ValueKey('about-scroll'),
                    controller: _scroll,
                    slivers: [
                      SliverToBoxAdapter(child: AboutStory(open: widget.open)),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            pageMargin,
                            20,
                            pageMargin,
                            4,
                          ),
                          child: Semantics(
                            header: true,
                            child: Text(
                              tr.homeAboutLicencesLabel,
                              key: const ValueKey('about-licences-label'),
                              style: TextStyle(
                                fontSize: captionSize,
                                letterSpacing: 2,
                                height: 1.4,
                                color: c.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        key: _markKey,
                        child: const SizedBox.shrink(),
                      ),
                      PinnedHeaderSliver(
                        child: _searchBox(c, dim, shown.length),
                      ),
                      list(),
                      SliverToBoxAdapter(child: SizedBox(height: room + _endH)),
                    ],
                  ),
                ),
              ),
              if (letters.isNotEmpty)
                // beside the list, from under the search box down: it comes up
                // with the list and then stays
                AnimatedBuilder(
                  animation: _scroll,
                  builder: (context, _) {
                    final start = _start;
                    final head = _head;
                    if (start == null || head == null || !_scroll.hasClients) {
                      return const SizedBox.shrink();
                    }
                    final height = box.maxHeight - head - 8;
                    if (height <= 0) return const SizedBox.shrink();
                    return Positioned(
                      right: 0,
                      top: max(0.0, start - _scroll.offset) + head + 4,
                      width: 28,
                      height: height,
                      child: _strip(c, rows, letters),
                    );
                  },
                ),
              if (_bubble != null)
                Center(
                  child: Container(
                    key: const ValueKey('licences-bubble'),
                    width: 72,
                    height: 72,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.primary,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      _bubble!,
                      style: TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                        color: c.onPrimary,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The list's rows, saying how high they all are: left to guess from the rows
/// built so far, the list ends short and a jump to a late letter stops early.
class _Rows extends SliverChildBuilderDelegate {
  _Rows(this.height, super.builder, {super.childCount});

  final double height;

  @override
  double estimateMaxScrollOffset(
    int firstIndex,
    int lastIndex,
    double leadingScrollOffset,
    double trailingScrollOffset,
  ) => height;
}

/// The licence text of one package.
class _LicenceText extends StatelessWidget {
  const _LicenceText(this.p);
  final PackageLicence p;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(p.name)),
      body: SafeArea(
        child: ListView(
          key: const ValueKey('licence-text'),
          padding: const EdgeInsets.fromLTRB(
            pageMargin,
            pageTopGap,
            pageMargin,
            32,
          ),
          children: [
            for (final t in p.texts) ...[
              SelectableText(
                t,
                style: const TextStyle(fontSize: captionSize, height: 1.5),
              ),
              const Divider(height: 32),
            ],
          ],
        ),
      ),
    );
  }
}
