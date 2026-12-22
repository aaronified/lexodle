import 'package:flutter/material.dart';

import 'app_log.dart';
import 'main.dart';
import 'ui.dart';
import 'l10n/tr.dart';

/// The log section of the settings: what the app did since it started, to look
/// at or to export for sending. Exports go to the Downloads folder as text (in
/// a browser, as a download).
class LogSection extends StatefulWidget {
  const LogSection({super.key});

  @override
  State<LogSection> createState() => _LogSectionState();
}

class _LogSectionState extends State<LogSection> {
  // said when shown, so that it follows the language
  String Function()? _note;
  bool _error = false;
  bool _busy = false;

  Future<void> _export({required bool everything}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _note = null;
    });
    final name = await appLog.export(everything: everything);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = name == null;
      _note = name == null
          ? () => tr.helpLogSaveFailed
          : () => tr.helpLogSaved(name);
    });
  }

  Future<void> _view() async {
    try {
      // the app's own dialog: the hairline card, the cross at the top
      await showHairlineDialog<void>(
        context,
        title: tr.helpLogTitle,
        children: [
          SelectableText(
            appLog.tail(200).join('\n'),
            key: const ValueKey('log-text'),
            style: const TextStyle(fontSize: captionSize, height: 1.4),
          ),
        ],
      );
    } catch (e) {
      appLog.w('log', 'view failed ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = TextStyle(fontSize: 13, height: 1.4, color: c.onSurfaceVariant);
    final failed = appState.saveFailures;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr.helpLogIntro, style: dim),
        const SizedBox(height: 8),
        Text(
          [
            tr.helpLogLines(appLog.length),
            if (failed > 0) tr.helpLogFailed(failed),
          ].join(' · '),
          key: const ValueKey('log-summary'),
          style: dim,
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            key: const ValueKey('log-view'),
            onPressed: _view,
            child: Text(tr.helpLogView),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('log-export-run'),
                onPressed: _busy ? null : () => _export(everything: false),
                child: Text(tr.helpLogExportRun),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('log-export-all'),
                onPressed: _busy ? null : () => _export(everything: true),
                child: Text(tr.helpLogExportAll),
              ),
            ),
          ],
        ),
        if (_note != null) ...[
          const SizedBox(height: 8),
          Text(
            _note!(),
            key: const ValueKey('log-note'),
            style: dim.copyWith(color: _error ? c.error : null),
          ),
        ],
      ],
    );
  }
}
