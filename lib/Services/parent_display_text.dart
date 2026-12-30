/// Safe display helpers for child names that may be absent on the server.
class ParentDisplayText {
  ParentDisplayText._();

  /// Returns "<Name>'s" or "Student's" when the server has not provided a
  /// child name, so UI never renders a bare "'s ..." fragment.
  static String possessive(String rawName, {String fallback = 'Student'}) {
    final name = rawName.trim();
    if (name.isEmpty) return "$fallback's";
    if (name.endsWith("'s") || name.endsWith("s'")) return '$name';
    return "$name's";
  }
}
