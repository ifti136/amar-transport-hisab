import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/core/money.dart';

void main() {
  group('formatMoney', () {
    // We can't easily test BuildContext-dependent behavior without a widget test,
    // so we test the internal _formatGrouped logic directly via formatNumber.

    test('formatNumber - lakh/crore grouping (Latin digits)', () {
      expect(formatNumber(0), '0');
      expect(formatNumber(5), '5');
      expect(formatNumber(999), '999');
      expect(formatNumber(1000), '1,000');
      expect(formatNumber(12345), '12,345');
      expect(formatNumber(123456), '1,23,456');
      expect(formatNumber(1234567), '12,34,567');
      expect(formatNumber(12345678), '1,23,45,678');
      expect(formatNumber(123456789), '12,34,56,789');
    });

    test('formatNumber - with decimals', () {
      expect(formatNumber(1234.5, decimals: 1), '1,234.5');
      expect(formatNumber(1234.56, decimals: 2), '1,234.56');
      expect(formatNumber(1234.567, decimals: 2), '1,234.57'); // rounds
      expect(formatNumber(45.96, decimals: 1), '46.0');
    });

    test('formatNumber - negative', () {
      expect(formatNumber(-1000), '-1,000');
      expect(formatNumber(-1234567), '-12,34,567');
    });
  });

  group('toBnDigits / toEnDigits', () {
    test('toBnDigits converts all digits', () {
      expect(toBnDigits('0'), '০');
      expect(toBnDigits('123'), '১২৩');
      expect(toBnDigits('1,23,456'), '১,২৩,৪৫৬');
      expect(toBnDigits('123.45'), '১২৩.৪৫');
      expect(toBnDigits('-100'), '-১০০');
    });

    test('toEnDigits converts all Bengali digits', () {
      expect(toEnDigits('০'), '0');
      expect(toEnDigits('১২৩'), '123');
      expect(toEnDigits('১,২৩,৪৫৬'), '1,23,456');
      expect(toEnDigits('১২৩.৪৫'), '123.45');
      expect(toEnDigits('-১০০'), '-100');
    });

    test('roundtrip', () {
      const original = '12,34,567.89';
      final bn = toBnDigits(original);
      final back = toEnDigits(bn);
      expect(back, original);
    });
  });

  group('parseMoneyInput', () {
    test('parses Latin digits', () {
      final r = parseMoneyInput('100');
      expect(r.isSuccess, isTrue);
      expect(r.value.paisa, 10000);

      final r2 = parseMoneyInput('123.45');
      expect(r2.isSuccess, isTrue);
      expect(r2.value.paisa, 12345);

      final r3 = parseMoneyInput('1,23,456');
      expect(r3.isSuccess, isTrue);
      expect(r3.value.paisa, 12345600);
    });

    test('parses Bengali digits', () {
      final r = parseMoneyInput('১০০');
      expect(r.isSuccess, isTrue);
      expect(r.value.paisa, 10000);

      final r2 = parseMoneyInput('১২৩.৪৫');
      expect(r2.isSuccess, isTrue);
      expect(r2.value.paisa, 12345);

      final r3 = parseMoneyInput('১২,৩৪,৫৬৭');
      expect(r3.isSuccess, isTrue);
      expect(r3.value.paisa, 123456700);
    });

    test('parses mixed digits and commas', () {
      final r = parseMoneyInput('  ১২,৩৪৫.৫০  ');
      expect(r.isSuccess, isTrue);
      expect(r.value.paisa, 1234550);
    });

    test('rejects empty', () {
      final r = parseMoneyInput('');
      expect(r.isFailure, isTrue);
      expect(r.error, 'Amount is required');
    });

    test('rejects invalid characters', () {
      final r = parseMoneyInput('abc');
      expect(r.isFailure, isTrue);
      expect(r.error, 'Enter a valid number (max 2 decimals)');
    });

    test('rejects >2 decimals', () {
      final r = parseMoneyInput('123.456');
      expect(r.isFailure, isTrue);
      expect(r.error, 'Maximum 2 decimal places');
    });

    test('rejects negative', () {
      final r = parseMoneyInput('-100');
      expect(r.isFailure, isTrue);
      expect(r.error, 'Amount cannot be negative');
    });

    test('rejects multiple decimals', () {
      final r = parseMoneyInput('12.34.56');
      expect(r.isFailure, isTrue);
    });
  });

  group('formatLitres', () {
    test('formats with 1 decimal', () {
      expect(formatLitres(10.0), '10.0 L');
      expect(formatLitres(12.5), '12.5 L');
      expect(formatLitres(1234.5), '1,234.5 L');
    });
  });

  group('formatKm', () {
    test('formats with grouping', () {
      expect(formatKm(0), '0 km');
      expect(formatKm(100), '100 km');
      expect(formatKm(1234), '1,234 km');
      expect(formatKm(123456), '1,23,456 km');
    });
  });

  group('formatPercent', () {
    test('formats with 1 decimal', () {
      expect(formatPercent(12.5), '12.5%');
      expect(formatPercent(100), '100.0%');
      expect(formatPercent(0), '0.0%');
    });
  });
}
