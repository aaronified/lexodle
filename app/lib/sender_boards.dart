import 'package:flutter/material.dart';

import 'app_log.dart';
import 'history.dart';
import 'l10n/tr.dart';
import 'link_gate.dart' show SendersStrip;
import 'modes.dart';
import 'page_column.dart';
import 'sender_marks.dart';
import 'share_link.dart';
import 'ui.dart';
import 'words.dart';

/// The boards of the people who sent a game by link: once your own game is
/// over, the strip under the bar switches between your page and theirs, each
/// of theirs the game page played back from the guesses in their link.

/// The strip of a game [game] sent by [senders]. [you] is how your game went,
/// or null while it is not over: their boards open only then. [page] makes the
/// page of a sender's game, with the strip it is given.
PreferredSizeWidget sendersStrip({
  required WordBank bank,
  required GameRow game,
  required List<LinkSender> senders,
  required List<String> answers,
  required String? you,
  String? label,
  Map<String, String>? states,
  required Widget Function(LinkSender sender, PreferredSizeWidget strip) page,
}) {
  SendersStrip strip(LinkSender? viewing) => SendersStrip(
    senders: senders,
    answers: answers,
    you: you,
    label: label,
    states: states,
    viewing: viewing,
    onTap: (context, sender) {
      try {
        // (a second tap while a page is on its way does nothing)
        if (ModalRoute.of(context)?.isCurrent == false) return;
        if (you == null) {
          if (sender != null) {
            showToast(
              context,
              tr.gameBoardsOpenLater(_nameOf(sender, senders)),
            );
          }
          return;
        }
        if (sender?.id == viewing?.id) return;
        if (sender == null) {
          Navigator.pop(context);
          return;
        }
        if (!boardsCanShow(bank, game, sender)) {
          showToast(context, tr.gameBoardCannotShow);
          return;
        }
        // no transition: it is a switch, not a way further in
        final route = PageRouteBuilder<void>(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (_, _, _) =>
              PageColumn(child: page(sender, strip(sender))),
        );
        if (viewing == null) {
          Navigator.push(context, route);
        } else {
          Navigator.pushReplacement(context, route);
        }
      } catch (e) {
        appLog.w('share', 'could not switch boards: ${e.runtimeType}');
      }
    },
  );
  return strip(null);
}

/// Whether [sender]'s guesses can be played back as a game of [game].
bool boardsCanShow(WordBank bank, GameRow game, LinkSender sender) {
  try {
    // (only a daily's mastermind replies can be worked out again)
    if (game.mode == GameMode.mastermind && game.daily.isEmpty) return false;
    return !SenderMarks.of(bank: bank, game: game, senders: [sender]).isEmpty;
  } catch (e) {
    appLog.w('share', 'could not check a board: ${e.runtimeType}');
    return false;
  }
}

/// The name of [sender], told apart from another of the same name.
String _nameOf(LinkSender sender, List<LinkSender> senders) =>
    senders.where((s) => s.shown == sender.shown).length > 1
    ? '${sender.shown} ${sender.id.substring(0, 2)}'
    : sender.shown;
