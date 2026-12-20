import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:syncopathy/generated/constants.pb.dart';
import 'package:syncopathy/generated/handy_rpc.pb.dart';
import 'package:syncopathy/generated/messages.pb.dart';
import 'package:syncopathy/platform/key_value_store/key_value_store.dart';
import 'package:syncopathy/player/handy_firmware.dart';
import 'package:syncopathy/player/lan/handy_lan_server.dart';

class LanProblem implements Exception {
  final String message;
  const LanProblem(this.message);
  @override
  String toString() => message;
}

/// Keep the original settings across retries, even if a BLE write succeeds
/// and the connection disappears before its acknowledgement.
class HandyPairing {
  static const key = 'HandyLanPairing';
  final String id;
  final String name;
  final String host;
  final String path;
  final ServerSettings original;
  final bool restorePending;

  HandyPairing(
    this.id,
    this.name,
    this.host,
    this.path,
    this.original, {
    this.restorePending = false,
  });

  HandyPairing pendingRestore() =>
      HandyPairing(id, name, host, path, original, restorePending: true);

  ServerSettings get target => ServerSettings(
    environment: 3,
    customServerHost: host,
    customServerPort: HandyLanServer.defaultPort,
    customServerPath: path,
    customServerQuery: '',
    customServerCertificateType: 1,
  );

  static String newPath() {
    final random = Random.secure();
    final token = List.generate(
      12,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return '/handy/$token';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'host': host,
    'path': path,
    'original': base64Encode(original.writeToBuffer()),
    if (restorePending) 'restorePending': true,
  };

  static HandyPairing? fromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) return null;
    final saved = HandyPairing(
      json['id'] as String,
      json['name'] as String,
      json['host'] as String,
      json['path'] as String,
      ServerSettings.fromBuffer(base64Decode(json['original'] as String)),
      restorePending: json['restorePending'] == true,
    );
    if (saved.id.isEmpty ||
        saved.host.isEmpty ||
        !RegExp(r'^/handy/[a-f0-9]{24}$').hasMatch(saved.path)) {
      throw const FormatException('Invalid LAN pairing');
    }
    return saved;
  }

  static Future<HandyPairing?> load() async => fromJson(await KVStore.get(key));
}

typedef LanInterface = ({String name, String host});

/// Prefer the interface with the longest matching IPv4 prefix. Show the
/// alternatives too, since a VPN or virtual adapter may share a prefix.
Future<List<LanInterface>> localInterfaces(String peer) async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  final hosts = [
    for (final interface in interfaces)
      for (final address in interface.addresses)
        if (!address.isLinkLocal && !address.isLoopback)
          (name: interface.name, host: address.address),
  ];
  int ipv4(String ip) =>
      InternetAddress(ip).rawAddress.fold<int>(0, (a, b) => a * 256 + b);
  final target = ipv4(peer);
  hosts.sort(
    (a, b) => (ipv4(a.host) ^ target).compareTo(ipv4(b.host) ^ target),
  );
  if (hosts.isEmpty) {
    throw const LanProblem(
      'Connect this computer to the same network as the Handy.',
    );
  }
  return hosts;
}

class HandyOnboarding {
  final Future<Response?> Function(Request) request;
  HandyOnboarding(this.request);

  Future<Response> _read(Request rpc) async {
    final reply = await request(rpc);
    if (reply == null) {
      throw const LanProblem(
        'Bluetooth disconnected. Enable Wi-Fi + Bluetooth and try again.',
      );
    }
    if (reply.hasError()) {
      throw LanProblem(
        'The Handy rejected setup (code ${reply.error.code}). Check its firmware and connection mode.',
      );
    }
    return reply;
  }

  Future<void> verifyFirmware() async {
    final info = await request(
      Request(requestPublicInfoGet: RequestPublicInfoGet()),
    );
    verifiedHandyInfo(info);
  }

  Future<ConnectionMode> radioMode() async {
    final reply = await _read(
      Request(requestConnectionModeGet: RequestConnectionModeGet()),
    );
    return reply.responseConnectionModeGet.mode;
  }

  Future<void> setRadioMode(ConnectionMode mode) async {
    await _read(
      Request(requestConnectionModeSet: RequestConnectionModeSet(mode: mode)),
    );
  }

  Future<String?> _address() async {
    final reply = await _read(
      Request(requestWifiStatusGet: RequestWifiStatusGet()),
    );
    final wifi = reply.responseWifiStatusGet;
    final ip = InternetAddress.tryParse(wifi.apInfo.ip);
    if (wifi.state != WifiState.WIFI_STATE_CONNECTED ||
        ip == null ||
        ip.type != InternetAddressType.IPv4 ||
        ip == InternetAddress.anyIPv4) {
      return null;
    }
    return ip.address;
  }

  Future<String> wifiAddress({
    Future<bool> Function()? confirmWifi,
    bool Function()? cancelled,
  }) async {
    await verifyFirmware();
    final address = await _address();
    if (address != null) return address;
    if (confirmWifi != null) {
      final mode = await radioMode();
      if (mode == ConnectionMode.CONNECTION_MODE_BLE) {
        if (!await confirmWifi() || cancelled?.call() == true) {
          throw const LanProblem(
            'Wi-Fi setup cancelled. Server settings are unchanged.',
          );
        }
        await setRadioMode(ConnectionMode.CONNECTION_MODE_WIFI_AND_BLE);
      }
      if (mode == ConnectionMode.CONNECTION_MODE_BLE ||
          mode == ConnectionMode.CONNECTION_MODE_WIFI_AND_BLE) {
        for (var i = 0; i < 12; i++) {
          await Future<void>.delayed(const Duration(seconds: 1));
          if (cancelled?.call() == true) break;
          final address = await _address();
          if (address != null) return address;
        }
      }
    }
    throw const LanProblem(
      'Wi-Fi is offline. Check the saved network in the Handy app and retry with Wi-Fi + Bluetooth enabled.',
    );
  }

  // Only request the Production environment. Never send the saved host,
  // query or credentials over the unencrypted LAN connection.
  Future<bool> restoreOfficial({ServerSettings? expected}) async {
    final current = await readServer();
    if (current.environment ==
        ServerEnvironment.SOCKET_SERVER_ENV_PRODUCTION.value) {
      return true;
    }
    if (expected != null && !matches(current, expected)) {
      throw const LanProblem(
        'The Handy’s server changed. Check its settings before restoring.',
      );
    }
    try {
      final reply = await request(
        Request(
          requestSettingsServerSet: ServerSettings(
            environment: ServerEnvironment.SOCKET_SERVER_ENV_PRODUCTION.value,
            hasEnvironment_7: true,
          ),
        ),
      );
      if (reply == null) return false;
      if (reply.hasError()) {
        throw LanProblem(
          'The Handy rejected the server change (code ${reply.error.code}).',
        );
      }
    } on TimeoutException {
      // Check the device, as the write may have succeeded.
    }
    return (await readServer()).environment ==
        ServerEnvironment.SOCKET_SERVER_ENV_PRODUCTION.value;
  }

  Future<ServerSettings> readServer() async {
    final reply = await _read(
      Request(requestSettingsServerGet: RequestSettingsServerGet()),
    );
    if (!reply.hasResponseSettingsServerGet()) {
      throw const LanProblem(
        'Could not verify the Handy server settings. Check the connection before retrying.',
      );
    }
    return reply.responseSettingsServerGet;
  }

  static bool matches(ServerSettings a, ServerSettings b) =>
      a.environment == b.environment &&
      a.customServerHost == b.customServerHost &&
      a.customServerPort == b.customServerPort &&
      a.customServerPath == b.customServerPath &&
      a.customServerQuery == b.customServerQuery &&
      a.customServerCertificateType == b.customServerCertificateType;

  Future<void> writeAndVerify(ServerSettings settings) async {
    final payload = ServerSettings.fromBuffer(settings.writeToBuffer())
      ..hasEnvironment_7 = true
      ..hasCustomServerHost_8 = true
      ..hasCustomServerPort_9 = true
      ..hasCustomServerPath_10 = true
      ..hasCustomServerQuery_11 = true
      ..hasCustomServerCertificateType_12 = true;
    try {
      await _read(Request(requestSettingsServerSet: payload));
    } on TimeoutException {
      // The settings may already have taken effect. Read back before retrying.
    }
    if (!matches(await readServer(), settings)) {
      throw const LanProblem(
        'Could not verify the new server. Retry setup or restore the saved server.',
      );
    }
  }
}
