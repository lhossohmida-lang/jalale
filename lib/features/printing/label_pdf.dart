import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/format.dart';
import '../../models/print_job.dart';
import '../../models/store_settings.dart';
import 'doc_common.dart';
import 'pdf_theme.dart';
import 'receipt_pdf.dart' show BuiltDoc;

/// بيانات ملصق الشحن، مجرَّدة عن مصدرها (حجز فارسمون أو طلب من الموقع).
class ShippingLabelData {
  const ShippingLabelData({
    required this.customerName,
    required this.phone,
    required this.itemsLabel,
    required this.dueOnDelivery,
    this.wilaya = '',
    this.address = '',
    this.orderNumber = '',
    this.note = '',
  });

  final String customerName;
  final String phone;
  final String wilaya;
  final String address;
  final String itemsLabel;

  /// 🔒 **السطر الكبير الوحيد**: ما يقبضه الموصِّل عند التسليم.
  final double dueOnDelivery;

  final String orderNumber;
  final String note;

  factory ShippingLabelData.fromOrder(PublicOrder o) => ShippingLabelData(
        customerName: o.customerName,
        phone: o.phone,
        wilaya: o.wilaya,
        address: o.address,
        itemsLabel: o.items.map((i) => '${i.name} × ${i.quantity}').join('، '),
        dueOnDelivery: o.grandTotal,
        orderNumber: '${o.number}',
        note: o.note,
      );
}

/// يبني ملصق شحن.
///
/// 🔒 **الملصق يتحكَّم فيه صاحب المحل كالوصل تماماً**: نفس أصناف المحتوى —
/// أسطر حرّة، شعار، اسم المحل، رموز QR — من [StoreSettings.label]. لا نموذج
/// ثانٍ ولا كود مكرَّر: نفس دوال [doc_common] تُستدعى هنا وهناك.
///
/// 🔒 **العربون المدفوع لا يُطبع.** ما دفعه الزبون في المحل شأن بينه وبين
/// المحل؛ وجود الرقم على الطرد يفتح جدالاً عند الباب مع موصِّل لا يعرف
/// القصّة. السطر الكبير الوحيد هو **«مجموع عند الاستلام»** = المتبقّي.
Future<BuiltDoc> buildShippingLabel({
  required ShippingLabelData data,
  required StoreSettings settings,
  required String nameOverride,
  Uint8List? bundledLogo,
  double widthMm = 100,
}) async {
  await PdfFonts.ensureLoaded();

  final cfg = settings.label;
  final logo = resolveDocLogo(cfg, settings, bundledLogo);
  final logoWidget = docLogo(cfg, logo);
  final nameWidget = docStoreName(cfg, settings, nameOverride);
  final qr = qrRow(cfg, settings, size: 16);

  final doc = pw.Document(theme: PdfFonts.theme);

  final page = pw.Page(
    pageFormat: PdfPageFormat(
      widthMm * PdfPageFormat.mm,
      double.infinity,
      marginAll: 4 * PdfPageFormat.mm,
    ),
    textDirection: pw.TextDirection.rtl,
    build: (context) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        if (logoWidget != null && !cfg.logoInFooter) logoWidget,
        ?nameWidget,
        ...docLines(cfg.headerLines),
        divider(),

        if (data.orderNumber.isNotEmpty)
          kv('رقم الطلب', data.orderNumber, bold: true, size: 10),
        pw.Text(
          data.customerName,
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
        ),
        if (data.phone.isNotEmpty)
          pw.Text(data.phone, style: const pw.TextStyle(fontSize: 12)),
        if (data.wilaya.isNotEmpty || data.address.isNotEmpty)
          pw.Text(
            [data.wilaya, data.address].where((s) => s.isNotEmpty).join(' — '),
            style: const pw.TextStyle(fontSize: 10),
          ),
        pw.SizedBox(height: 3),
        pw.Text(data.itemsLabel, style: const pw.TextStyle(fontSize: 9)),
        if (data.note.isNotEmpty)
          pw.Text(data.note, style: const pw.TextStyle(fontSize: 8)),
        divider(),

        // السطر الكبير الوحيد. لا سطر للعربون — عمداً.
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(vertical: 4),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(width: 1.2),
            borderRadius: pw.BorderRadius.circular(4),
          ),
          child: pw.Column(
            children: [
              pw.Text('مجموع عند الاستلام',
                  style: const pw.TextStyle(fontSize: 10)),
              pw.Text(
                money2(data.dueOnDelivery),
                style: pw.TextStyle(
                    fontSize: 20, fontWeight: pw.FontWeight.bold),
              ),
            ],
          ),
        ),

        ...docLines(cfg.footerLines),
        ?qr,
        if (logoWidget != null && cfg.logoInFooter) logoWidget,
      ],
    ),
  );

  doc.addPage(page);
  final bytes = await doc.save();
  return BuiltDoc(bytes, page.pageFormat);
}

/// أقصى عدد نسخ لتيكت الباركود.
///
/// الحدّ ليس تحكّماً: خطأ إصبع واحد («2000» بدل «20») يُخرج بكرة كاملة قبل
/// أن يصل أحدٌ إلى زرّ الإلغاء في الطابعة.
const maxBarcodeCopies = 200;

/// يبني تيكت ملصقات باركود.
///
/// 🔒 **ارتفاع الصفحة = الخطوة بين ملصقين ([StoreSettings.labelPitchMm])**
/// لا ارتفاع الملصق. الطابعة تتقدّم بمقدار الصفحة؛ لو أُرسل ارتفاع الملصق
/// وحده (بلا الفراغ بينه وبين التالي) لانزلقت الطباعة قليلاً مع كل ملصق حتى
/// تخرج عن حوافّها بعد عشرة.
///
/// والرمز يُرسم **بعرضه المحسوب ولا يُمدّ** — التمديد يضرب وحدة الرمز في كسر
/// غير صحيح فتتفاوت سماكات الخطوط ولا يُقرأ.
Future<BuiltDoc> buildBarcodeTicket({
  required String barcode,
  required String productName,
  required double price,
  required StoreSettings settings,
  int copies = 1,
  double symbolWidthMm = 29.6,
}) async {
  await PdfFonts.ensureLoaded();

  final n = copies.clamp(1, maxBarcodeCopies);
  final doc = pw.Document(theme: PdfFonts.theme);

  final format = PdfPageFormat(
    settings.labelWidthMm * PdfPageFormat.mm,
    settings.labelPitchMm * PdfPageFormat.mm,
    marginAll: 1.5 * PdfPageFormat.mm,
  );

  for (var i = 0; i < n; i++) {
    doc.addPage(
      pw.Page(
        pageFormat: format,
        textDirection: pw.TextDirection.rtl,
        build: (context) => pw.Column(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Text(
              productName,
              maxLines: 1,
              overflow: pw.TextOverflow.clip,
              style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 1),
            pw.SizedBox(
              // العرض المحسوب لا عرض الملصق — انظر الشرح أعلاه.
              width: symbolWidthMm * PdfPageFormat.mm,
              height: (settings.labelHeightMm * 0.45) * PdfPageFormat.mm,
              child: pw.BarcodeWidget(
                barcode: pw.Barcode.code128(escapes: false),
                data: barcode,
                drawText: false,
              ),
            ),
            pw.SizedBox(height: 1),
            pw.Text(barcode, style: const pw.TextStyle(fontSize: 7)),
            pw.Text(
              money2(price),
              style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  final bytes = await doc.save();
  return BuiltDoc(bytes, format);
}
