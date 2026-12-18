import 'dart:async';
import 'dart:io';

/// Enregistrement d'un message vocal dans un fichier (demande de Bertrand du
/// 18/12/2026). Les écrans ne dépendent que de cette interface : le format
/// et la bibliothèque derrière peuvent changer.
abstract interface class VoiceRecorder {
  /// Extension des fichiers produits, point compris (`.ogg`).
  String get extension;

  /// Faux si la plateforme ne sait pas enregistrer : le bouton est masqué.
  Future<bool> isAvailable();

  /// Demande l'accès au micro si besoin ; rend false s'il est refusé.
  Future<bool> requestPermission();

  /// Commence à enregistrer dans [file].
  Future<void> start(File file);

  Future<void> pause();

  Future<void> resume();

  /// Termine l'enregistrement : le fichier est complet.
  Future<void> stop();

  /// Abandonne l'enregistrement et supprime le fichier.
  Future<void> cancel();
}

/// Lecture d'un enregistrement vocal, avec pause.
abstract interface class VoicePlayer {
  /// Position et durée connues, mises à jour pendant la lecture.
  Stream<VoicePlayback> get playback;

  Future<void> play(File file);

  Future<void> pause();

  Future<void> resume();

  /// Faux si [seek] est sans effet (Linux).
  bool get canSeek;

  Future<void> seek(Duration position);

  Future<void> dispose();
}

class VoicePlayback {
  const VoicePlayback({
    this.playing = false,
    this.position = Duration.zero,
    this.duration,
  });

  final bool playing;
  final Duration position;

  /// Durée totale, inconnue avant le début de la lecture.
  final Duration? duration;
}

/// Les deux services vocaux, injectés dans l'éditeur (comme le choix des
/// images) pour être remplacés dans les tests.
class VoiceServices {
  const VoiceServices({required this.recorder, required this.player});

  final VoiceRecorder Function() recorder;
  final VoicePlayer Function() player;
}
