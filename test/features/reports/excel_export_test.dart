import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/features/reports/excel_export.dart';

void main() {
  test('money cells are numeric and Bengali digits become ASCII', () async {
    final bytes = await ExcelExportService.exportReport(
      title: 'রিপোর্ট',
      subtitle: 'Period: 01/11/2026 - 30/11/2026',
      headers: const ['Name', 'Amount'],
      rows: const [
        ['ভ্যান ১', '৳১,২৩৪.৫০'],
        ['ভ্যান ২', '-৳৯৮,৭৬৫'],
      ],
      totals: const ['Total', '৳১,১৩৪.৫০'],
      sheetName: 'Report',
    );

    final excel = Excel.decodeBytes(bytes);
    expect(excel.tables.containsKey('Sheet1'), isFalse);
    final sheet = excel.tables['Report']!;
    final rows = sheet.rows;

    // title, subtitle, blank, header, two rows, totals
    expect(rows.length, 7);
    expect((rows[3][1]!.value as TextCellValue).value.text, 'Amount');

    final amount = rows[4][1]!.value;
    expect(amount, isA<DoubleCellValue>());
    expect((amount as DoubleCellValue).value, 1234.5);

    final negative = rows[5][1]!.value;
    expect(negative, isA<IntCellValue>());
    expect((negative as IntCellValue).value, -98765);

    final total = rows[6][1]!.value;
    expect(total, isA<DoubleCellValue>());
    expect((total as DoubleCellValue).value, 1134.5);

    // Text cells have ASCII digits.
    final name = (rows[4][0]!.value as TextCellValue).value.text;
    expect(name, 'ভ্যান 1');
  });

  test('leading-zero identifiers stay text', () async {
    final bytes = await ExcelExportService.exportReport(
      title: 'Report',
      headers: const ['Phone'],
      rows: const [
        ['01712345678'],
      ],
      totals: const [],
      sheetName: 'Report',
    );

    final sheet = Excel.decodeBytes(bytes).tables['Report']!;
    final cell = sheet.rows[3][0]!.value; // title, blank, header, row
    expect(cell, isA<TextCellValue>());
    expect((cell as TextCellValue).value.text, '01712345678');
  });
}
