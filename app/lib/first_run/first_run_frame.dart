import 'package:flutter/material.dart';

import '../l10n/tr.dart';
import '../ui.dart';

/// The app's name and what it is, over the first pages of the first run.
class FirstRunHead extends StatelessWidget {
  const FirstRunHead({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          'lexodle',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        Text(
          tr.firstrunTagline,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: theme.colorScheme.onSurface.withValues(alpha: dimAlpha),
          ),
        ),
      ],
    );
  }
}

/// The ways on from a page of the first run, under a hairline at its foot.
class FirstRunFoot extends StatelessWidget {
  const FirstRunFoot({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Align(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Container(
          padding: const EdgeInsets.fromLTRB(pageMargin, 12, pageMargin, 4),
          decoration: BoxDecoration(
            border: Border(top: hairline(Theme.of(context).colorScheme)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
}
