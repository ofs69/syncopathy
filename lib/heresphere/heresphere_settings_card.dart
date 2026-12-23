import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/external_player/external_player_settings.dart';
import 'package:syncopathy/external_player/library/library_settings.dart';
import 'package:syncopathy/focus_numeric_input.dart';
import 'package:syncopathy/heresphere/heresphere_controller.dart';
import 'package:syncopathy/heresphere/heresphere_mode.dart';
import 'package:syncopathy/heresphere/heresphere_status.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';

/// Settings and status for the HereSphere streaming server.
///
/// Kept out of the settings page itself: the feature is self-contained and
/// experimental, and the page is long enough already.
class HereSphereSettingsBody extends StatelessWidget {
  const HereSphereSettingsBody({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingsModel>();
    final controller = context.read<HereSphereController>();

    return ExternalPlayerSettings(
      player: hereSphereEntry(controller, settings),
      enabled: settings.hereSphereEnabled,
      summary:
          'Browse and play this library in HereSphere, shared over your local '
          'network.',
      isSetUp: () => settings.hereSphereHasPassword.value,
      inPlayer: (context) => [
        LibraryAddresses(
          bindAddress: settings.hereSphereBindAddress,
          urlFor: controller.urlFor,
          instruction: 'Open',
          where: ' in its web browser',
        ),
        const SizedBox(height: 12),
        _signIn(context, settings, controller),
        const SizedBox(height: 12),
        const LibraryWarning(
          'Experimental. Anyone who signs in with this password can '
          'browse and stream your library, and the connection is not '
          'encrypted. Use a password you use nowhere else, on a network '
          'you trust. Your firewall will ask to allow the connection.',
        ),
      ],
      mode: (context) => [
        _deviceOwner(context, settings),
        _deviceConflictWarning(context, settings),
      ],
      follows: () => settings.hereSphereDeviceOwner.value.drivesDevice,
      connection: (context) => _connection(context, settings, controller),
      allowControl: settings.hereSphereAllowRemoteControl,
      controlSummary: 'Seek, play, pause and change the speed from here.',
      extras: (context) => librarySharing(
        context,
        decorateThumbnails: settings.hereSphereDecorateThumbnails,
        bindAddress: settings.hereSphereBindAddress,
        port: settings.hereSpherePort,
      ),
    );
  }

  /// The choice that decides which application commands the device.
  ///
  /// Presented as two mutually exclusive options rather than a toggle, because
  /// they are two different arrangements with different consequences — not one
  /// feature with an on and an off.
  Widget _deviceOwner(BuildContext context, SettingsModel settings) {
    final theme = Theme.of(context);
    final selected = settings.hereSphereDeviceOwner.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExternalPlayerSettings.heading(context, 'Funscript playback'),
        RadioGroup<HereSphereDeviceOwner>(
          groupValue: selected,
          onChanged: (value) {
            if (value != null) settings.hereSphereDeviceOwner.value = value;
          },
          child: Column(
            children: [
              for (final owner in HereSphereDeviceOwner.values)
                RadioListTile<HereSphereDeviceOwner>(
                  value: owner,
                  title: Text(owner.label),
                  subtitle: Text(
                    owner.description,
                    style: theme.textTheme.bodySmall,
                  ),
                  isThreeLine: true,
                  dense: true,
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Warns when both applications are set up to command the same device.
  ///
  /// Only one may. Syncopathy cannot tell what HereSphere is connected to, so
  /// it reports the half it does know — its own device connection — and offers
  /// to drop it, rather than leaving the user to work out why the strokes are
  /// fighting each other.
  Widget _deviceConflictWarning(BuildContext context, SettingsModel settings) {
    if (settings.hereSphereDeviceOwner.value.drivesDevice) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final playerModel = context.read<PlayerModel>();

    return SignalBuilder(
      builder: (context) {
        final backend = playerModel.playerBackend.value;
        if (backend == null || !backend.connected.value) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                Icons.warning_amber,
                size: 20,
                color: theme.colorScheme.error,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Syncopathy is still connected to a device. Two applications '
                  'commanding one device fight each other.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: playerModel.disconnectBackend,
                child: const Text('Disconnect'),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Where to reach the server HereSphere publishes its clock on. It runs
  /// opposite to everything else here: Syncopathy dials out to the headset.
  List<Widget> _connection(
    BuildContext context,
    SettingsModel settings,
    HereSphereController controller,
  ) {
    final theme = Theme.of(context);
    return [
      SwitchListTile(
        title: const Text('Find HereSphere automatically'),
        subtitle: Text(_autoDetectSubtitle(controller)),
        value: settings.hereSphereTimestampAutoDetect.value,
        onChanged: (value) =>
            settings.hereSphereTimestampAutoDetect.value = value,
        dense: true,
      ),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: settings.hereSphereTimestampAutoDetect.value
                ? InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'HereSphere address',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    child: Text(
                      controller.timestampHost.value.isEmpty
                          ? 'Waiting for a headset to sign in'
                          : controller.timestampHost.value,
                      style: controller.timestampHost.value.isEmpty
                          ? theme.textTheme.bodyMedium?.copyWith(
                              color: theme.disabledColor,
                            )
                          : null,
                    ),
                  )
                : TextFormField(
                    initialValue: settings.hereSphereTimestampHost.value,
                    decoration: const InputDecoration(
                      labelText: 'HereSphere address',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (value) =>
                        settings.hereSphereTimestampHost.value = value,
                  ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: FocusNumericInput(
              label: 'Port',
              value: settings.hereSphereTimestampPort.value.toDouble(),
              min: 1,
              max: 65535,
              onChanged: (value) =>
                  settings.hereSphereTimestampPort.value = value.round(),
            ),
          ),
        ],
      ),
    ];
  }

  /// Says what auto-detection has found, so the switch is not a claim the user
  /// has to take on trust.
  static String _autoDetectSubtitle(HereSphereController controller) {
    final found = controller.server.clientAddress.value;
    return found == null
        ? 'Uses the address of whichever headset signs in. None has yet.'
        : 'Using $found, the headset that signed in.';
  }

  /// The credentials HereSphere is prompted for, and what to do about them.
  ///
  /// The password is stored as a hash, so it cannot be shown again once set.
  /// That is the trade: a settings file that leaks reveals nothing usable, at
  /// the cost of having to set a new password rather than look the old one up.
  Widget _signIn(
    BuildContext context,
    SettingsModel settings,
    HereSphereController controller,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'It asks for these the first time, then remembers them.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        TextFormField(
          initialValue: settings.hereSphereUsername.value,
          decoration: const InputDecoration(
            labelText: 'Username',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (value) => settings.hereSphereUsername.value = value,
        ),
        const SizedBox(height: 12),
        SignalBuilder(
          builder: (context) {
            final hasPassword = settings.hereSphereHasPassword.value;
            return Row(
              children: [
                Icon(
                  hasPassword ? Icons.lock : Icons.lock_open,
                  size: 20,
                  color: hasPassword
                      ? theme.colorScheme.primary
                      : theme.colorScheme.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hasPassword
                        ? 'Password set.'
                        // Not an open server: with no password nobody can
                        // log in at all, which is the safe end to fail at.
                        : 'No password set — nobody can connect until you '
                              'set one.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: hasPassword
                          ? theme.colorScheme.primary
                          : theme.colorScheme.error,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _setPassword(context, controller),
                  child: Text(hasPassword ? 'Change' : 'Set password'),
                ),
              ],
            );
          },
        ),
        SignalBuilder(
          builder: (context) {
            final signedIn = controller.server.activeSessions.value;
            if (signedIn == 0) return const SizedBox.shrink();
            return Row(
              children: [
                Expanded(
                  child: Text(
                    signedIn == 1
                        ? '1 device signed in.'
                        : '$signedIn devices signed in.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                TextButton(
                  onPressed: controller.signOutAllDevices,
                  child: const Text('Sign out all'),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _setPassword(
    BuildContext context,
    HereSphereController controller,
  ) async {
    final password = await showDialog<String>(
      context: context,
      builder: (context) => const _PasswordDialog(),
    );
    if (password == null || password.isEmpty) return;
    await controller.setPassword(password);
  }
}

/// Asks for a new password, with a generator for people who would rather not
/// invent one.
///
/// Revealing is opt-in and only lasts while the dialog is open: after this the
/// password exists nowhere Syncopathy can read it, so anyone who needs it later
/// sets a new one.
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _obscured = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Set HereSphere password'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'You will type this into HereSphere once. Syncopathy stores only a '
            'hash of it, so it cannot be shown again — if you lose it, set a '
            'new one.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: _obscured,
            decoration: InputDecoration(
              labelText: 'Password',
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscured ? Icons.visibility : Icons.visibility_off,
                  size: 20,
                ),
                tooltip: _obscured ? 'Show' : 'Hide',
                onPressed: () => setState(() => _obscured = !_obscured),
              ),
            ),
            onSubmitted: (value) => Navigator.pop(context, value),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                // Revealed on generate: a password nobody can read is no use
                // when it has to be typed into a headset.
                setState(() {
                  _controller.text = generateHereSpherePassword();
                  _obscured = false;
                });
              },
              icon: const Icon(Icons.casino_outlined, size: 18),
              label: const Text('Generate one'),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
