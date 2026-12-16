import 'package:image/image.dart' as img;

/// Text handling for the burned-in photo banner.
///
/// The `image` package ships bitmap fonts that only contain glyphs for
/// printable ASCII. Anything else would be skipped or drawn as a wrong glyph,
/// so every string handed to `drawString` goes through this class first.
abstract final class StampText {
  /// Latin-1 letters and their ASCII fold, position for position.
  static const String _latinFrom =
      'ÀÁÂÃÄÅÇÈÉÊËÌÍÎÏÑÒÓÔÕÖØÙÚÛÜÝ'
      'àáâãäåçèéêëìíîïñòóôõöøùúûüýÿ';
  static const String _latinTo =
      'AAAAAACEEEEIIIINOOOOOOUUUUY'
      'aaaaaaceeeeiiiinoooooouuuuy';

  /// Typographic characters with an ASCII equivalent.
  static const Map<String, String> _replacements = {
    'ß': 'ss',
    '’': "'",
    '‘': "'",
    '“': '"',
    '”': '"',
    '–': '-',
    '—': '-',
    '…': '...',
    '·': '-',
    '×': 'x',
    ' ': ' ',
  };

  /// Reduces [input] to a single line of printable ASCII.
  ///
  /// Line breaks and tabs become spaces, common accents are folded to their
  /// ASCII letter, typographic punctuation is replaced, and characters the
  /// bitmap fonts cannot draw (emoji, CJK, symbols) are dropped. The result may
  /// be empty when nothing was transcribable.
  static String sanitize(String input) {
    final buffer = StringBuffer();

    for (final rune in input.runes) {
      final char = String.fromCharCode(rune);
      final replacement = _replacements[char];
      if (replacement != null) {
        buffer.write(replacement);
        continue;
      }
      if (rune == 0x09 || rune == 0x0A || rune == 0x0D) {
        buffer.write(' ');
        continue;
      }
      if (rune >= 0x20 && rune <= 0x7E) {
        buffer.write(char);
        continue;
      }
      final index = _latinFrom.indexOf(char);
      if (index != -1) buffer.write(_latinTo[index]);
      // Anything else has no printable ASCII form: writing a placeholder would
      // put characters on the photo that the contractor never typed.
    }

    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Rendered width of [text] in pixels, matching `drawString`'s advance.
  static int widthOf(String text, img.BitmapFont font) {
    var width = 0;
    for (final rune in text.runes) {
      width += _advance(String.fromCharCode(rune), font);
    }
    return width;
  }

  /// Height of one rendered line, matching `drawString`'s line advance.
  static int lineHeight(img.BitmapFont font) {
    var height = 0;
    for (final character in font.characters.values) {
      final glyphHeight = character.height + character.yOffset;
      if (glyphHeight > height) height = glyphHeight;
    }
    return height > 0 ? height : font.lineHeight;
  }

  /// [text] shortened with a trailing `...` so it renders within [maxWidth].
  ///
  /// Returns [text] unchanged when it already fits, and an empty string when
  /// not even the ellipsis fits.
  static String fit(String text, img.BitmapFont font, int maxWidth) {
    if (maxWidth <= 0) return '';
    if (widthOf(text, font) <= maxWidth) return text;

    const ellipsis = '...';
    final budget = maxWidth - widthOf(ellipsis, font);
    if (budget <= 0) return '';

    final buffer = StringBuffer();
    var width = 0;
    for (final rune in text.runes) {
      final char = String.fromCharCode(rune);
      final advance = _advance(char, font);
      if (width + advance > budget) break;
      buffer.write(char);
      width += advance;
    }

    final kept = buffer.toString().trimRight();
    return kept.isEmpty ? '' : '$kept$ellipsis';
  }

  /// Advance of one character; mirrors how `drawString` measures unknown ones.
  static int _advance(String char, img.BitmapFont font) {
    if (char.isEmpty) return 0;
    final glyph = font.characters[char.codeUnitAt(0)];
    return glyph?.xAdvance ?? font.base ~/ 2;
  }
}
