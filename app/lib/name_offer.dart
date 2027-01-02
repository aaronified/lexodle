import 'dart:async';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'l10n/tr.dart';
import 'main.dart';
import 'players.dart';
import 'profile_sheet.dart';
import 'ui.dart';

/// Opens the profile, where the name field is.
Future<void> _editName(BuildContext context) async {
  try {
    await showProfileSheet(context);
  } catch (e) {
    appLog.w('players', 'the profile did not open: ${e.runtimeType}');
  }
}

/// For a signed-in player with no name: what others see, and the way to add
/// one, which is optional.
class NameOffer extends StatelessWidget {
  const NameOffer({super.key, this.onClose});
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        key: const ValueKey('name-offer'),
        contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 4),
        leading: TablerIcon('ghost', size: 22, color: c.onSurfaceVariant),
        title: Text(tr.playersAddName),
        subtitle: players.id.isEmpty
            ? null
            : Text(tr.playersSeenAs(ghostName(players.id))),
        trailing: onClose == null
            ? null
            : IconButton(
                key: const ValueKey('name-offer-close'),
                tooltip: tr.homeDismiss,
                onPressed: onClose,
                icon: const Icon(Icons.close, size: 20),
              ),
        onTap: () => unawaited(_editName(context)),
      ),
    );
  }
}
