import 'dart:math';

/// Builds names for new notes: `YYYYMMDD_HHMMSS_NNNNNN.md`, in UTC
/// (spec §8.4, D-14, D-35). A note is never renamed afterwards.
class NoteFilename {
  NoteFilename({DateTime Function()? now, Random? random})
    : _now = now ?? DateTime.now,
      _random = random ?? Random.secure();

  static final pattern = RegExp(r'^\d{8}_\d{6}_\d{6}\.md$');

  final DateTime Function() _now;
  final Random _random;

  /// [exists] tells whether a name is taken; the random part is drawn again
  /// until the name is free. Voice recordings use the same scheme with their
  /// own [extension].
  String next({
    required bool Function(String name) exists,
    String extension = '.md',
  }) {
    final t = _now().toUtc();
    final stamp =
        '${_pad(t.year, 4)}${_pad(t.month, 2)}${_pad(t.day, 2)}'
        '_${_pad(t.hour, 2)}${_pad(t.minute, 2)}${_pad(t.second, 2)}';
    while (true) {
      final name = '${stamp}_${_pad(_random.nextInt(1000000), 6)}$extension';
      if (!exists(name)) return name;
    }
  }

  static String _pad(int value, int width) =>
      value.toString().padLeft(width, '0');
}
