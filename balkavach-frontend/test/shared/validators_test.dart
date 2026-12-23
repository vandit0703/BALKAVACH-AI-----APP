import 'package:balkavach_app/l10n/app_localizations.dart';
import 'package:balkavach_app/shared/validation/validators.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  final v = Validators(l10n);

  test('email', () {
    expect(v.email('priya@example.com'), isNull);
    expect(v.email('  priya@example.com '), isNull);
    expect(v.email('priya'), l10n.validationEmailInvalid);
    expect(v.email(''), l10n.validationEmailInvalid);
  });

  test('new password mirrors backend 12–128', () {
    expect(v.newPassword(''), l10n.validationPasswordRequired);
    expect(v.newPassword('a' * 11), l10n.validationPasswordTooShort);
    expect(v.newPassword('a' * 12), isNull);
    expect(v.newPassword('a' * 129), l10n.validationTooLong(128));
  });

  test('login password only requires a value', () {
    expect(v.loginPassword('x'), isNull);
    expect(v.loginPassword(''), l10n.validationPasswordRequired);
  });

  test('names respect each schema minimum', () {
    expect(v.fullName('A'), l10n.validationNameTooShort);
    expect(v.fullName('Al'), isNull);
    expect(v.childName('A'), isNull, reason: 'display_name min is 1');
    expect(v.childName('   '), l10n.validationNameRequired);
    expect(v.childName('a' * 101), l10n.validationTooLong(100));
    expect(v.missionTitle('A'), l10n.validationNameTooShort);
  });

  group('child date of birth (ages 3 to 15)', () {
    String? on(DateTime dob, DateTime today, {DateTime? saved}) =>
        v.childDateOfBirth(dob, today: today, saved: saved);
    final today = DateTime(2026, 12, 23, 9, 30);

    test('accepts 3 and 15, refuses 2 and 16', () {
      expect(on(DateTime(2024, 6, 1), today), l10n.validationDobAgeRange);
      expect(on(DateTime(2023, 6, 1), today), isNull);
      expect(on(DateTime(2011, 6, 1), today), isNull);
      expect(on(DateTime(2010, 6, 1), today), l10n.validationDobAgeRange);
    });

    test('changes on the birthday itself', () {
      // Turns 3 today; turns 3 tomorrow.
      expect(on(DateTime(2023, 12, 23), today), isNull);
      expect(on(DateTime(2023, 12, 24), today), l10n.validationDobAgeRange);
      // Turns 16 today; turns 16 tomorrow.
      expect(on(DateTime(2010, 12, 23), today), l10n.validationDobAgeRange);
      expect(on(DateTime(2010, 12, 24), today), isNull);
    });

    test('a 29 February birthday counts from 1 March in other years', () {
      final leap = DateTime(2024, 2, 29);
      expect(on(leap, DateTime(2027, 2, 28)), l10n.validationDobAgeRange);
      expect(on(leap, DateTime(2027, 3, 1)), isNull);
      expect(on(leap, DateTime(2040, 2, 28)), isNull);
      expect(on(leap, DateTime(2040, 2, 29)), l10n.validationDobAgeRange);
    });

    test('missing and future dates keep their own messages', () {
      expect(v.childDateOfBirth(null), l10n.validationDobRequired);
      expect(on(DateTime(2026, 12, 23), today), l10n.validationDobFuture);
    });

    test('a date already saved for the child is never refused', () {
      final adult = DateTime(2005, 5, 4);
      expect(on(adult, today, saved: adult), isNull);
      expect(
        on(DateTime(2005, 5, 5), today, saved: adult),
        l10n.validationDobAgeRange,
      );
    });

    test('the picker offers exactly the accepted dates', () {
      for (final day in [
        today,
        DateTime(2027, 2, 28),
        DateTime(2027, 3, 1),
        DateTime(2028, 2, 28),
        DateTime(2028, 2, 29),
        DateTime(2028, 3, 1),
        DateTime(2027, 1, 1),
        DateTime(2027, 12, 31),
      ]) {
        final (:first, :last) = Validators.childDobRange(day);
        expect(on(first, day), isNull, reason: 'first for $day');
        expect(on(last, day), isNull, reason: 'last for $day');
        DateTime shift(DateTime d, int by) =>
            DateTime(d.year, d.month, d.day + by);
        expect(on(shift(first, -1), day), isNotNull, reason: 'before $day');
        expect(on(shift(last, 1), day), isNotNull, reason: 'after $day');
      }
    });

    test('the message is translated', () {
      final messages = {
        for (final locale in AppLocalizations.supportedLocales)
          lookupAppLocalizations(locale).validationDobAgeRange,
      };
      expect(messages, hasLength(AppLocalizations.supportedLocales.length));
      for (final message in messages) {
        expect(message, allOf(contains('3'), contains('15')));
      }
    });
  });

  test('integer ranges', () {
    expect(v.intRange('', min: 0, max: 10), isNull);
    expect(v.intRange('5', min: 0, max: 10), isNull);
    expect(
      v.intRange('11', min: 0, max: 10),
      l10n.validationNumberRange(0, 10),
    );
    expect(v.intRange('x', min: 0, max: 10), l10n.validationNumberRange(0, 10));
  });
}
