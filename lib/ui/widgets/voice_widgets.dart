import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/voice.dart';
import '../../core/audio/ogg_opus_reader.dart';
import '../../l10n/app_localizations.dart';

/// Durée affichée `m:ss` (ou `h:mm:ss`).
String formatVoiceDuration(Duration d) {
  final s = d.inSeconds;
  final mm = '${(s ~/ 60) % 60}'.padLeft(d.inHours > 0 ? 2 : 1, '0');
  final ss = '${s % 60}'.padLeft(2, '0');
  return d.inHours > 0 ? '${d.inHours}:$mm:$ss' : '$mm:$ss';
}

/// Enregistre un message vocal dans [file] dès l'ouverture, sans rester
/// appuyé : pause et reprise, suppression, ou arrêt qui l'ajoute à la note
/// (demande de Bertrand du 18/12/2026). Rend true si l'enregistrement est
/// gardé ; sinon, le fichier n'existe plus.
Future<bool> showVoiceRecorder(
  BuildContext context, {
  required VoiceRecorder recorder,
  required File file,
}) async {
  final kept = await showModalBottomSheet<bool>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => VoiceRecorderSheet(recorder: recorder, file: file),
  );
  return kept ?? false;
}

class VoiceRecorderSheet extends StatefulWidget {
  const VoiceRecorderSheet({
    super.key,
    required this.recorder,
    required this.file,
  });

  final VoiceRecorder recorder;
  final File file;

  @override
  State<VoiceRecorderSheet> createState() => _VoiceRecorderSheetState();
}

class _VoiceRecorderSheetState extends State<VoiceRecorderSheet> {
  final _elapsed = Stopwatch();
  Timer? _tick;
  bool _paused = false;
  bool _busy = true;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    // Après la première image : le contexte donne alors la langue.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_start()));
  }

  Future<void> _start() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      if (!await widget.recorder.requestPermission()) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.voicePermissionDenied)),
        );
        _done = true;
        navigator.pop(false);
        return;
      }
      await widget.recorder.start(widget.file);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.voiceFailed)));
      _done = true;
      navigator.pop(false);
      return;
    }
    if (!mounted) return;
    _elapsed.start();
    _tick = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => setState(() {}),
    );
    setState(() => _busy = false);
  }

  Future<void> _togglePause() async {
    setState(() => _busy = true);
    if (_paused) {
      await widget.recorder.resume();
      _elapsed.start();
    } else {
      await widget.recorder.pause();
      _elapsed.stop();
    }
    if (mounted) {
      setState(() {
        _paused = !_paused;
        _busy = false;
      });
    }
  }

  Future<void> _finish({required bool keep}) async {
    setState(() => _busy = true);
    _elapsed.stop();
    _tick?.cancel();
    var kept = keep;
    try {
      if (keep) {
        await widget.recorder.stop();
      } else {
        await widget.recorder.cancel();
      }
    } catch (_) {
      kept = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).voiceFailed)),
        );
      }
    }
    if (!kept && widget.file.existsSync()) widget.file.deleteSync();
    _done = true;
    if (mounted) Navigator.of(context).pop(kept);
  }

  @override
  void dispose() {
    _tick?.cancel();
    // Fermée autrement (retour système) : rien n'est gardé.
    if (!_done) unawaited(widget.recorder.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) unawaited(_finish(keep: false));
      },
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _paused ? Icons.pause_circle_outline : Icons.mic,
                    color: _paused ? null : Colors.redAccent,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    formatVoiceDuration(_elapsed.elapsed),
                    key: const Key('voice-elapsed'),
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(_paused ? l10n.voicePaused : l10n.voiceRecording),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    key: const Key('voice-delete'),
                    tooltip: l10n.voiceDelete,
                    iconSize: 32,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _busy ? null : () => _finish(keep: false),
                  ),
                  IconButton(
                    key: const Key('voice-pause'),
                    tooltip: _paused ? l10n.voiceResume : l10n.voicePause,
                    iconSize: 32,
                    icon: Icon(_paused ? Icons.mic : Icons.pause),
                    onPressed: _busy ? null : _togglePause,
                  ),
                  IconButton.filled(
                    key: const Key('voice-stop'),
                    tooltip: l10n.voiceStop,
                    iconSize: 32,
                    style: IconButton.styleFrom(
                      backgroundColor: NotiumColors.accent,
                    ),
                    icon: const Icon(Icons.stop),
                    onPressed: _busy ? null : () => _finish(keep: true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lecteur d'un enregistrement vocal dans la vue de la note : lecture,
/// pause, position.
class VoicePlayerTile extends StatefulWidget {
  const VoicePlayerTile({
    super.key,
    required this.file,
    required this.player,
    this.compact = false,
    this.onControlPressed,
  });

  final File file;
  final VoicePlayer Function() player;

  /// Reçoit true quand un bouton ou la barre est appuyé, false au relâchement.
  final ValueChanged<bool>? onControlPressed;

  /// Version d'une ligne pour les cartes de la liste : lecture, barre et
  /// temps, sans les sauts de 10 s.
  final bool compact;

  @override
  State<VoicePlayerTile> createState() => _VoicePlayerTileState();
}

class _VoicePlayerTileState extends State<VoicePlayerTile> {
  static const _jump = Duration(seconds: 10);

  VoicePlayer? _player;
  StreamSubscription<VoicePlayback>? _sub;
  bool _playing = false;

  /// Vrai entre le début d'une lecture et sa fin : [VoicePlayer.resume]
  /// suffit alors. Après la fin, une nouvelle lecture repart de [_position]
  /// (bug signalé par Bertrand le 18/12/2026 : la relecture était sans
  /// effet).
  bool _loaded = false;
  Duration _position = Duration.zero;
  Duration? _duration;

  /// Position de la barre pendant qu'on la fait glisser (0 à 1).
  double? _dragging;

  @override
  void initState() {
    super.initState();
    // Durée affichée avant la lecture, pour pouvoir viser un moment précis.
    _duration = oggOpusDuration(widget.file);
  }

  VoicePlayer _ensurePlayer() {
    final player = _player ??= widget.player();
    _sub ??= player.playback.listen(_onPlayback);
    return player;
  }

  void _onPlayback(VoicePlayback state) {
    if (!mounted) return;
    setState(() {
      _playing = state.playing;
      if (state.completed) {
        _loaded = false;
        _position = Duration.zero;
      } else {
        _position = state.position;
      }
      if (state.duration != null && state.duration! > Duration.zero) {
        _duration = state.duration;
      }
    });
  }

  Future<void> _toggle() async {
    final player = _ensurePlayer();
    if (_playing) {
      await player.pause();
    } else if (_loaded) {
      await player.resume();
    } else {
      final duration = _duration;
      final from = duration != null && _position >= duration
          ? Duration.zero
          : _position;
      _loaded = true;
      await player.play(widget.file, from: from);
    }
  }

  Future<void> _seekTo(Duration target) async {
    final duration = _duration;
    if (target < Duration.zero) target = Duration.zero;
    if (duration != null && target > duration) target = duration;
    setState(() => _position = target);
    if (_loaded) await _player?.seek(target);
  }

  bool _pressed = false;

  void _setPressed(bool pressed) {
    if (_pressed == pressed) return;
    _pressed = pressed;
    widget.onControlPressed?.call(pressed);
  }

  /// Un bouton ou la barre, dont l'appui est signalé.
  Widget _control(Widget child) => Listener(
    onPointerDown: (_) => _setPressed(true),
    onPointerUp: (_) => _setPressed(false),
    onPointerCancel: (_) => _setPressed(false),
    child: child,
  );

  @override
  void dispose() {
    _setPressed(false);
    unawaited(_sub?.cancel());
    unawaited(_player?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final path = widget.file.path;
    if (!widget.file.existsSync()) {
      return Row(
        children: [
          const Icon(Icons.mic_off_outlined),
          const SizedBox(width: 8),
          Flexible(child: Text(l10n.voiceNotFound)),
        ],
      );
    }
    final duration = _duration;
    final total = duration?.inMilliseconds ?? 0;
    final position = _position.inMilliseconds.clamp(0, total);
    final shown = _dragging == null
        ? _position
        : Duration(milliseconds: (_dragging! * total).round());
    final bar = SliderTheme(
      // Piste visible sur le gris des cartes.
      data: SliderTheme.of(context).copyWith(
        activeTrackColor: NotiumColors.accent,
        inactiveTrackColor: Colors.white24,
        thumbColor: NotiumColors.accent,
        overlayShape: widget.compact ? SliderComponentShape.noOverlay : null,
      ),
      child: _control(
        Slider(
          key: ValueKey('voice-seek-$path'),
          value: _dragging ?? (total == 0 ? 0 : position / total),
          onChanged: total == 0 ? null : (v) => setState(() => _dragging = v),
          onChangeEnd: total == 0
              ? null
              : (v) {
                  setState(() => _dragging = null);
                  unawaited(
                    _seekTo(Duration(milliseconds: (v * total).round())),
                  );
                },
        ),
      ),
    );
    final play = _control(
      IconButton(
        key: ValueKey('voice-play-$path'),
        tooltip: _playing ? l10n.voicePause : l10n.voicePlay,
        icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
        onPressed: _toggle,
      ),
    );
    if (widget.compact) {
      // Sur une carte étroite : le temps écoulé pendant la lecture, sinon la
      // durée.
      final time = _loaded || shown > Duration.zero || duration == null
          ? shown
          : duration;
      return Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Row(
          children: [
            play,
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context)
                    .copyWith(overlayShape: SliderComponentShape.noOverlay),
                child: bar,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatVoiceDuration(time),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      );
    }
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 16, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            bar,
            Row(
              children: [
                _control(
                  IconButton(
                    key: ValueKey('voice-back-$path'),
                    tooltip: l10n.voiceBack,
                    icon: const Icon(Icons.replay_10),
                    onPressed: () => _seekTo(_position - _jump),
                  ),
                ),
                play,
                _control(
                  IconButton(
                    key: ValueKey('voice-forward-$path'),
                    tooltip: l10n.voiceForward,
                    icon: const Icon(Icons.forward_10),
                    onPressed: () => _seekTo(_position + _jump),
                  ),
                ),
                const Spacer(),
                Text(
                  duration == null
                      ? formatVoiceDuration(shown)
                      : '${formatVoiceDuration(shown)} / '
                            '${formatVoiceDuration(duration)}',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
