import 'package:flutter_test/flutter_test.dart';
import 'package:intelli_attend_faculty/Services/parent_display_text.dart';

void main() {
  group('ParentDisplayText.possessive', () {
    test('falls back to Student when child name is missing', () {
      expect(ParentDisplayText.possessive(''), "Student's");
      expect(ParentDisplayText.possessive('   '), "Student's");
    });

    test('adds possessive s to a plain name', () {
      expect(ParentDisplayText.possessive('Aarav'), "Aarav's");
      expect(ParentDisplayText.possessive(' Aarav Boora '), "Aarav Boora's");
    });

    test('does not duplicate an existing possessive', () {
      expect(ParentDisplayText.possessive("James's"), "James's");
      expect(ParentDisplayText.possessive("James'"), "James'");
    });
  });
}
