import 'dart:io';

import 'package:flutter/services.dart';

import 'note_sharing.dart' show StartProcess;

/// Ce que l'assistant de synchronisation (S13) demande à l'appareil.
abstract interface class DeviceInfo {
  /// Ouvre [url] dans le navigateur. Rend false si c'est impossible.
  Future<bool> openPage(String url);

  /// Nom de l'appareil, pour reconnaître sa clé chez l'hébergeur.
  Future<String> name();
}

DeviceInfo currentDeviceInfo() =>
    Platform.isAndroid ? const AndroidDeviceInfo() : const DesktopDeviceInfo();

/// Android : par MainActivity.
class AndroidDeviceInfo implements DeviceInfo {
  const AndroidDeviceInfo();

  static const channel = MethodChannel('org.notium.notium/device');

  @override
  Future<bool> openPage(String url) async {
    try {
      return await channel.invokeMethod<bool>('openPage', {'url': url}) ??
          false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<String> name() async {
    try {
      return await channel.invokeMethod<String>('deviceName') ?? 'Android';
    } on PlatformException {
      return 'Android';
    }
  }
}

/// Linux et Windows : par le navigateur du système.
class DesktopDeviceInfo implements DeviceInfo {
  const DesktopDeviceInfo({this.start = _startProcess, this.system});

  final StartProcess start;

  /// Système simulé dans les tests.
  final String? system;

  @override
  Future<bool> openPage(String url) async {
    final (command, arguments) = switch (system ?? Platform.operatingSystem) {
      'windows' => ('rundll32.exe', ['url.dll,FileProtocolHandler', url]),
      'macos' => ('open', [url]),
      _ => ('xdg-open', [url]),
    };
    try {
      await start(command, arguments, mode: ProcessStartMode.detached);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String> name() async => Platform.localHostname;
}

Future<Process> _startProcess(
  String executable,
  List<String> arguments, {
  ProcessStartMode mode = ProcessStartMode.normal,
}) => Process.start(executable, arguments, mode: mode);
