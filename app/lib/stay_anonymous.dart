import 'dart:async';

import 'package:flutter/material.dart';

import 'l10n/tr.dart';
import 'main.dart';
import 'players.dart';
import 'players_ui.dart' show askedText;
import 'profile.dart';
import 'profile_sheet.dart' show nameCounter;
import 'ui.dart';

/// Whether others see the player's name: the one choice, in the same words
/// wherever it is made. Without a name the player is anonymous, and turning
/// that off opens a field for one.
class StayAnonymous extends StatefulWidget {
  const StayAnonymous({
    super.key,
    this.named,
    this.onNamed,
    this.onNameless,
    this.onTouch,
    this.onSaved,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });

  /// The choice as it is, and who is told of another one, where it is not to
  /// be kept yet; by default it is the player's, and kept at once.
  final bool? named;
  final ValueChanged<bool>? onNamed;

  /// Turns to the page's own field for the name, instead of opening one.
  final VoidCallback? onNameless;

  /// The switch was used, and the choice was kept.
  final VoidCallback? onTouch;
  final VoidCallback? onSaved;

  final EdgeInsetsGeometry padding;

  @override
  State<StayAnonymous> createState() => _StayAnonymousState();
}

class _StayAnonymousState extends State<StayAnonymous> {
  final _name = TextEditingController();

  /// The player is asked for a name to show.
  var _naming = false;
  Timer? _typing;

  bool get _named => widget.named ?? players.named;

  @override
  void initState() {
    super.initState();
    appState.addListener(_renamed);
  }

  @override
  void dispose() {
    appState.removeListener(_renamed);
    if (_typing?.isActive ?? false) {
      _typing!.cancel();
      // (not while the page is being taken down)
      unawaited(Future.microtask(() => players.setNamed(true)));
    }
    _name.dispose();
    super.dispose();
  }

  /// The name asked for came: it shows once the player has typed it.
  void _renamed() {
    if (!_naming) return;
    _typing?.cancel();
    if (!appState.profile.hasName) return;
    if (widget.onNamed case final tell?) return tell(true);
    _typing = Timer(const Duration(seconds: 1), () => unawaited(_keep(true)));
  }

  void _type(String name) {
    final p = appState.profile;
    appState.setProfile(
      Profile(
        name: name.trim().isEmpty ? Profile().name : name,
        icon: p.icon,
        bg: p.bg,
        photo: p.photo,
      ),
    );
  }

  void _set(bool anonymous) {
    widget.onTouch?.call();
    _typing?.cancel();
    if (!anonymous && !appState.profile.hasName) {
      setState(() => _naming = widget.onNameless != null || !_naming);
      if (_naming) widget.onNameless?.call();
      return;
    }
    setState(() => _naming = false);
    if (widget.onNamed case final tell?) return tell(!anonymous);
    unawaited(_keep(!anonymous));
  }

  Future<void> _keep(bool named) async {
    final asked = await players.setNamed(named);
    if (!mounted) return;
    if (asked == Asked.done) {
      widget.onSaved?.call();
    } else {
      setState(() => _naming = false);
      showToast(context, askedText(asked));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([players, appState]),
    builder: (context, _) {
      final c = Theme.of(context).colorScheme;
      final hasName = appState.profile.hasName;
      final anonymous = !hasName || !(_named || _naming);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // (its ink needs a surface of its own on a coloured card)
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              key: const ValueKey('stay-anonymous'),
              contentPadding: widget.padding,
              secondary: TablerIcon(
                anonymous ? 'eye-off' : 'eye',
                size: 22,
                color: c.onSurfaceVariant,
              ),
              title: Text(tr.playersStayAnonymous),
              subtitle: Text(
                !hasName
                    ? tr.playersNoName
                    : anonymous
                    ? tr.playersOthersSee
                    : tr.playersEveryoneSees,
              ),
              value: anonymous,
              onChanged: _set,
            ),
          ),
          if (_naming && widget.onNameless == null)
            Padding(
              padding: widget.padding,
              child: TextField(
                key: const ValueKey('stay-name'),
                controller: _name,
                autofocus: true,
                maxLength: profileNameMax,
                decoration: InputDecoration(hintText: tr.homeNameOptional),
                onChanged: _type,
                onSubmitted: (_) {
                  if (appState.profile.hasName) _set(false);
                },
                buildCounter: (
                  context, {
                  required currentLength,
                  required isFocused,
                  maxLength,
                }) => nameCounter(c, currentLength),
              ),
            ),
        ],
      );
    },
  );
}
