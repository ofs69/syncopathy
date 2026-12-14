import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncopathy/app_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the application bundle supplies proportional and fixed-width text',
    () async {
      final manifest =
          jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
      for (final family in [AppFonts.roboto, AppFonts.mono]) {
        final entry = manifest.singleWhere((item) => item['family'] == family);
        final loader = FontLoader(family);
        for (final font in entry['fonts']) {
          loader.addFont(rootBundle.load(font['asset']));
        }
        await loader.load();
      }

      double width(String family, String text) {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(fontFamily: family, fontSize: 24),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        addTearDown(painter.dispose);
        return painter.width;
      }

      expect(
        width(AppFonts.roboto, 'WWWW'),
        greaterThan(width(AppFonts.roboto, 'iiii')),
      );
      expect(
        width(AppFonts.mono, 'WWWW'),
        closeTo(width(AppFonts.mono, 'iiii'), 0.01),
      );
    },
  );
}
