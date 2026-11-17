import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/money.dart';

void main() {
  group('Money', () {
    test('creates from paisa', () {
      final m = Money.paisa(12345);
      expect(m.paisa, 12345);
      expect(m.taka, 123.45);
    });

    test('creates from taka (int)', () {
      final m = Money.fromTaka(100);
      expect(m.paisa, 10000);
    });

    test('creates from taka (double)', () {
      final m = Money.fromTaka(123.45);
      expect(m.paisa, 12345);
    });

    test('creates from taka (rounds correctly)', () {
      final m = Money.fromTaka(123.456);
      expect(m.paisa, 12346); // rounds
    });

    test('tryParse handles valid inputs', () {
      expect(Money.tryParse('100')?.paisa, 10000);
      expect(Money.tryParse('123.45')?.paisa, 12345);
      expect(Money.tryParse('1,23,456')?.paisa, 12345600);
      expect(Money.tryParse('১২৩.৪৫')?.paisa, 12345); // Bengali digits
      expect(Money.tryParse('১২,৩৪,৫৬৭')?.paisa, 123456700);
    });

    test('tryParse returns null for invalid inputs', () {
      expect(Money.tryParse(''), isNull);
      expect(Money.tryParse('abc'), isNull);
      expect(Money.tryParse('123.456'), isNull); // >2 decimals
      expect(Money.tryParse('-100'), isNull); // negative
    });

    test('equality', () {
      expect(Money.paisa(100), Money.paisa(100));
      expect(Money.paisa(100) == Money.paisa(200), isFalse);
    });

    test('comparison', () {
      expect(Money.paisa(100).compareTo(Money.paisa(200)), -1);
      expect(Money.paisa(200).compareTo(Money.paisa(100)), 1);
      expect(Money.paisa(100).compareTo(Money.paisa(100)), 0);
    });

    test('arithmetic', () {
      final a = Money.paisa(10000);
      final b = Money.paisa(5000);

      expect((a + b).paisa, 15000);
      expect((a - b).paisa, 5000);
      expect((a * 2).paisa, 20000);
      expect((a ~/ 2).paisa, 5000);
      expect((a / 2.0).paisa, 5000);
    });

    test('negated and abs', () {
      final m = Money.paisa(-5000);
      expect(m.negated.paisa, 5000);
      expect(m.abs.paisa, 5000);
    });

    test('isZero, isPositive, isNegative', () {
      expect(Money.paisa(0).isZero, isTrue);
      expect(Money.paisa(100).isPositive, isTrue);
      expect(Money.paisa(-100).isNegative, isTrue);
    });
  });
}