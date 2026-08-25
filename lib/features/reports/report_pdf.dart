import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/format.dart';
import '../../models/cashbox.dart';
import '../../models/sale.dart';
import '../../models/store_settings.dart';
import '../printing/doc_common.dart';
import '../printing/pdf_theme.dart';
import '../printing/receipt_pdf.dart' show BuiltDoc;
import 'finance.dart';

/// يبني تقرير فترة قابلاً للطباعة على **A4**.
///
/// لماذا A4 لا الورق الحراري؟ لأن التقرير جدولٌ يُقرأ ويُحفظ ويُعرض على
/// محاسب — لا وصلٌ يُسلَّم لزبون. عرض 80مم يجعل كل سطر ينكسر سطرين.
///
/// المحتوى **مطابق لما تعرضه الشاشة**: نفس الأرقام بنفس التسميات وبنفس
/// الترتيب. اختلاف سطر واحد بين الشاشة والورقة يجعل صاحب المحل لا يثق
/// بأيّهما.
Future<BuiltDoc> buildReportPdf({
  required PeriodReport report,
  required double cashBalanceNow,
  required List<Sale> sales,
  required List<CashTx> transactions,
  required DateTime from,
  required DateTime to,
  required String periodLabel,
  required StoreSettings settings,
  required String nameOverride,
  Uint8List? bundledLogo,
}) async {
  await PdfFonts.ensureLoaded();

  final cfg = settings.receipt;
  final logo = resolveDocLogo(cfg, settings, bundledLogo);
  final storeName = nameOverride.trim().isNotEmpty
      ? nameOverride.trim()
      : settings.storeName;

  // السجل: الفواتير وحركات الصندوق **مرتّبة زمنياً معاً** كما في الشاشة.
  final rows = <({DateTime at, String kind, String label, String who,
      double amount, bool incoming})>[
    for (final s in sales)
      (
        at: s.date,
        kind: 'بيع',
        label: s.title,
        who: s.createdByName,
        amount: s.total,
        incoming: true,
      ),
    for (final t in transactions)
      (
        at: t.date,
        kind: t.effectiveType.arabicName,
        label: t.note,
        who: t.createdByName,
        amount: t.amount,
        incoming: t.type.isIncoming,
      ),
  ]..sort((a, b) => a.at.compareTo(b.at));

  final doc = pw.Document(theme: PdfFonts.theme);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      // RTL على كل صفحة بلا استثناء.
      textDirection: pw.TextDirection.rtl,
      header: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              if (logo != null)
                pw.Container(
                  width: 42,
                  height: 42,
                  margin: const pw.EdgeInsets.only(left: 10),
                  child: pw.Image(pw.MemoryImage(logo),
                      fit: pw.BoxFit.contain),
                ),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    if (storeName.isNotEmpty)
                      pw.Text(storeName,
                          style: pw.TextStyle(
                              fontSize: 17,
                              fontWeight: pw.FontWeight.bold)),
                    pw.Text('تقرير $periodLabel',
                        style: const pw.TextStyle(fontSize: 11)),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('من ${dateTimeShort(from)}',
                      style: const pw.TextStyle(fontSize: 9)),
                  pw.Text('إلى ${dateTimeShort(to)}',
                      style: const pw.TextStyle(fontSize: 9)),
                  pw.Text('طُبع ${dateTimeShort(DateTime.now())}',
                      style: const pw.TextStyle(fontSize: 8)),
                ],
              ),
            ],
          ),
          divider(),
        ],
      ),
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerLeft,
        child: pw.Text(
          'صفحة ${context.pageNumber} / ${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 8),
        ),
      ),
      build: (context) => [
        _figures(report, cashBalanceNow),
        pw.SizedBox(height: 14),
        pw.Text('السجل — ${rows.length} عملية',
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        if (rows.isEmpty)
          pw.Text('لا عمليات في هذه الفترة',
              style: const pw.TextStyle(fontSize: 10))
        else
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
            headerStyle: pw.TextStyle(
                fontSize: 9.5, fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColors.grey200),
            cellAlignment: pw.Alignment.centerRight,
            headerAlignment: pw.Alignment.centerRight,
            columnWidths: const {
              0: pw.FlexColumnWidth(1.6),
              1: pw.FlexColumnWidth(1.6),
              2: pw.FlexColumnWidth(3.4),
              3: pw.FlexColumnWidth(1.6),
              4: pw.FlexColumnWidth(1.8),
            },
            data: [
              ['التاريخ', 'النوع', 'البيان', 'الفاعل', 'المبلغ'],
              for (final r in rows)
                [
                  dateTimeShort(r.at),
                  r.kind,
                  r.label,
                  r.who,
                  '${r.incoming ? '+' : '−'} ${money(r.amount)}',
                ],
            ],
          ),
      ],
    ),
  );

  final bytes = await doc.save();
  return BuiltDoc(bytes, PdfPageFormat.a4);
}

/// جدول الأرقام — نفس بطاقات الشاشة بنفس تسمياتها وترتيبها.
pw.Widget _figures(PeriodReport r, double cashNow) {
  pw.Widget row(String label, String value, {bool bold = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(label,
                style: pw.TextStyle(
                    fontSize: bold ? 11 : 10,
                    fontWeight:
                        bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
            pw.Text(value,
                style: pw.TextStyle(
                    fontSize: bold ? 12 : 10,
                    fontWeight:
                        bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          ],
        ),
      );

  pw.Widget box(String title, List<pw.Widget> children) => pw.Expanded(
        child: pw.Container(
          margin: const pw.EdgeInsets.symmetric(horizontal: 4),
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey400, width: 0.6),
            borderRadius: pw.BorderRadius.circular(5),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Text(title,
                  style: pw.TextStyle(
                      fontSize: 11, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 4),
              ...children,
            ],
          ),
        ),
      );

  return pw.Column(
    children: [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          box('الفائدة', [
            row('المبيعات', money2(r.salesTotal)),
            row('رأس المال المُباع', money2(r.costOfGoodsSold)),
            row('الفائدة الخام', money2(r.grossProfit), bold: true),
            row('المصاريف', '- ${money2(r.expenses)}'),
            row('الفائدة بعد المصاريف', money2(r.netProfit), bold: true),
          ]),
          box('النقد (لاروسات)', [
            row('النقد الداخل', money2(r.cashIn)),
            row('النقد الخارج', '- ${money2(r.cashOut)}'),
            row('لاروسات بعد المصاريف', money2(r.netCash), bold: true),
            row('رصيد الصندوق الآن', money2(cashNow), bold: true),
          ]),
        ],
      ),
      pw.SizedBox(height: 8),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          // 🔒 السطر الذي يمنع أشيع سوء فهم: هذه الثلاثة **خارج** الفائدة.
          box('خارج حساب الفائدة', [
            row('شراء بضاعة', money2(r.purchases)),
            row('سحب أرباح', money2(r.profitWithdrawals)),
            row('إرجاع بضاعة', money2(r.returns)),
            pw.SizedBox(height: 3),
            pw.Text(
              'الشراء تحويلٌ للنقد إلى مخزون وكلفته تُحسب عند البيع؛ وسحب '
              'الأرباح نقلٌ إلى جيب المالك؛ والإرجاع نقدٌ خرج لكن الفاتورة '
              'نقصت به أصلاً. لا يُطرح أيٌّ منها ثانيةً.',
              style: const pw.TextStyle(fontSize: 7.5),
            ),
          ]),
          box('العدّ', [
            row('عدد الفواتير', '${r.saleCount}'),
            row('عدد القطع', '${r.pieces}'),
            row(
              'متوسّط الفاتورة',
              r.saleCount == 0
                  ? '—'
                  : money2(r.salesTotal / r.saleCount),
            ),
          ]),
        ],
      ),
    ],
  );
}
