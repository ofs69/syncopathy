import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/external_player/external_player_settings.dart';
import 'package:syncopathy/external_player/library/library_server.dart';
import 'package:syncopathy/focus_numeric_input.dart';

/// Bind value meaning every IPv4 interface.
const String _anyAddress = '0.0.0.0';

/// The addresses a player can open the library at, each with a copy button.
class LibraryAddresses extends StatelessWidget {
  /// The address the server is bound to.
  final ReadonlySignal<String> bindAddress;

  /// What to enter to reach the server at a host. May read any signal.
  final String Function(String host) urlFor;

  /// What to do with the address, up to but not including the address itself:
  /// "Open", "In its settings, enter".
  final String instruction;

  /// The end of that sentence, such as " in its web browser".
  final String where;

  const LibraryAddresses({
    super.key,
    required this.bindAddress,
    required this.urlFor,
    required this.instruction,
    this.where = '',
  });

  @override
  Widget build(BuildContext context) => _HostsBuilder(
    builder: (context, all) {
      // Listing an interface the server is not listening on would hand the user
      // an address that silently fails. Bound to one, that one is the only one
      // that answers, whether or not this machine still has it.
      final bound = bindAddress.value;
      final hosts = bound == _anyAddress ? all : [bound];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            // Which interface a headset can reach is not something this
            // machine can work out, so every address the server is listening
            // on is offered rather than one being guessed at.
            hosts.length > 1
                ? '$instruction one of these addresses$where: the one on the '
                      'same network as your headset. 127.0.0.1 only works on '
                      'this machine.'
                : '$instruction this address$where.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (final host in hosts) _row(context, urlFor(host)),
        ],
      );
    },
  );

  Widget _row(BuildContext context, String url) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      children: [
        Expanded(
          child: SelectableText(
            url,
            maxLines: 1,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        _CopyButton(url),
      ],
    ),
  );
}

/// Copies [text], and says so on the button itself: a snack bar would appear
/// behind the dialog this is in.
class _CopyButton extends StatefulWidget {
  final String text;

  const _CopyButton(this.text);

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  Timer? _copied;

  @override
  void dispose() {
    _copied?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (!mounted) return;
    _copied?.cancel();
    setState(() {
      _copied = Timer(const Duration(seconds: 2), () {
        setState(() => _copied = null);
      });
    });
  }

  @override
  Widget build(BuildContext context) => IconButton(
    icon: Icon(_copied == null ? Icons.copy : Icons.check, size: 18),
    tooltip: _copied == null ? 'Copy' : 'Copied',
    onPressed: _copy,
  );
}

/// What sharing the library lets others do, which has to be said before anyone
/// does it.
class LibraryWarning extends StatelessWidget {
  final String text;

  const LibraryWarning(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onErrorContainer;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// How the library is shared, for the last part of a player's settings.
List<Widget> librarySharing(
  BuildContext context, {
  required Signal<bool> decorateThumbnails,
  required Signal<String> bindAddress,
  required Signal<int> port,
}) => [
  ExternalPlayerSetup.heading(context, 'Browse your library in the headset'),
  SwitchListTile(
    value: decorateThumbnails.value,
    onChanged: (value) => decorateThumbnails.value = value,
    title: const Text('Draw badges and a heatmap on thumbnails'),
    subtitle: const Text(
      'Shows the same badges as the media library, plus a strip of the '
      'funscript along the bottom edge. Costs a little time the first '
      'time each thumbnail is requested.',
    ),
    dense: true,
  ),
  const SizedBox(height: 12),
  Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(flex: 2, child: _InterfacePicker(bindAddress)),
      const SizedBox(width: 16),
      Expanded(
        child: FocusNumericInput(
          label: 'Port',
          value: port.value.toDouble(),
          min: 1,
          max: 65535,
          onChanged: (value) => port.value = value.round(),
        ),
      ),
    ],
  ),
];

/// Which address to bind.
///
/// Binding one interface rather than all of them is the difference between
/// offering the library to the network the headset is on and offering it to
/// every network this machine is attached to.
class _InterfacePicker extends StatelessWidget {
  final Signal<String> bindAddress;

  const _InterfacePicker(this.bindAddress);

  @override
  Widget build(BuildContext context) => _HostsBuilder(
    builder: (context, hosts) {
      final selected = bindAddress.value;
      // An address the machine no longer has — a VPN that went away — would not
      // match any item, so it is kept in the list rather than silently changed.
      final options = <String>{_anyAddress, ...hosts, selected}.toList();
      return DropdownButtonFormField<String>(
        initialValue: selected,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Share on',
          border: OutlineInputBorder(),
          isDense: true,
        ),
        items: [
          for (final option in options)
            DropdownMenuItem(
              value: option,
              child: Text(
                option == _anyAddress ? 'All networks' : option,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (value) {
          if (value != null) bindAddress.value = value;
        },
      );
    },
  );
}

/// Builds with the addresses this machine has.
///
/// Loaded once: enumerating interfaces on every rebuild would be wasteful, and
/// they do not change often enough to matter. [builder] may read any signal.
class _HostsBuilder extends StatefulWidget {
  final Widget Function(BuildContext context, List<String> hosts) builder;

  const _HostsBuilder({required this.builder});

  @override
  State<_HostsBuilder> createState() => _HostsBuilderState();
}

class _HostsBuilderState extends State<_HostsBuilder> {
  List<String> _hosts = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final hosts = await libraryCandidateHosts();
    if (mounted) setState(() => _hosts = hosts);
  }

  @override
  Widget build(BuildContext context) =>
      SignalBuilder(builder: (context) => widget.builder(context, _hosts));
}
