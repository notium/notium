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

/// Lecture d'un enregistrement vocal : pause, sauts et retour au début une
/// fois lu jusqu'au bout.
abstract interface class VoicePlayer {
  /// Position et durée, mises à jour pendant la lecture.
  Stream<VoicePlayback> get playback;

  /// Lit [file] à partir de [from], y compris un enregistrement déjà lu
  /// jusqu'au bout (bug signalé par Bertrand le 18/12/2026).
  Future<void> play(File file, {Duration from = Duration.zero});

  Future<void> pause();

  /// Reprend après [pause].
  Future<void> resume();

  /// Va à [position], en lecture comme en pause.
  Future<void> seek(Duration position);

  Future<void> dispose();
}

class VoicePlayback {
  const VoicePlayback({
    this.playing = false,
    this.position = Duration.zero,
    this.duration,
    this.completed = false,
  });

  final bool playing;
  final Duration position;

  /// Durée totale, si elle est connue.
  final Duration? duration;

  /// Vrai quand la lecture est allée jusqu'au bout.
  final bool completed;
}

/// Les deux services vocaux, injectés dans l'éditeur (comme le choix des
/// images) pour être remplacés dans les tests.
class VoiceServices {
  const VoiceServices({required this.recorder, required this.player});

  final VoiceRecorder Function() recorder;
  final VoicePlayer Function() player;
}
