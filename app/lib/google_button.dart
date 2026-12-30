import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'google_account.dart';
import 'l10n/tr.dart';
import 'ui.dart';

/// Google's button, as its rules for the look of it ask: its mark, its colours
/// and its letters, in both themes.
class GoogleButton extends StatelessWidget {
  const GoogleButton({super.key, required this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (fill, edge, ink) = dark
        ? const (Color(0xFF131314), Color(0xFF8E918F), Color(0xFFE3E3E3))
        : const (Color(0xFFFFFFFF), Color(0xFF747775), Color(0xFF1F1F1F));
    return Material(
      color: fill,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: edge),
        borderRadius: BorderRadius.circular(radiusElement),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('google-button'),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FutureBuilder<Uint8List?>(
                  future: GoogleAccount.current.mark(),
                  builder: (_, snap) => SizedBox.square(
                    dimension: 20,
                    child: snap.data == null
                        ? null
                        : Image.memory(snap.data!, excludeFromSemantics: true),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    tr.syncGoogle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Roboto',
                      fontWeight: FontWeight.w500,
                      fontSize: 15,
                      color: onTap == null ? ink.withValues(alpha: .5) : ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
