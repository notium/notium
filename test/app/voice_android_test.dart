// Enregistreur vocal d'Android : ce qu'il demande au téléphone, vu par les
// canaux de la plateforme.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/voice_device.dart';
import 'package:record/record.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const record = MethodChannel('com.llfbandit.record/messages');

  /// Appels reçus, dans l'ordre : ceux du micro et l'état annoncé à Android.
  late List<String> calls;
  late Map<Object?, Object?> config;

  /// Appel du micro qui échoue.
  String? failing;

  setUp(() {
    calls = [];
    failing = null;
    messenger
      ..setMockMethodCallHandler(record, (call) async {
        if ([
          'start',
          'pause',
          'resume',
          'stop',
          'cancel',
        ].contains(call.method)) {
          calls.add(call.method);
        }
        if (call.method == 'start') {
          config = call.arguments as Map<Object?, Object?>;
        }
        if (call.method == failing) throw PlatformException(code: 'record');
        return null;
      })
      ..setMockMethodCallHandler(AndroidVoiceRecorder.deviceChannel, (
        call,
      ) async {
        expect(call.method, 'voiceRecording');
        final arguments = call.arguments as Map<Object?, Object?>;
        expect(arguments['text'], isNotEmpty);
        calls.add('Android : ${arguments['state']}');
        return null;
      });
  });
  tearDown(() {
    messenger
      ..setMockMethodCallHandler(record, null)
      ..setMockMethodCallHandler(AndroidVoiceRecorder.deviceChannel, null);
  });

  final file = File('vocal.ogg');

  test('bug du 25/12/2026 : l\'écran s\'éteint pendant un long vocal et le son '
      'n\'est plus capturé', () async {
    final recorder = AndroidVoiceRecorder();
    await recorder.start(file);
    await recorder.pause();
    await recorder.resume();
    await recorder.stop();
    expect(calls, [
      'start',
      'Android : recording',
      'pause',
      'Android : paused',
      'resume',
      'Android : recording',
      'stop',
      'Android : stopped',
    ]);
  });

  test('bug du 25/12/2026 : le son d\'une autre application ou un casque '
      'débranché ne met pas le micro en pause', () async {
    await AndroidVoiceRecorder().start(file);
    expect(config['audioInterruption'], AudioInterruptionMode.none.index);
    expect(config['audioRouteChange'], AudioRouteChangeMode.follow.index);
  });

  test('bug du 25/12/2026 : vocal supprimé, écran et micro libérés', () async {
    final recorder = AndroidVoiceRecorder();
    await recorder.start(file);
    await recorder.cancel();
    expect(calls.last, 'Android : stopped');
  });

  for (final end in ['stop', 'cancel']) {
    test(
      'bug du 25/12/2026 : écran et micro libérés même si $end échoue',
      () async {
        final recorder = AndroidVoiceRecorder();
        await recorder.start(file);
        failing = end;
        await expectLater(
          end == 'stop' ? recorder.stop() : recorder.cancel(),
          throwsA(isA<PlatformException>()),
        );
        expect(calls.last, 'Android : stopped');
      },
    );
  }

  test('bug du 25/12/2026 : si le micro ne démarre pas, rien n\'est gardé '
      'allumé', () async {
    failing = 'start';
    await expectLater(
      AndroidVoiceRecorder().start(file),
      throwsA(isA<PlatformException>()),
    );
    expect(calls, ['start']);
  });

  test('bug du 25/12/2026 : un refus d\'Android n\'arrête pas '
      'l\'enregistrement', () async {
    messenger.setMockMethodCallHandler(
      AndroidVoiceRecorder.deviceChannel,
      (_) async => throw PlatformException(code: 'voice'),
    );
    final recorder = AndroidVoiceRecorder();
    await recorder.start(file);
    await recorder.stop();
    expect(calls, ['start', 'stop']);
  });

  test(
    'bug du 25/12/2026 : côté Android, le canal, l\'écran, le service et ses '
    'autorisations concordent',
    () {
      const main = 'android/app/src/main';
      final manifest = File('$main/AndroidManifest.xml').readAsStringSync();
      final activity = File('$main/kotlin/org/notium/notium/MainActivity.kt')
          .readAsStringSync();
      final service = File(
        '$main/kotlin/org/notium/notium/VoiceRecordingService.kt',
      ).readAsStringSync();
      expect(
        activity,
        contains('"${AndroidVoiceRecorder.deviceChannel.name}"'),
      );
      expect(activity, contains('"voiceRecording" ->'));
      expect(activity, contains('FLAG_KEEP_SCREEN_ON'));
      expect(manifest, contains('android.permission.FOREGROUND_SERVICE"'));
      expect(
        manifest,
        contains('android.permission.FOREGROUND_SERVICE_MICROPHONE"'),
      );
      expect(manifest, contains('android:name=".VoiceRecordingService"'));
      expect(manifest, contains('android:foregroundServiceType="microphone"'));
      expect(service, contains('FOREGROUND_SERVICE_TYPE_MICROPHONE'));
    },
  );
}
