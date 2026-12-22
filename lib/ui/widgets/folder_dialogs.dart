import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../l10n/app_localizations.dart';

/// Chemin du dossier [name] dans [parent] ('' pour la racine).
String folderPath(String parent, String name) =>
    parent.isEmpty ? name : '$parent/$name';

/// Nom affiché d'un dossier : son dernier élément.
String folderName(String folder) => folder.split('/').last;

/// Dossier parent de [folder], '' pour un dossier de premier niveau.
String folderParent(String folder) {
  final slash = folder.lastIndexOf('/');
  return slash < 0 ? '' : folder.substring(0, slash);
}

/// Message d'erreur pour le nom [name] d'un dossier de [parent], ou null s'il
/// est valable. [existing] liste les dossiers existants ; [current] est le
/// dossier renommé, qui peut garder son nom.
String? folderNameError(
  AppLocalizations l10n,
  String name, {
  required String parent,
  required List<String> existing,
  String? current,
}) {
  final trimmed = name.trim();
  if (trimmed.isEmpty ||
      trimmed.startsWith('.') ||
      trimmed.contains(RegExp(r'[/\\:*?"<>|]'))) {
    return l10n.foldersNameInvalid;
  }
  // Android et Windows ne distinguent pas toujours les majuscules.
  final path = folderPath(parent, trimmed).toLowerCase();
  if (existing.any((f) => f.toLowerCase() == path && f != current)) {
    return l10n.foldersNameTaken;
  }
  return null;
}

/// Demande le nom d'un dossier de [parent]. Rend le nom, sans espaces autour,
/// ou null si l'utilisateur annule.
Future<String?> askFolderName(
  BuildContext context, {
  required String title,
  required String action,
  required String parent,
  String initial = '',
  String? current,
}) {
  final existing = NotesScope.read(context).folders;
  return showDialog<String>(
    context: context,
    builder: (_) => _FolderNameDialog(
      title: title,
      action: action,
      parent: parent,
      initial: initial,
      current: current,
      existing: existing,
    ),
  );
}

class _FolderNameDialog extends StatefulWidget {
  const _FolderNameDialog({
    required this.title,
    required this.action,
    required this.parent,
    required this.initial,
    required this.current,
    required this.existing,
  });

  final String title;
  final String action;
  final String parent;
  final String initial;
  final String? current;
  final List<String> existing;

  @override
  State<_FolderNameDialog> createState() => _FolderNameDialogState();
}

class _FolderNameDialogState extends State<_FolderNameDialog> {
  late final _name = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = AppLocalizations.of(context);
    final error = folderNameError(
      l10n,
      _name.text,
      parent: widget.parent,
      existing: widget.existing,
      current: widget.current,
    );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(_name.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key('folder-name-field'),
        controller: _name,
        autofocus: true,
        decoration: InputDecoration(
          labelText: l10n.foldersNameLabel,
          errorText: _error,
          errorMaxLines: 3,
        ),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const Key('folder-name-confirm'),
          onPressed: _submit,
          child: Text(widget.action),
        ),
      ],
    );
  }
}

/// Fait choisir un dossier de destination, la racine comprise (''). [current]
/// est signalé dans la liste ; null si les notes à déplacer viennent de
/// plusieurs dossiers. Rend null si l'utilisateur annule.
Future<String?> pickFolder(
  BuildContext context, {
  required String? current,
  String? title,
}) {
  final l10n = AppLocalizations.of(context);
  final folders = NotesScope.read(context).folders;
  return showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(title ?? l10n.editorMoveTitle),
      children: [
        for (final folder in ['', ...folders])
          SimpleDialogOption(
            key: ValueKey('pick-folder-$folder'),
            onPressed: () => Navigator.of(context).pop(folder),
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                start: folder.isEmpty ? 0 : 16.0 * folder.split('/').length,
              ),
              child: Row(
                children: [
                  Icon(
                    folder == current ? Icons.folder_open : Icons.folder,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      folder.isEmpty ? l10n.foldersRoot : folderName(folder),
                      style: folder == current
                          ? const TextStyle(fontWeight: FontWeight.bold)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
