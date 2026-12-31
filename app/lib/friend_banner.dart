import 'package:flutter/material.dart';

import 'app_log.dart';
import 'first_run/first_run_state.dart' show FirstRunSignals;
import 'l10n/tr.dart';
import 'main.dart';
import 'motion.dart';
import 'players.dart';
import 'players_ui.dart';
import 'routes.dart';
import 'ui.dart';

/// On the today tab, that someone asked to be friends: one line for all who
/// did since the player last looked. A tap opens the friends, where they are
/// answered; closed or swiped away, it stays away until someone else asks. It
/// waits while the welcome back card is up, so there is one notice at a time.
class FriendBanner extends StatelessWidget {
  const FriendBanner({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      players,
      appState,
      FirstRunSignals.welcomeBack,
    ]),
    builder: (context, _) {
      final asking =
          players.signedIn &&
              appState.stepOpen('friends') &&
              !FirstRunSignals.welcomeBack.value
          ? players.newRequests
          : const <PlayerFace>[];
      final banner = asking.isEmpty
          ? const SizedBox(width: double.infinity)
          : _banner(context, asking);
      // (the page under it moves down gently, not under a finger)
      return Motion.off(context)
          ? banner
          : AnimatedSize(
              duration: Motion.panel,
              curve: Motion.enter,
              alignment: Alignment.topCenter,
              child: banner,
            );
    },
  );

  Widget _banner(BuildContext context, List<PlayerFace> asking) {
    final c = Theme.of(context).colorScheme;
    final ink = c.onSecondaryContainer;
    final one = asking.length == 1;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Dismissible(
        // (another one who asks makes it another banner)
        key: ValueKey('today-requests ${[for (final f in asking) f.id]}'),
        onDismissed: (_) => players.closeRequests(),
        child: Material(
          key: const ValueKey('today-requests'),
          color: c.secondaryContainer,
          borderRadius: BorderRadius.circular(radiusContainer),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  child: InkWell(
                    key: const ValueKey('today-requests-open'),
                    onTap: () => _open(context),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        12,
                        8,
                        0,
                        8,
                      ),
                      child: Row(
                        children: [
                          _faces(asking, c.secondaryContainer),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  one
                                      ? faceName(asking.single)
                                      : tr.playersFriendRequests(asking.length),
                                  maxLines: one ? 1 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: ink,
                                  ),
                                ),
                                Text(
                                  one
                                      ? tr.playersAsksFriend
                                      : faceNames(asking),
                                  // (large text wraps, but names are cut)
                                  maxLines: one ? 2 : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: captionSize,
                                    color: ink,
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
              ),
              IconButton(
                key: const ValueKey('today-requests-close'),
                tooltip: tr.homeDismiss,
                onPressed: players.closeRequests,
                icon: Icon(Icons.close, size: 20, color: ink),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Who asks: one avatar, or the first two, one over the other.
  Widget _faces(List<PlayerFace> asking, Color under) {
    if (asking.length == 1) return FaceAvatar(asking.single, size: 36);
    return SizedBox(
      width: 48,
      height: 36,
      child: Stack(
        children: [
          Positioned(
            right: 0,
            bottom: 0,
            child: FaceAvatar(asking[1], size: 28),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: under,
                width: 2,
                strokeAlign: BorderSide.strokeAlignOutside,
              ),
            ),
            child: FaceAvatar(asking[0], size: 28),
          ),
        ],
      ),
    );
  }

  static Future<void> _open(BuildContext context) async {
    try {
      await openWithOthers(context, Routes.friends);
    } catch (e) {
      appLog.w('today', 'could not open the friends: ${e.runtimeType}');
    }
  }
}
