import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/format.dart';
import '../../models/sale.dart';
import '../../models/store_settings.dart';
import 'doc_common.dart';
import 'pdf_theme.dart';

/// معلومات التقسيط المطبوعة على الوصل.
class InstallmentReceiptInfo {
  const InstallmentReceiptInfo({
    required this.total,
    required this.downPayment,
    required this.monthly,
    required this.months,
    required this.firstDue,
  });

  final double total;
  final double downPayment;
  final double monthly;
  final int months;
  final DateTime firstDue;
}

/// مستند مبني بارتفاع محسوب.
class BuiltDoc {
  const BuiltDoc(this.bytes, this.format);
  final Uint8List bytes;

  /// المقاس **الحقيقي** بعد الحساب — يُرسل للطابعة كمقاس ورق.
  final PdfPageFormat format;

  double get heightMm => format.height / PdfPageFormat.mm;
  double get widthMm => format.width / PdfPageFormat.mm;
}

/// يبني وصلاً **بطول ديناميكي**.
///
/// 🔒 كيف يُعرف الطول؟ تُبنى الصفحة بارتفاع `double.infinity`، ومكتبة pdf
/// تكتب الارتفاع المحسوب في `page.pageFormat` أثناء `save()` — فيُقرأ من
/// هناك **بعد** الحفظ لا قبله. قراءته قبل الحفظ تُرجع `infinity`، وإرسال
/// `infinity` مقاسَ ورق للطابعة يجعلها تُخرج ورقة فارغة بطول لا نهائي.
///
/// وصل سلعة واحدة يقيس ≈82مم — يحرسه اختبار.
Future<BuiltDoc> buildReceipt({
  required Sale sale,
  required StoreSettings settings,
  required String nameOverride,
  Uint8List? bundledLogo,
  InstallmentReceiptInfo? installment,
  double widthMm = 80,
}) async {
  await PdfFonts.ensureLoaded();

  final cfg = settings.receipt;
  final logo = resolveDocLogo(cfg, settings, bundledLogo);
  final logoWidget = docLogo(cfg, logo);
  final nameWidget = docStoreName(cfg, settings, nameOverride);
  final qr = qrRow(cfg, settings, size: 18);

  final doc = pw.Document(theme: PdfFonts.theme);

  final page = pw.Page(
    pageFormat: PdfPageFormat(
      widthMm * PdfPageFormat.mm,
      double.infinity,
      marginAll: 4 * PdfPageFormat.mm,
    ),
    // RTL على كل صفحة بلا استثناء — بدونه تُرسم الكلمات معكوسة الترتيب.
    textDirection: pw.TextDirection.rtl,
    build: (context) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        if (logoWidget != null && !cfg.logoInFooter) logoWidget,
        ?nameWidget,
        ...docLines(cfg.headerLines),
        divider(),

        kv('التاريخ', dateTimeShort(sale.date), size: 8),
        if (sale.customerName.isNotEmpty)
          kv('الزبون', sale.customerName, size: 8),
        if (sale.createdByName.isNotEmpty)
          kv('البائع', sale.createdByName, size: 8),
        divider(),

        // جدول السطور
        for (final item in sale.items) ...[
          pw.Text(
            item.name,
            style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold),
          ),
          if (item.size.isNotEmpty || item.color.isNotEmpty)
            pw.Text(
              [item.size, item.color].where((s) => s.isNotEmpty).join(' • '),
              style: const pw.TextStyle(fontSize: 7.5),
            ),
          kv(
            '${item.quantity} × ${money(item.unitPrice)}',
            money(item.lineTotal),
            size: 9,
          ),
          pw.SizedBox(height: 2),
        ],

        divider(),
        if (sale.discount > 0) kv('الخصم', '- ${money(sale.discount)}', size: 9),

        if (installment == null)
          kv('المجموع', money2(sale.total), bold: true, size: 12)
        else ...[
          // وصل التقسيط يطبع أربعة أرقام يحتاجها الزبون: ما التزم به، ما
          // دفعه الآن، ما يدفعه شهرياً، ومتى أوّل موعد.
          kv('السعر بالتقسيط', money2(installment.total), bold: true, size: 12),
          kv('المدفوع مبدئياً', money2(installment.downPayment), size: 9),
          kv('عدد الأشهر', '${installment.months}', size: 9),
          kv('القسط الشهري', money2(installment.monthly), bold: true, size: 11),
          kv('أول تسديد', dateShort(installment.firstDue), size: 9),
        ],

        ...docLines(cfg.footerLines),
        ?qr,
        if (logoWidget != null && cfg.logoInFooter) logoWidget,
      ],
    ),
  );

  doc.addPage(page);
  final bytes = await doc.save();

  // ⬇️ القراءة **بعد** save(): هنا فقط صار الارتفاع رقماً حقيقياً.
  return BuiltDoc(bytes, page.pageFormat);
}
