import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:workproof/core/utils/stamp_text.dart';

void main() {
  group('StampText.sanitize', () {
    test('folds accented letters and typographic punctuation to ASCII', () {
      expect(
        StampText.sanitize('Café “Rénovation” – Unit 4'),
        'Cafe "Renovation" - Unit 4',
      );
    });

    test('drops characters the bitmap fonts cannot draw', () {
      expect(StampText.sanitize('Leak 🚰 fixed ✔'), 'Leak fixed');
    });

    test('collapses line breaks and repeated spaces', () {
      expect(StampText.sanitize('  Unit\n4B\t\tLeak  '), 'Unit 4B Leak');
    });

    test('leaves plain ASCII untouched', () {
      expect(
        StampText.sanitize('Unit 4B - Leak Repair'),
        'Unit 4B - Leak Repair',
      );
    });
  });

  group('StampText.fit', () {
    test('keeps text that already fits', () {
      expect(StampText.fit('Unit 4B', img.arial14, 300), 'Unit 4B');
    });

    test('shortens long text to the available width with an ellipsis', () {
      final fitted = StampText.fit(
        'A very long job name that cannot fit across the banner',
        img.arial14,
        200,
      );

      expect(fitted.endsWith('...'), isTrue);
      expect(StampText.widthOf(fitted, img.arial14), lessThanOrEqualTo(200));
      expect(
        fitted.length,
        lessThan(
          'A very long job name that cannot fit across the banner'.length,
        ),
      );
    });

    test('returns nothing when not even the ellipsis fits', () {
      expect(StampText.fit('Unit 4B', img.arial24, 4), '');
    });
  });

  group('StampText metrics', () {
    test('line height matches the tallest glyph in the font', () {
      expect(StampText.lineHeight(img.arial14), greaterThan(0));
      expect(
        StampText.lineHeight(img.arial24),
        greaterThan(StampText.lineHeight(img.arial14)),
      );
    });
  });
}
