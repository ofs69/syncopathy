import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/external_player/external_player_status.dart';

/// One external player on the settings page.
///
/// The same order for each, so that someone who has set one up knows their way
/// around the next: switch it on, what to do in the player, how Syncopathy
/// reaches it, whether it may be controlled, and then whatever only that player
/// can do. An integration fills in the parts and cannot rearrange them.
///
/// The parts are builders called while building, so they may read any signal.
class ExternalPlayerSettings extends StatefulWidget {
  final ExternalPlayerEntry player;
  final Signal<bool> enabled;

  /// What switching it on does.
  final String summary;

  /// Whether everything that has to be entered here has been. Until then the
  /// setup is open, and afterwards it stays out of the way.
  final bool Function() isSetUp;

  /// What to do in the player itself.
  final List<Widget> Function(BuildContext context) inPlayer;

  /// Choices that decide whether the rest applies at all.
  final List<Widget> Function(BuildContext context)? mode;

  /// Whether Syncopathy follows this player, which is what the connection and
  /// the control are for.
  final bool Function() follows;

  /// Where Syncopathy finds the player.
  final List<Widget> Function(BuildContext context) connection;

  final Signal<bool> allowControl;

  /// What allowing control sends, which differs with what the player obeys.
  final String controlSummary;

  /// What this player offers beyond being followed.
  final List<Widget> Function(BuildContext context)? extras;

  const ExternalPlayerSettings({
    super.key,
    required this.player,
    required this.enabled,
    required this.summary,
    required this.isSetUp,
    required this.inPlayer,
    this.mode,
    this.follows = _always,
    required this.connection,
    required this.allowControl,
    required this.controlSummary,
    this.extras,
  });

  static bool _always() => true;

  /// A heading for one part, for an integration's own parts to match.
  static Widget heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  @override
  State<ExternalPlayerSettings> createState() => _ExternalPlayerSettingsState();
}

class _ExternalPlayerSettingsState extends State<ExternalPlayerSettings> {
  late bool _open = !widget.isSetUp();

  @override
  Widget build(BuildContext context) => SignalBuilder(
    builder: (context) {
      final name = widget.player.name;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            title: Text('Use $name'),
            subtitle: Text(widget.summary),
            value: widget.enabled.value,
            onChanged: (value) {
              setState(() => _open = !widget.isSetUp());
              widget.enabled.value = value;
            },
            secondary: Icon(widget.player.icon),
            isThreeLine: true,
          ),
          if (widget.enabled.value) ...[
            _status(context),
            if (_open) ..._setup(context, name),
          ],
        ],
      );
    },
  );

  Widget _status(BuildContext context) {
    final theme = Theme.of(context);
    final status = widget.player.status();
    final color = status.color(context) ?? theme.colorScheme.onSurfaceVariant;
    // While something is still to be entered the fields below ask for it, so
    // pointing to them again would only repeat the point.
    final detail = widget.isSetUp() ? status.detail : null;
    return Row(
      children: [
        Expanded(
          child: Column(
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
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: () => setState(() => _open = !_open),
          child: Text(_open ? 'Hide setup' : 'Show setup'),
        ),
      ],
    );
  }

  List<Widget> _setup(BuildContext context, String name) {
    final follows = widget.follows();
    return [
      ExternalPlayerSettings.heading(context, 'In $name'),
      ...widget.inPlayer(context),
      ...?widget.mode?.call(context),
      if (follows) ...[
        ExternalPlayerSettings.heading(context, 'Playback connection'),
        Text(
          'Tells Syncopathy what $name is playing and where it is. The device '
          'stops whenever this connection is lost.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        ...widget.connection(context),
        const SizedBox(height: 4),
        SwitchListTile(
          title: Text('Let Syncopathy control $name'),
          subtitle: Text(widget.controlSummary),
          value: widget.allowControl.value,
          onChanged: (value) => widget.allowControl.value = value,
          dense: true,
        ),
      ],
      ...?widget.extras?.call(context),
    ];
  }
}
