import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract final class AppFonts {
  static const roboto = 'Roboto';
  static const mono = 'Roboto Mono';

  static void registerLicenses() {
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(const [
        roboto,
      ], await rootBundle.loadString('assets/fonts/Roboto-OFL.txt'));
      yield LicenseEntryWithLineBreaks(const [
        mono,
      ], await rootBundle.loadString('assets/fonts/RobotoMono-OFL.txt'));
    });
  }
}
