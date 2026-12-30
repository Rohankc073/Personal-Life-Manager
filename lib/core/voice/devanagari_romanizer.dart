import '../nlp/language_pack.dart';
import '../nlp/text_normalizer.dart';

/// Lightweight offline Devanagari-to-Roman (Hinglish) transliterator.
///
/// Reads its everyday Hinglish word lexicon from [LanguagePack.romanizerLexicon]
/// (`assets/nlp/hi_en.json`) and falls back to rule-based schwa-deletion
/// transliteration for names and rare words. English words stay untouched.
abstract final class DevanagariRomanizer {
  static final _devanagariRun = RegExp(r'[\u0900-\u097F]+');

  /// Returns true if [text] contains any Devanagari character.
  static bool hasDevanagari(String text) => _devanagariRun.hasMatch(text);

  /// Converts Devanagari words in [input] to natural Hinglish Roman spelling.
  static String transliterate(String input, {LanguagePack? pack}) {
    if (!hasDevanagari(input)) return input;
    final lexicon = (pack ?? LanguagePack.current).romanizerLexicon;
    return input.replaceAllMapped(_devanagariRun, (match) {
      final word = match.group(0)!;
      return lexicon[word] ?? _convertRun(word, lexicon);
    });
  }

  static String _convertRun(String word, Map<String, String> lexicon) {
    final out = StringBuffer();
    var start = 0;
    for (var i = 0; i < word.length; i++) {
      final ch = word[i];
      final ascii = TextNormalizer.toAsciiDigits(ch);
      if (ascii != ch) {
        if (i > start) {
          out.write(_transliterateToken(word.substring(start, i), lexicon));
        }
        out.write(ascii);
        start = i + 1;
      } else if (ch == '।' || ch == '॥') {
        if (i > start) {
          out.write(_transliterateToken(word.substring(start, i), lexicon));
        }
        out.write('.');
        start = i + 1;
      }
    }
    if (start < word.length) {
      out.write(_transliterateToken(word.substring(start), lexicon));
    }
    return out.toString();
  }

  static String _transliterateToken(String token, Map<String, String> lexicon) {
    final exact = lexicon[token];
    if (exact != null) return exact;

    final chars = token.split('');
    final n = chars.length;
    final out = <_Piece>[];
    var i = 0;
    while (i < n) {
      final ch = chars[i];
      if (i + 1 < n && chars[i + 1] == '\u093C') {
        final mapped = _nuktaConsonants['$ch\u093C'];
        if (mapped != null) {
          out.add(_Piece(mapped, _Kind.consonant));
          i += 2;
          continue;
        }
      }
      if (_consonants.containsKey(ch)) {
        out.add(_Piece(_consonants[ch]!, _Kind.consonant));
      } else if (_independentVowels.containsKey(ch)) {
        out.add(_Piece(_independentVowels[ch]!, _Kind.vowel));
      } else if (_matras.containsKey(ch)) {
        out.add(_Piece(_matras[ch]!, _Kind.matra));
      } else if (ch == '\u094D') {
        out.add(const _Piece('', _Kind.halant));
      } else if (ch == '\u0902' || ch == '\u0901') {
        out.add(const _Piece('n', _Kind.nasal));
      } else if (ch == '\u0903') {
        out.add(const _Piece('h', _Kind.nasal));
      } else if (ch != '\u093C') {
        out.add(_Piece(ch, _Kind.other));
      }
      i++;
    }

    final buf = StringBuffer();
    for (var j = 0; j < out.length; j++) {
      final p = out[j];
      if (p.kind == _Kind.halant) continue;

      if (p.kind == _Kind.nasal) {
        final next = j + 1 < out.length ? out[j + 1].text : '';
        final isLabial = const {'p', 'ph', 'b', 'bh', 'm'}.contains(next);
        buf.write(p.text == 'n' && isLabial ? 'm' : p.text);
        continue;
      }

      buf.write(p.text);
      if (p.kind != _Kind.consonant) continue;

      final next = j + 1 < out.length ? out[j + 1] : null;
      if (next == null) {
        if (out.length == 1) buf.write('a');
        continue;
      }
      if (next.kind == _Kind.matra ||
          next.kind == _Kind.halant ||
          next.kind == _Kind.vowel) {
        continue;
      }

      final prev = j > 0 ? out[j - 1] : null;
      final afterNext = j + 2 < out.length ? out[j + 2] : null;
      final prevIsVowel =
          prev != null && (prev.kind == _Kind.vowel || prev.kind == _Kind.matra);
      final nextIsSyllable =
          next.kind == _Kind.consonant &&
          afterNext != null &&
          (afterNext.kind == _Kind.matra || afterNext.kind == _Kind.vowel);
      if (j > 0 && prevIsVowel && nextIsSyllable && out.length >= 3) continue;

      buf.write('a');
    }
    return buf.toString();
  }

  static const Map<String, String> _nuktaConsonants = {
    'क़': 'q', 'ख़': 'kh', 'ग़': 'gh', 'ज़': 'z', 'ड़': 'r', 'ढ़': 'rh', 'फ़': 'f',
  };

  static const Map<String, String> _consonants = {
    'क': 'k', 'ख': 'kh', 'ग': 'g', 'घ': 'gh', 'ङ': 'ng',
    'च': 'ch', 'छ': 'chh', 'ज': 'j', 'झ': 'jh', 'ञ': 'ny',
    'ट': 't', 'ठ': 'th', 'ड': 'd', 'ढ': 'dh', 'ण': 'n',
    'त': 't', 'थ': 'th', 'द': 'd', 'ध': 'dh', 'न': 'n',
    'प': 'p', 'फ': 'ph', 'ब': 'b', 'भ': 'bh', 'म': 'm',
    'य': 'y', 'र': 'r', 'ल': 'l', 'ळ': 'l', 'व': 'v',
    'श': 'sh', 'ष': 'sh', 'स': 's', 'ह': 'h',
    'ड़': 'r', 'ढ़': 'rh',
  };

  static const Map<String, String> _independentVowels = {
    'अ': 'a', 'आ': 'aa', 'इ': 'i', 'ई': 'ee', 'उ': 'u', 'ऊ': 'oo',
    'ऋ': 'ri', 'ए': 'e', 'ऐ': 'ai', 'ओ': 'o', 'औ': 'au', 'ऑ': 'o', 'ऍ': 'e',
  };

  static const Map<String, String> _matras = {
    'ा': 'a', 'ि': 'i', 'ी': 'i', 'ु': 'u', 'ू': 'oo', 'ृ': 'ri',
    'े': 'e', 'ै': 'ai', 'ो': 'o', 'ौ': 'au', 'ॉ': 'o', 'ॅ': 'e',
  };
}

enum _Kind { consonant, vowel, matra, halant, nasal, other }

class _Piece {
  const _Piece(this.text, this.kind);
  final String text;
  final _Kind kind;
}
