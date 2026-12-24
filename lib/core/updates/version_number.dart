/// Numéro d'une version publiée, `x.y.z`.
class VersionNumber implements Comparable<VersionNumber> {
  const VersionNumber(this.major, this.minor, this.patch);

  final int major;
  final int minor;
  final int patch;

  static final _pattern = RegExp(r'^([0-9]{1,6})\.([0-9]{1,6})\.([0-9]{1,6})$');

  /// Null pour tout autre texte, « 2.1.0-dev » compris.
  static VersionNumber? tryParse(String text) {
    final match = _pattern.firstMatch(text);
    if (match == null) return null;
    return VersionNumber(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
    );
  }

  /// Nombre par nombre : 2.10.0 est plus récente que 2.9.0 (CA-8.5-2).
  @override
  int compareTo(VersionNumber other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  bool operator >(VersionNumber other) => compareTo(other) > 0;

  @override
  bool operator ==(Object other) =>
      other is VersionNumber && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}
