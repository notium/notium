import 'dart:io';

import 'package:image_picker/image_picker.dart' as picker;

/// Choix d'une image à ajouter à une note (§8.3), derrière une interface
/// pour les tests et pour pouvoir changer de bibliothèque.
abstract interface class ImagePicking {
  /// Vrai si l'appareil photo est proposé (Android ; pas sur PC).
  bool get hasCamera;

  /// Rend le fichier choisi, ou null si l'utilisateur annule.
  Future<File?> pick({required bool camera});
}

/// Implémentation par `image_picker` : appareil photo ou galerie sur
/// Android, sélection de fichier sur Linux et Windows. Le fichier choisi est
/// rendu tel quel, avec toutes ses métadonnées (D-19) : seule la copie dans
/// le dépôt compresse les grandes photos JPEG (`NoteStore.addImage`).
class DeviceImagePicking implements ImagePicking {
  const DeviceImagePicking();

  @override
  bool get hasCamera => Platform.isAndroid || Platform.isIOS;

  @override
  Future<File?> pick({required bool camera}) async {
    final file = await picker.ImagePicker().pickImage(
      source: camera ? picker.ImageSource.camera : picker.ImageSource.gallery,
      requestFullMetadata: true,
    );
    return file == null ? null : File(file.path);
  }
}
