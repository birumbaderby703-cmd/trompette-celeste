import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Génère un PDF (tableau) et ouvre le partage/impression/téléchargement.
Future<void> exportTablePdf({
  required String title,
  required List<String> headers,
  required List<List<String>> data,
  String? subtitle,
}) async {
  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    build: (c) => [
      pw.Text('LA TROMPETTE CELESTE', style: pw.TextStyle(fontSize: 11, color: PdfColors.blue900)),
      pw.Text(title, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
      if (subtitle != null) pw.Text(subtitle),
      pw.SizedBox(height: 14),
      pw.TableHelper.fromTextArray(
        headers: headers,
        data: data,
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.blue900),
        cellStyle: const pw.TextStyle(fontSize: 10),
      ),
      pw.SizedBox(height: 18),
      pw.Text('Une voix, une foi, une mission.', style: pw.TextStyle(fontStyle: pw.FontStyle.italic, fontSize: 9)),
    ],
  ));
  await Printing.layoutPdf(name: title, onLayout: (_) async => doc.save());
}
