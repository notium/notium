import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../app/note_sharing.dart';
import '../../app/notes_controller.dart';
import '../../core/notes/note_preview.dart';
import '../../l10n/app_localizations.dart';
import '../note_pdf.dart';

/// Menu ⋮ › Partager (S03, S04) : le rendu de la note en PDF, confié au
/// partage natif sous Android, exporté dans `~/notium` sur PC avec un
/// message et une notification pour ouvrir le dossier (demande de Bertrand
/// du 19/12/2026).
///
/// [text] est la note entière (en-tête YAML compris), [body] le Markdown à
/// rendre.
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
  final view = View.of(context);
  File? imageFile(String src) => notes.imageFile(src, notePath: notePath);
  final title = notePreview(text).split('\n').first.trim();
  try {
    final pdf = await renderPdf(
      view: view,
      title: title,
      images: [
        for (final src in markdownImageSources(body))
          if (imageFile(src) case final file? when file.existsSync())
            FileImage(file),
      ],
      content: NotePaper(
        text: body,
        imageFile: imageFile,
        voiceLabel: l10n.shareVoiceNote,
        missingImageLabel: l10n.imageNotFound,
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
          duration: const Duration(seconds: 8),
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
