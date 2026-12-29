import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/medicines/data/medicines_api.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';
import 'package:sehat_saathi/features/medicines/presentation/medicines_texts.dart';

void main() {
  final hi = medicinesTextsFor('hi');
  final en = medicinesTextsFor('en');

  test('a 24-hour time reads as 12-hour; English adds AM or PM', () {
    expect(
      [
        for (final t in ['00:05', '08:00', '12:00', '14:30', '21:00']) hi.clock(t),
      ],
      ['12:05', '8:00', '12:00', '2:30', '9:00'],
    );
    expect(
      [
        for (final t in ['00:05', '08:00', '12:00', '14:30', '21:00']) en.clock(t),
      ],
      ['12:05 AM', '8:00 AM', '12:00 PM', '2:30 PM', '9:00 PM'],
    );
    expect(en.clock('soon'), 'soon');
    expect(hi.slotAt(DoseSlot.night, '21:00'), 'रात · 9:00');
    expect(en.slotAt(DoseSlot.any, '09:00'), 'Once a day · 9:00 AM');
  });

  test('how much to take, with halves and the unit in the patient\'s language', () {
    expect(hi.dose(1, 'tablet'), '1 गोली');
    expect(hi.dose(0.5, 'tablet'), '½ गोली');
    expect(en.dose(1.5, 'tablet'), '1½ tablets');
    expect(en.dose(1, 'tablet'), '1 tablet');
    expect(en.dose(5, 'ml'), '5 ml');
    expect(hi.dose(2, 'drop'), '2 बूँद');
    expect(en.dose(2, 'puff'), '2 puffs');
    expect(hi.dose(1, 'application'), 'लगाएँ');
    expect(en.dose(2, 'rinse'), 'Rinse 2 times');
    expect(en.dose(1, 'tsp'), '1 teaspoon');
    expect(en.dose(1, 'other'), '', reason: 'nothing to say for one of an unknown unit');
    expect(en.dose(2, null), '2');
    expect(MedicinesTexts.amountText(2.25), '2.25');
  });

  test('the strength follows the name unless the name already has it', () {
    expect(MedicinesTexts.nameWithStrength('Amlodipine', '5 mg'), 'Amlodipine 5 mg');
    expect(MedicinesTexts.nameWithStrength('Amlodipine 5mg', '5 mg'), 'Amlodipine 5mg');
    expect(MedicinesTexts.nameWithStrength('ORS', null), 'ORS');
  });

  test('food, dates and answers', () {
    expect(hi.food('after'), 'खाने के बाद');
    expect(en.food('before_breakfast'), 'Before breakfast');
    expect(en.food('unknown'), isNull);
    expect(hi.until('2027-01-12'), '12/01 तक');
    expect(en.until('2027-01-12'), 'Until 12/01');
    expect(en.visitDate('2026-12-28', '2026-12-28'), en.dueToday);
    expect(hi.visitDate('2027-01-10', '2026-12-28'), 'तारीख: 10/01');
    expect(hi.response(DoseResponse.taken), 'ले ली');
    expect(hi.response(DoseResponse.notTaken), 'नहीं ली');
    expect(hi.response(DoseResponse.later), 'बाद में');
  });

  test('every failure has its own message in both languages', () {
    for (final texts in [hi, en]) {
      expect({for (final failure in MedicinesFailure.values) texts.failure(failure)}, hasLength(5));
      expect(texts.timesFailure(MedicinesFailure.network), isNot(texts.timesFailure(MedicinesFailure.unavailable)));
    }
  });
}
