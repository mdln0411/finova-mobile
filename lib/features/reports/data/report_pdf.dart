import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../domain/financial_report.dart';

/// Membuat dokumen PDF laporan keuangan (laba rugi, neraca, arus kas,
/// cost center).
Future<Uint8List> buildReportPdf({
  required String companyName,
  required FinancialReport report,
  DateTime? printedAt,
}) {
  final doc = pw.Document(title: 'Laporan Keuangan $companyName');
  final period =
      '${formatShortDate(report.from)} - ${formatShortDate(report.to)}';
  final income = report.incomeStatement;
  final balance = report.balanceSheet;
  final cash = report.cashFlow;

  pw.Widget title(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 18, bottom: 6),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
    ),
  );

  pw.Widget row(String label, int amount, {bool bold = false, int indent = 0}) {
    final style = pw.TextStyle(
      fontSize: 10,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Container(
      padding: pw.EdgeInsets.only(left: indent * 12.0, top: 3, bottom: 3),
      decoration: bold
          ? const pw.BoxDecoration(
              border: pw.Border(top: pw.BorderSide(color: PdfColors.grey400)),
            )
          : null,
      child: pw.Row(
        children: [
          pw.Expanded(child: pw.Text(label, style: style)),
          pw.Text(formatRupiah(amount), style: style),
        ],
      ),
    );
  }

  List<pw.Widget> lines(List<ReportLine> items) => items.isEmpty
      ? [
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 12, top: 3, bottom: 3),
            child: pw.Text(
              'Tidak ada',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey),
            ),
          ),
        ]
      : [
          for (final l in items)
            row('${l.code}  ${l.name}', l.amount, indent: 1),
        ];

  pw.Widget heading(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 6, bottom: 2),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
    ),
  );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      header: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            companyName,
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text('Laporan Keuangan · Periode $period'),
          pw.Divider(),
        ],
      ),
      footer: (context) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Dicetak ${formatShortDate(printedAt ?? DateTime.now())} · Finova',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey),
          ),
          pw.Text(
            'Halaman ${context.pageNumber}/${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey),
          ),
        ],
      ),
      build: (context) => [
        title('Laba Rugi'),
        heading('Pendapatan'),
        ...lines(income.revenues),
        row('Total pendapatan', income.totalRevenue, bold: true),
        heading('Beban'),
        ...lines(income.expenses),
        row('Total beban', income.totalExpense, bold: true),
        row(
          income.netIncome >= 0 ? 'Laba bersih' : 'Rugi bersih',
          income.netIncome,
          bold: true,
        ),

        title('Neraca per ${formatShortDate(report.to)}'),
        heading('Aset'),
        ...lines(balance.assets),
        row('Total aset', balance.totalAssets, bold: true),
        heading('Liabilitas'),
        ...lines(balance.liabilities),
        row('Total liabilitas', balance.totalLiabilities, bold: true),
        heading('Ekuitas'),
        ...lines(balance.equity),
        row('Laba ditahan', balance.retainedEarnings, indent: 1),
        row('Total ekuitas', balance.totalEquity, bold: true),
        row(
          'Total liabilitas + ekuitas',
          balance.totalLiabilitiesAndEquity,
          bold: true,
        ),

        title('Arus Kas'),
        row('Saldo kas awal', cash.openingCash),
        heading('Kas masuk'),
        ...lines(cash.inflows),
        row('Total kas masuk', cash.totalInflow, bold: true),
        heading('Kas keluar'),
        ...lines(cash.outflows),
        row('Total kas keluar', cash.totalOutflow, bold: true),
        row('Arus kas bersih', cash.netCashFlow, bold: true),
        row('Saldo kas akhir', cash.closingCash, bold: true),

        title('Laba Rugi per Cost Center'),
        if (report.costCenters.lines.isEmpty)
          pw.Text(
            'Belum ada pendapatan atau beban pada periode ini.',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey),
          )
        else
          for (final line in report.costCenters.lines) ...[
            heading('${line.name} (${line.transactionCount} transaksi)'),
            row('Pendapatan', line.revenue, indent: 1),
            row('Beban', line.expense, indent: 1),
            row(line.net >= 0 ? 'Laba' : 'Rugi', line.net, bold: true),
          ],
        if (report.costCenters.lines.length > 1)
          row('Total laba/rugi', report.costCenters.totalNet, bold: true),
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 6),
          child: pw.Text(
            'Hanya transaksi pemasukan/pengeluaran; piutang dan utang belum '
            'memiliki cost center.',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey),
          ),
        ),
      ],
    ),
  );
  return doc.save();
}
