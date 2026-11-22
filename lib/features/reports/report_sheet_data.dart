/// One sheet inside a multi-report export file.
///
/// Shared by the Excel and PDF exporters so both accept the same model.
class ReportSheetData {
  final String sheetName;
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> totals;

  const ReportSheetData({
    required this.sheetName,
    required this.title,
    required this.headers,
    required this.rows,
    required this.totals,
  });
}
