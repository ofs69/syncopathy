import 'package:material_ui/material_ui.dart';
import 'package:syncopathy/helper/extensions.dart';

const int maxConcurrentProcess = 4;

/// Battery percentage below which the indicator turns red.
const int lowBatteryThreshold = 20;

const double speedNormalizationValue = 0.4;

/// Holds a dense field's icons to the height the field lays its text out for.
///
/// Left at their defaults, `prefixIcon` and `suffixIcon` carry a 48px minimum.
/// That sets the height of the whole field while `isDense` lays the text out
/// for a 32px one, so the 16px surplus lands under the text and it rides 8px
/// above the centre, visibly higher than the icon beside it.
const BoxConstraints denseFieldIconBox = BoxConstraints(
  minWidth: 36,
  minHeight: 36,
);

Color get favoriteColor => Colors.amber.shade600;
Color get dislikeColor => Colors.lightBlue.shade500;
Color get successColor => Colors.green.shade500;

/// Home Mode parked the device on its own, because playback paused. A cool
/// tone so it never reads as the deliberate green of a park the user chose.
Color get autoHomeColor => Colors.lightBlue.shade400;

/// Manual control has the device. Warm, against the blues and greens of what
/// happens by itself, because it means the user is the one moving it.
Color get manualColor => Colors.orange.shade400;

BoxDecoration stdBoxShadow() => BoxDecoration(
  color: Colors.transparent,
  boxShadow: [
    BoxShadow(
      color: Colors.black.withAlphaF(0.50),
      blurRadius: 60,
      spreadRadius: 0,
    ),
  ],
);

const List<Color> heatmapColorsBase = [
  Color(0xFF64B5F6), // Colors.blue.shade300,
  Color(0xFF4CAF50), // Colors.green.shade500,
  Color(0xFFFFEB3B), //  Colors.yellow.shade500,
  Color(0xFFE53935), // Colors.red.shade600,
];

const List<Color> heatmapColors = [Colors.transparent, ...heatmapColorsBase];
const List<Color> heatmapGraphColors = [
  Color(0xFF424242), // Colors.grey.shade800
  ...heatmapColorsBase,
];

double remapWithClamp(double value, double x, double y) {
  double result = x + (value * (y - x) / 100);
  return result.clamp(x, y);
}
