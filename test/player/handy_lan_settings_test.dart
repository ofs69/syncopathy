@TestOn('vm')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals.dart';
import 'package:syncopathy/generated/handy_rpc.pb.dart' show ServerSettings;
import 'package:syncopathy/model/battery_model.dart';
import 'package:syncopathy/model/settings_model.dart';
import 'package:syncopathy/model/timesource_model.dart';
import 'package:syncopathy/player/handy_firmware.dart';
import 'package:syncopathy/player/lan/handy_lan_backend.dart';
import 'package:syncopathy/player/lan/handy_lan_pairing.dart';
import 'package:syncopathy/player/lan/handy_lan_settings.dart';
import '../support/fake_playback_session.dart';

void main() {
  for (final width in [264.0, 320.0, 480.0, 960.0]) {
    testWidgets('LAN setup and recovery controls fit at $width', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final backend = HandyLanBackend(
        currentlyOpen: signal(null),
        timesource: TimesourceModel.fromSession(signal(FakePlaybackSession())),
        settingsModel: SettingsModel(),
        batteryModel: BatteryModel(),
        saved: null,
      );
      addTearDown(backend.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: HandyLanSettings(backend)),
          ),
        ),
      );
      expect(find.text('Find Handy'), findsOneWidget);
      expect(find.text(handyFirmwareRequirement), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text(handyFirmwareRequirement)).dy,
        lessThan(tester.getTopLeft(find.text('Find Handy')).dy),
      );
      final setup = tester.getRect(find.text('Pair your Handy'));
      final heading = tester.getRect(find.text('On disconnect or exit'));
      final options = tester.getRect(find.byType(SegmentedButton<bool>));
      expect(
        tester.getTopLeft(find.text(handyFirmwareRequirement)).dx,
        setup.left,
      );
      expect(options.left, heading.left);
      if (width == 960) {
        expect(heading.top, setup.top);
        expect(heading.left, greaterThan(setup.right));
      } else {
        expect(heading.left, setup.left);
        expect(
          heading.top,
          greaterThan(tester.getBottomLeft(find.text('Find Handy')).dy),
        );
      }
      expect(find.text('Stay local'), findsOneWidget);
      expect(find.text('Return to cloud'), findsOneWidget);
      expect(find.textContaining('For a dynamic IP'), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
      final help = find.byTooltip('How to restore the official server');
      expect(help, findsOneWidget);
      expect(find.textContaining('Handy Onboarding'), findsNothing);
      final result = confirmLanPairing(
        tester.element(find.byType(HandyLanSettings)),
        name: 'Handy',
        id: 'fixture',
        peer: '192.168.0.4',
        interfaces: [
          (name: 'Wireless network adapter', host: '192.168.0.5'),
          (name: 'Ethernet', host: '192.168.123.234'),
        ],
        action: LanAction.pair,
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(handyFirmwareRequirement),
        ),
        findsNothing,
      );
      expect(find.text('Pair with Syncopathy'), findsOneWidget);
      expect(find.text('This computer’s IP and port'), findsOneWidget);
      final address = find.text('192.168.0.5:8845');
      expect(address, findsOneWidget);
      await tester.ensureVisible(address);
      await tester.tap(address);
      await tester.pumpAndSettle();
      expect(find.text('Wireless network adapter'), findsOneWidget);
      await tester.tap(find.text('Ethernet'));
      await tester.pumpAndSettle();
      expect(find.text('192.168.123.234:8845'), findsOneWidget);
      expect(find.text('Ethernet'), findsNothing);
      expect(find.textContaining('different port'), findsOneWidget);
      final pairingHelp = find.descendant(
        of: find.byType(AlertDialog),
        matching: help,
      );
      await tester.ensureVisible(pairingHelp);
      await tester.tap(pairingHelp);
      await tester.pumpAndSettle();
      expect(find.textContaining('Handy Onboarding'), findsOneWidget);
      expect(
        find.text('Set Server Environment to Production.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Handy Onboarding'), findsNothing);
      expect(find.text('Pair and connect'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await result, isNull);
      backend.pairing.value = HandyPairing(
        'fixture',
        'Handy',
        '192.168.0.5',
        HandyPairing.newPath(),
        ServerSettings(),
      );
      await tester.pump();
      expect(find.text('Restore cloud now'), findsOneWidget);
      expect(find.text('Update pairing'), findsOneWidget);
      expect(find.text(handyFirmwareRequirement), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text(handyFirmwareRequirement)).dy,
        lessThan(tester.getTopLeft(find.text('Update pairing')).dy),
      );
      expect(
        find.text('Handy · Syncopathy at 192.168.0.5:8845'),
        findsOneWidget,
      );
      expect(find.textContaining('Select Update pairing if'), findsOneWidget);
      backend.phase.value = LanPhase.waiting;
      await tester.pump();
      expect(find.text('Stop listening'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
