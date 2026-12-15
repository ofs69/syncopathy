import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store_web.dart';
import 'package:syncopathy/update_checker.dart';

class WebVersionInfo extends StatelessWidget {
  const WebVersionInfo({super.key});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      FutureBuilder<PackageInfo>(
        future: PackageInfo.fromPlatform(),
        builder: (context, snapshot) {
          final info = snapshot.data;
          return ListTile(
            title: Text(
              info == null
                  ? 'Syncopathy Web'
                  : 'Syncopathy Web v${info.version}+${info.buildNumber}',
            ),
            subtitle: const Text(
              'Reload the page to get the latest web version.',
            ),
          );
        },
      ),
      SignalBuilder(
        builder: (context) => KeyValueStore.current?.sessionOnly.value == true
            ? const ListTile(
                leading: Icon(Icons.warning_amber),
                title: Text(KeyValueStore.warning),
              )
            : const SizedBox.shrink(),
      ),
      const ListTile(
        title: Text('Release notes'),
        trailing: Icon(Icons.open_in_new),
        onTap: UpdateChecker.openReleasePage,
      ),
      const ListTile(
        title: Text('Download desktop app'),
        trailing: Icon(Icons.download),
        onTap: UpdateChecker.openDesktopDownload,
      ),
    ],
  );
}
