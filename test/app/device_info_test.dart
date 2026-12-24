// Ce que l'assistant de synchronisation demande à l'appareil (S13).
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/device_info.dart';

import '../fakes.dart';

void main() {
  const page = 'https://github.com/login/device';

  for (final (system, command) in [
    ('linux', ['xdg-open', page]),
    ('windows', ['rundll32.exe', 'url.dll,FileProtocolHandler', page]),
  ]) {
    test('$system : la page s\'ouvre dans le navigateur', () async {
      final started = <String>[];
      final device = DesktopDeviceInfo(
        system: system,
        start: (executable, arguments, {mode = ProcessStartMode.normal}) {
          started.addAll([executable, ...arguments]);
          // Jamais un vrai navigateur pendant les tests.
          return Process.start('true', const []);
        },
      );
      expect(await device.openPage(page), isTrue);
      expect(started, command);
    }, testOn: 'linux');
  }

  test('sans navigateur, l\'échec est rendu', () async {
    final device = DesktopDeviceInfo(
      start: (_, _, {mode = ProcessStartMode.normal}) =>
          throw const ProcessException('xdg-open', []),
    );
    expect(await device.openPage(page), isFalse);
  });

  testWidgets('Android : par MainActivity', (tester) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      AndroidDeviceInfo.channel,
      (call) async {
        calls.add(call);
        return call.method == 'openPage' ? true : 'Galaxy A54';
      },
    );
    const device = AndroidDeviceInfo();
    expect(await device.openPage(page), isTrue);
    expect(calls.single.arguments, {'url': page});
    expect(await device.name(), 'Galaxy A54');
  });

  test('la clé de Notium dev ne porte pas le même nom que celle de Notium '
      '(24/12/2026)', () async {
    expect(
      await deviceKeyTitle(FakeDevice(), channel: ''),
      'Notium, Galaxy A54',
    );
    expect(
      await deviceKeyTitle(FakeDevice(), channel: 'dev'),
      'Notium dev, Galaxy A54',
    );
  });
}
