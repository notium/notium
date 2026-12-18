import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/voice.dart';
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
  const VoicePlayerTile({super.key, required this.file, required this.player});

  final File file;
  final VoicePlayer Function() player;

  @override
  State<VoicePlayerTile> createState() => _VoicePlayerTileState();
}

class _VoicePlayerTileState extends State<VoicePlayerTile> {
  VoicePlayer? _player;
  StreamSubscription<VoicePlayback>? _sub;
  VoicePlayback _state = const VoicePlayback();
  bool _started = false;

  Future<void> _toggle() async {
    final player = _player ??= widget.player();
    _sub ??= player.playback.listen((state) {
      if (mounted) setState(() => _state = state);
    });
    if (_state.playing) {
      await player.pause();
    } else if (_started) {
      await player.resume();
    } else {
      _started = true;
      await player.play(widget.file);
    }
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    unawaited(_player?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (!widget.file.existsSync()) {
      return Row(
        children: [
          const Icon(Icons.mic_off_outlined),
          const SizedBox(width: 8),
          Flexible(child: Text(l10n.voiceNotFound)),
        ],
      );
    }
    final duration = _state.duration;
    final total = duration?.inMilliseconds ?? 0;
    final position = _state.position.inMilliseconds.clamp(0, total);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          IconButton(
            key: ValueKey('voice-play-${widget.file.path}'),
            tooltip: _state.playing ? l10n.voicePause : l10n.voicePlay,
            icon: Icon(_state.playing ? Icons.pause : Icons.play_arrow),
            onPressed: _toggle,
          ),
          Expanded(
            child: Slider(
              value: total == 0 ? 0 : position / total,
              onChanged: total == 0 || _player == null || !_player!.canSeek
                  ? null
                  : (v) => _player!.seek(
                      Duration(milliseconds: (v * total).round()),
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Text(
              duration == null
                  ? formatVoiceDuration(_state.position)
                  : '${formatVoiceDuration(_state.position)} / '
                        '${formatVoiceDuration(duration)}',
            ),
          ),
        ],
      ),
    );
  }
}
