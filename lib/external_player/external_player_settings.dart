import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/external_player/external_player_status.dart';
import 'package:syncopathy/model/headset_player.dart';

/// What there is to set up for one external player.
///
/// The same parts for each, shown in the same order, so that someone who has
/// set one up knows their way around the next: what to do in the player, how
/// Syncopathy reaches it, whether it may be controlled, and then whatever only
/// that player can do. An integration fills in the parts and cannot rearrange
/// them.
///
/// Everything here is read while building, so it may look at any signal.
abstract class ExternalPlayerSetup {
  const ExternalPlayerSetup();

  ExternalPlayerEntry get player;

  /// What using it does.
  String get summary;

  /// Whether everything that has to be entered here has been.
  bool get isSetUp;

  /// What to do in the player itself.
  List<Widget> inPlayer(BuildContext context);

  /// Choices that decide whether the rest applies at all.
  List<Widget> mode(BuildContext context) => const [];

  /// Whether Syncopathy follows this player, which is what the connection and
  /// the control are for.
  bool get follows => true;

  /// Where Syncopathy finds the player.
  List<Widget> connection(BuildContext context);

  Signal<bool> get allowControl;

  /// What allowing control sends, which differs with what the player obeys.
  String get controlSummary;

  /// What this player offers beyond being followed.
  List<Widget> extras(BuildContext context) => const [];

  /// A heading for one part, for an integration's own parts to match.
  static Widget heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}

/// Which external player is used, how it is doing, and the way to its setup.
class ExternalPlayerSettings extends StatelessWidget {
  final Signal<HeadsetPlayer> choice;

  /// The players to choose from, besides none.
  final Map<HeadsetPlayer, ExternalPlayerSetup> players;

  const ExternalPlayerSettings({
    super.key,
    required this.choice,
    required this.players,
  });

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      final setup = players[choice.value];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MergeSemantics(
            child: Semantics(
              label: 'Headset player',
              child: DropdownMenu<HeadsetPlayer>(
                initialSelection: choice.value,
                expandedInsets: EdgeInsets.zero,
                requestFocusOnTap: false,
                enableSearch: false,
                leadingIcon: Icon(setup?.player.icon ?? Icons.block),
                inputDecorationTheme: const InputDecorationTheme(
                  contentPadding: EdgeInsets.symmetric(vertical: 8),
                ),
                dropdownMenuEntries: [
                  const DropdownMenuEntry(
                    value: HeadsetPlayer.none,
                    label: 'None',
                    leadingIcon: Icon(Icons.block),
                  ),
                  for (final MapEntry(:key, :value) in players.entries)
                    DropdownMenuEntry(
                      value: key,
                      label: value.player.name,
                      leadingIcon: Icon(value.player.icon),
                    ),
                ],
                onSelected: (chosen) {
                  if (chosen != null) _choose(context, chosen);
                },
              ),
            ),
          ),
          if (setup != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _Status(setup)),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () => _openSetup(context, setup),
                  child: const Text('Set up'),
                ),
              ],
            ),
          ],
        ],
      );
    },
  );

  void _choose(BuildContext context, HeadsetPlayer chosen) {
    if (chosen == choice.peek()) return;
    final setup = players[chosen];
    // Asked before it is chosen, because being chosen can already fill in part
    // of the setup.
    final isNew = setup != null && !setup.isSetUp;
    choice.value = chosen;
    if (isNew) _openSetup(context, setup);
  }

  void _openSetup(BuildContext context, ExternalPlayerSetup setup) => unawaited(
    showDialog<void>(
      context: context,
      builder: (context) => _SetupDialog(setup),
    ),
  );
}

/// How the player is doing.
class _Status extends StatelessWidget {
  final ExternalPlayerSetup setup;

  const _Status(this.setup);

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      final theme = Theme.of(context);
      final status = setup.player.status();
      final color = status.color(context) ?? theme.colorScheme.onSurfaceVariant;
      // While something is still to be entered it only points to the setup,
      // which is right here.
      final detail = setup.isSetUp ? status.detail : null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            status.label,
            style: theme.textTheme.bodyMedium?.copyWith(color: color),
          ),
          if (detail != null)
            Text(
              detail,
              style: theme.textTheme.bodySmall?.copyWith(
                color: status.severity == ExternalPlayerSeverity.fault
                    ? color
                    : null,
              ),
            ),
        ],
      );
    },
  );
}

/// Everything to set up for one player. Each change applies at once, so there
/// is nothing to save or cancel.
class _SetupDialog extends StatelessWidget {
  final ExternalPlayerSetup setup;

  const _SetupDialog(this.setup);

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Set up ${setup.player.name}'),
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    // The space on the right belongs to what scrolls, so that the scrollbar is
    // drawn there and not over the switches and buttons.
    contentPadding: const EdgeInsets.fromLTRB(24, 16, 0, 24),
    content: SizedBox(
      width: 584,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(right: 24),
        child: ListTileTheme.merge(
          contentPadding: EdgeInsets.zero,
          child: SignalBuilder(
            builder: (context) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _parts(context),
            ),
          ),
        ),
      ),
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Done'),
      ),
    ],
  );

  List<Widget> _parts(BuildContext context) {
    final name = setup.player.name;
    return [
      Text(setup.summary),
      const SizedBox(height: 8),
      _Status(setup),
      ExternalPlayerSetup.heading(context, 'In $name'),
      ...setup.inPlayer(context),
      ...setup.mode(context),
      if (setup.follows) ...[
        ExternalPlayerSetup.heading(context, 'Playback connection'),
        Text(
          'Tells Syncopathy what $name is playing and where it is. The device '
          'stops whenever this connection is lost.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        ...setup.connection(context),
        const SizedBox(height: 4),
        SwitchListTile(
          title: Text('Let Syncopathy control $name'),
          subtitle: Text(setup.controlSummary),
          value: setup.allowControl.value,
          onChanged: (value) => setup.allowControl.value = value,
          dense: true,
        ),
      ],
      ...setup.extras(context),
    ];
  }
}
