import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/note_sharing.dart';
import '../../app/notes_controller.dart';
import '../../core/notes/note_preview.dart';
import '../../core/notes/note_voices.dart';
import '../../core/pdf/note_pdf.dart';
import '../../l10n/app_localizations.dart';

/// Sources des images d'une note Markdown, dans l'ordre.
List<String> markdownImageSources(String text) => [
  for (final m in RegExp(
    r'!\[[^\]]*\]\(\s*(?:<([^>]*)>|([^)\s]*))',
  ).allMatches(text))
    m[1] ?? m[2]!,
];

/// Durée du message « PDF enregistré dans … » sur PC.
const shareMessageDuration = Duration(seconds: 5);

/// Menu ⋮ › Partager (S03, S04) : la note en PDF texte, avec ses images et
/// ses enregistrements vocaux joints, confiée au partage natif sous Android,
/// exportée dans `~/notium` sur PC avec un message et une notification pour
/// ouvrir le dossier (demande de Bertrand du 19/12/2026).
///
/// [text] est la note entière (en-tête YAML compris), [body] le Markdown à
/// mettre en PDF.
Future<void> shareNote(
  BuildContext context, {
  required String text,
  required String body,
  required String? notePath,
  required NoteSharing sharing,
}) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final notes = NotesScope.read(context);
  final title = notePreview(text).split('\n').first.trim();
  final labels = NotePdfLabels(
    voice: l10n.shareVoiceNote,
    missingImage: l10n.imageNotFound,
    missingVoice: l10n.shareVoiceMissing,
  );
  try {
    final fonts = NotePdfFonts(
      text: await rootBundle.load('fonts/text/app-text-regular.ttf'),
      italic: await rootBundle.load('fonts/text/app-text-italic.ttf'),
      code: await rootBundle.load('fonts/code/app-code-regular.ttf'),
    );
    final images = <String, Uint8List>{};
    for (final src in markdownImageSources(body)) {
      final file = notes.imageFile(src, notePath: notePath);
      if (file != null && file.existsSync()) {
        images[notePdfImageKey(src)] = await file.readAsBytes();
      }
    }
    final voices = <String, NotePdfFile>{};
    for (final m in NoteVoices.link.allMatches(body)) {
      final file = notes.voiceFile(m[1]!);
      if (file != null && file.existsSync()) {
        voices[m[1]!] = NotePdfFile(
          file.uri.pathSegments.last,
          await file.readAsBytes(),
        );
      }
    }
    // Hors du fil de l'interface : une longue note ou de grandes images
    // ne figent pas l'écran.
    final pdf = await Isolate.run(
      () => buildNotePdf(
        body: body,
        title: title,
        fonts: fonts,
        labels: labels,
        images: images,
        voices: voices,
      ),
    );
    final outcome = await sharing.share(
      pdf,
      pdfFileName(title),
      ShareTexts(
        chooserTitle: l10n.shareChooserTitle,
        notificationTitle: l10n.shareNotificationTitle,
        notificationBody: l10n.shareNotificationBody,
        openFolder: l10n.shareOpenFolder,
      ),
    );
    if (outcome case ExportedToFolder(:final file)) {
      messenger.showSnackBar(
        SnackBar(
          key: const Key('share-exported'),
          // Disparaît après 5 secondes, même avec son bouton (bug signalé
          // par Bertrand le 19/12/2026 : il restait affiché).
          duration: shareMessageDuration,
          persist: false,
          content: Text(l10n.shareExported(file.path)),
          action: SnackBarAction(
            label: l10n.shareOpenFolder,
            onPressed: () => sharing.reveal(file),
          ),
        ),
      );
    }
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.shareFailed)));
  }
}
