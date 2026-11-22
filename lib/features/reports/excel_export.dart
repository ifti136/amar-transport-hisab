import 'package:excel/excel.dart';

import 'report_sheet_data.dart';

/// Excel export service.
///
/// Numeric-looking cells (money, counts, rates) are written as real numbers so
/// Excel can sum and sort them. Bengali digits are converted to ASCII; text
/// cells keep their original wording with ASCII digits.
class ExcelExportService {
  /// Export a report to Excel.
  static Future<List<int>> exportReport({
    required String title,
    required List<String> headers,
    required List<List<String>> rows,
    required List<String> totals,
    required String sheetName,
    String? subtitle,
  }) async {
    final excel = Excel.createExcel();
    final sheet = excel[sheetName];
    if (sheetName != 'Sheet1') {
      // Excel refuses to delete the only sheet, so create ours first.
      excel.delete('Sheet1');
    }
    _writeSheet(
      sheet,
      title: title,
      subtitle: subtitle,
      headers: headers,
      rows: rows,
      totals: totals,
    );

    final bytes = excel.encode();
    return bytes!;
  }

  /// Export multiple reports to a single Excel file.
  static Future<List<int>> exportMultipleReports({
    required String fileName,
    required List<ReportSheetData> sheets,
  }) async {
    final excel = Excel.createExcel();
    for (final sheetData in sheets) {
      final sheet = excel[sheetData.sheetName];
      _writeSheet(
        sheet,
        title: sheetData.title,
        headers: sheetData.headers,
        rows: sheetData.rows,
        totals: sheetData.totals,
      );
    }
    // Remove the default sheet last (it cannot be the only sheet).
    if (!sheets.any((s) => s.sheetName == 'Sheet1')) {
      excel.delete('Sheet1');
    }

    final bytes = excel.encode();
    return bytes!;
  }

  static void _writeSheet(
    Sheet sheet, {
    required String title,
    String? subtitle,
    required List<String> headers,
    required List<List<String>> rows,
    required List<String> totals,
  }) {
    sheet.appendRow([TextCellValue(_asciiDigits(title))]);
    if (subtitle != null && subtitle.isNotEmpty) {
      sheet.appendRow([TextCellValue(_asciiDigits(subtitle))]);
    }
    sheet.appendRow([TextCellValue('')]);

    sheet.appendRow(headers.map((h) => _cellValue(h)).toList());
    for (final row in rows) {
      sheet.appendRow(row.map((cell) => _cellValue(cell)).toList());
    }
    if (totals.isNotEmpty) {
      sheet.appendRow(totals.map((cell) => _cellValue(cell)).toList());
    }

    for (var i = 0; i < headers.length; i++) {
      sheet.setColumnWidth(i, 20);
    }
  }

  /// Convert a display string to a numeric cell when it is unambiguously a
  /// number; otherwise write it as text with ASCII digits.
  static CellValue _cellValue(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return TextCellValue('');

    final ascii = _asciiDigits(trimmed);
    final normalized = ascii
        .replaceAll('৳', '')
        .replaceAll('Tk', '')
        .replaceAll('BDT', '')
        .replaceAll(',', '')
        .trim();

    // Keep leading-zero identifiers (phones, codes) as text.
    final isLeadingZero = normalized.startsWith('0') && normalized.length > 1;
    final isLeadingNegativeZero =
        normalized.startsWith('-0') && normalized.length > 2;
    if (isLeadingZero || isLeadingNegativeZero) {
      return TextCellValue(ascii);
    }

    if (RegExp(r'^-?\d+$').hasMatch(normalized)) {
      return IntCellValue(int.parse(normalized));
    }
    if (RegExp(r'^-?\d+\.\d+$').hasMatch(normalized)) {
      return DoubleCellValue(double.parse(normalized));
    }
    return TextCellValue(ascii);
  }

  static const _bengaliDigits = '০১২৩৪৫৬৭৮৯';

  /// Replace Bengali digits with ASCII digits, leaving other characters alone.
  static String _asciiDigits(String value) {
    final buffer = StringBuffer();
    for (final rune in value.runes) {
      final char = String.fromCharCode(rune);
      final index = _bengaliDigits.indexOf(char);
      buffer.write(index >= 0 ? '$index' : char);
    }
    return buffer.toString();
  }
}
