/// Shared text normalization helpers used by money, intent, reminder, and
/// transliteration modules.
abstract final class TextNormalizer {
  static const _devanagariDigits = '०१२३४५६७८९';

  /// Converts Devanagari digits (`०`–`९`) to ASCII (`0`–`9`).
  static String toAsciiDigits(String input) {
    var out = input;
    for (var i = 0; i < _devanagariDigits.length; i++) {
      out = out.replaceAll(_devanagariDigits[i], '$i');
    }
    return out;
  }

  /// Marks `[first, last]` inclusive as consumed in [used].
  static void markRange(List<bool> used, int first, int last) {
    for (var i = first; i <= last; i++) {
      if (i >= 0 && i < used.length) used[i] = true;
    }
  }

  /// True when [phraseParts] matches [words] starting at [start] without
  /// touching already-consumed tokens.
  static bool matchesPhrase(
    List<String> words,
    List<bool> used,
    int start,
    List<String> phraseParts,
  ) {
    if (start < 0 || start + phraseParts.length > words.length) return false;
    for (var j = 0; j < phraseParts.length; j++) {
      if (used[start + j] || words[start + j] != phraseParts[j]) return false;
    }
    return true;
  }
}
