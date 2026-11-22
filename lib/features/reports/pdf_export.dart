import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'report_sheet_data.dart';

/// PDF export service.
class PdfExportService {
  /// Export a report to PDF.
  static Future<List<int>> exportReport({
    required String title,
    required List<String> headers,
    required List<List<String>> rows,
    required List<String> totals,
    required String fontPath,
    String? subtitle,
  }) async {
    final pdf = pw.Document();
    final font = pw.Font.ttf(await _loadFont(fontPath));

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        header: (context) => _header(title, subtitle, font),
        footer: (context) => _footer(context, font),
        build: (context) => [
          _dataTable(headers, rows, font),
          pw.SizedBox(height: 20),
          _totalsTable(totals, font),
        ],
      ),
    );

    return pdf.save();
  }

  /// Export multiple reports to a single PDF.
  static Future<List<int>> exportMultipleReports({
    required String fileName,
    required List<ReportSheetData> sheets,
    required String fontPath,
  }) async {
    final pdf = pw.Document();
    final font = pw.Font.ttf(await _loadFont(fontPath));

    for (final sheetData in sheets) {
      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          header: (context) =>
              _header(sheetData.title, null, font, fontSize: 18),
          footer: (context) => _footer(context, font),
          build: (context) => [
            _dataTable(sheetData.headers, sheetData.rows, font),
            pw.SizedBox(height: 20),
            _totalsTable(sheetData.totals, font),
          ],
        ),
      );
    }

    return pdf.save();
  }

  static pw.Widget _header(
    String title,
    String? subtitle,
    pw.Font font, {
    double fontSize = 20,
  }) {
    return pw.Container(
      alignment: pw.Alignment.center,
      padding: const pw.EdgeInsets.all(16),
      child: pw.Column(
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(
              font: font,
              fontSize: fontSize,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          if (subtitle != null && subtitle.isNotEmpty) ...[
            pw.SizedBox(height: 4),
            pw.Text(
              subtitle,
              style: pw.TextStyle(font: font, fontSize: 9),
            ),
          ],
        ],
      ),
    );
  }

  static pw.Widget _footer(pw.Context context, pw.Font font) {
    return pw.Container(
      alignment: pw.Alignment.centerRight,
      padding: const pw.EdgeInsets.all(16),
      child: pw.Text(
        '${context.pageNumber} / ${context.pagesCount}',
        style: pw.TextStyle(font: font, fontSize: 10),
      ),
    );
  }

  static pw.Widget _dataTable(
    List<String> headers,
    List<List<String>> rows,
    pw.Font font,
  ) {
    return pw.Table.fromTextArray(
      headers: headers,
      data: rows,
      headerStyle: pw.TextStyle(
          font: font, fontWeight: pw.FontWeight.bold, fontSize: 10),
      cellStyle: pw.TextStyle(font: font, fontSize: 9),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
      cellAlignment: pw.Alignment.centerLeft,
      columnWidths: {
        for (var i = 0; i < headers.length; i++) i: const pw.FlexColumnWidth(1),
      },
    );
  }

  /// One totals row with the same number of cells as the data table.
  ///
  /// Previously the export passed a single `Total` header with N total cells,
  /// which shifted the columns. This keeps them aligned.
  static pw.Widget _totalsTable(List<String> totals, pw.Font font) {
    if (totals.isEmpty) return pw.SizedBox.shrink();
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey300),
          children: totals
              .map(
                (cell) => pw.Padding(
                  padding: const pw.EdgeInsets.all(4),
                  child: pw.Text(
                    cell,
                    style: pw.TextStyle(
                      font: font,
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 10,
                    ),
                  ),
                ),
              )
              .toList(),
        ),
      ],
    );
  }

  static Future<ByteData> _loadFont(String fontPath) async {
    return rootBundle.load(fontPath);
  }
}
