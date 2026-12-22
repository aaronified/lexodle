import 'package:flutter/material.dart';

import '../app_log.dart';
import '../l10n/tr.dart';
import '../ui.dart';

/// Tells the player where the first game lives now: you, how to play
/// classic. Shown after the first game and after any mode
/// lesson, whichever way it is left. No bottom tab bar.
class GatewayPage extends StatelessWidget {
  const GatewayPage({super.key, required this.onOkay, required this.onReplay});

  final VoidCallback onOkay;
  final VoidCallback onReplay;

  void _run(VoidCallback f, String tag) {
    try {
      f();
    } catch (e) {
      appLog.w(tag, '${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    tr.firstrunGatewayTitle,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    tr.firstrunGatewayBody,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.7,
                      color: c.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    key: const ValueKey('gateway-hint'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: c.surfaceContainerHighest,
                      border: Border.fromBorderSide(hairline(c)),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          tr.firstrunGatewayPath,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          tr.firstrunGatewayHowTo,
                          style: TextStyle(fontSize: 14, color: c.primary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      key: const ValueKey('gateway-okay'),
                      onPressed: () => _run(onOkay, 'gateway.okay'),
                      child: Text(tr.firstrunOkay),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 48,
                    child: FilledButton.tonal(
                      key: const ValueKey('gateway-replay'),
                      onPressed: () => _run(onReplay, 'gateway.replay'),
                      child: Text(tr.firstrunReplay),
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
