import 'package:signals/signals_flutter.dart';
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/player_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/player/player_backend.dart';

Future<PlayerBackend> createLanBackend({
  required ReadonlySignal<MediaFunscript?> currentlyOpen,
  required TimesourceModel timesource,
  required SettingsModel settingsModel,
  required BatteryModel batteryModel,
}) => throw UnsupportedError('Handy LAN requires a desktop listener.');
