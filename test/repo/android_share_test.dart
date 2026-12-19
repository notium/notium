// Partage natif du PDF d'une note sous Android (demande de Bertrand du
// 19/12/2026) : le canal, le FileProvider et ses chemins doivent concorder.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/note_sharing.dart';

void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml')
      .readAsStringSync();
  final activity = File(
    'android/app/src/main/kotlin/org/notium/notium/MainActivity.kt',
  ).readAsStringSync();

  test('MainActivity répond sur le canal de AndroidNoteSharing', () {
    expect(activity, contains('"${AndroidNoteSharing.channel.name}"'));
    expect(activity, contains('"sharePdf"'));
    expect(activity, contains('Intent.ACTION_SEND'));
    expect(activity, contains('"application/pdf"'));
    expect(activity, contains('FLAG_GRANT_READ_URI_PERMISSION'));
  });

  test('le FileProvider prête le sous-dossier share/ du cache', () {
    expect(manifest, contains('androidx.core.content.FileProvider'));
    expect(manifest, contains(r'android:authorities="${applicationId}.share"'));
    expect(activity, contains(r'"$packageName.share"'));
    expect(manifest, contains('android:exported="false"'));
    expect(manifest, contains('@xml/share_paths'));
    final paths = File('android/app/src/main/res/xml/share_paths.xml')
        .readAsStringSync();
    expect(paths, contains('<cache-path name="share" path="share/" />'));
  });
}
