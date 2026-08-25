import 'dart:convert';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../models/store_settings.dart';

/// أيقونات التواصل **كمسارات SVG مضمَّنة في الكود**.
///
/// 🔒 لماذا لا خطّ أيقونات (MaterialIcons)؟ لأن Flutter **يُقلّم** الخطوط في
/// بناء الإصدار: يحتفظ بالمحارف المستعملة في الواجهة فقط. أيقونة تُستعمل في
/// مستند PDF وحده قد لا يراها المقلِّم فتُحذف، فتخرج مربّعاً فارغاً في
/// الإصدار بينما كانت سليمة في التطوير — وهو عطب لا يظهر إلا عند الزبون.
/// مسار SVG نصّي في الكود لا يُقلَّم ولا يعتمد على شيء.
abstract final class SocialIcons {
  static const facebook =
      '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">'
      '<path d="M13.5 21v-8h2.7l0.4-3h-3.1V8.1c0-0.9 0.24-1.5 1.5-1.5h1.7V3.9'
      'c-0.3-0.04-1.3-0.13-2.5-0.13c-2.5 0-4.2 1.5-4.2 4.3V10H7.3v3h2.7v8z"/>'
      '</svg>';

  static const instagram =
      '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">'
      '<path d="M12 2.2c3.2 0 3.6 0 4.9 0.07c1.2 0.05 1.8 0.25 2.2 0.42'
      'c0.6 0.22 1 0.48 1.4 0.9c0.4 0.4 0.7 0.8 0.9 1.4c0.17 0.4 0.37 1 0.42 2.2'
      'c0.06 1.3 0.07 1.7 0.07 4.9s0 3.6-0.07 4.9c-0.05 1.2-0.25 1.8-0.42 2.2'
      'c-0.22 0.6-0.5 1-0.9 1.4c-0.4 0.4-0.8 0.7-1.4 0.9c-0.4 0.17-1 0.37-2.2 0.42'
      'c-1.3 0.06-1.7 0.07-4.9 0.07s-3.6 0-4.9-0.07c-1.2-0.05-1.8-0.25-2.2-0.42'
      'c-0.6-0.22-1-0.5-1.4-0.9c-0.4-0.4-0.7-0.8-0.9-1.4c-0.17-0.4-0.37-1-0.42-2.2'
      'C2.2 15.6 2.2 15.2 2.2 12s0-3.6 0.07-4.9c0.05-1.2 0.25-1.8 0.42-2.2'
      'c0.22-0.6 0.5-1 0.9-1.4c0.4-0.4 0.8-0.7 1.4-0.9c0.4-0.17 1-0.37 2.2-0.42'
      'C8.4 2.2 8.8 2.2 12 2.2z M12 5.4a6.6 6.6 0 1 0 0 13.2a6.6 6.6 0 0 0 0-13.2z'
      ' M12 16.3a4.3 4.3 0 1 1 0-8.6a4.3 4.3 0 0 1 0 8.6z'
      ' M20.4 5.1a1.55 1.55 0 1 1-3.1 0a1.55 1.55 0 0 1 3.1 0z"/></svg>';

  static const globe =
      '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">'
      '<path d="M12 2a10 10 0 1 0 0 20a10 10 0 0 0 0-20z'
      ' M12 4c1.3 0 2.6 2.4 3 6H9c0.4-3.6 1.7-6 3-6z'
      ' M4.3 10h3.4c-0.1 1.3-0.1 2.7 0 4H4.3a8 8 0 0 1 0-4z'
      ' M4.9 16h3.2c0.4 2.1 1 3.8 1.8 4.9A8 8 0 0 1 4.9 16z'
      ' M12 21.9c-1.3 0-2.6-2.3-3-5.9h6c-0.4 3.6-1.7 5.9-3 5.9z'
      ' M16.1 14H7.9c-0.1-1.3-0.1-2.7 0-4h8.2c0.1 1.3 0.1 2.7 0 4z'
      ' M14.1 20.9c0.8-1.1 1.4-2.8 1.8-4.9h3.2a8 8 0 0 1-5 4.9z'
      ' M19.7 14h-3.4c0.1-1.3 0.1-2.7 0-4h3.4a8 8 0 0 1 0 4z'
      ' M19.1 8h-3.2c-0.4-2.1-1-3.8-1.8-4.9A8 8 0 0 1 19.1 8z'
      ' M9.9 3.1C9.1 4.2 8.5 5.9 8.1 8H4.9a8 8 0 0 1 5-4.9z"/></svg>';
}

pw.TextAlign pwAlign(DocAlign a) => switch (a) {
      DocAlign.right => pw.TextAlign.right,
      DocAlign.left => pw.TextAlign.left,
      DocAlign.center => pw.TextAlign.center,
    };

pw.CrossAxisAlignment pwCross(DocAlign a) => switch (a) {
      // المستند RTL: «يمين» هي البداية و«يسار» هي النهاية.
      DocAlign.right => pw.CrossAxisAlignment.start,
      DocAlign.left => pw.CrossAxisAlignment.end,
      DocAlign.center => pw.CrossAxisAlignment.center,
    };

/// يفكّ ترميز صورة base64 بأمان — صورة تالفة تُرجع null ولا تُسقط الطباعة.
Uint8List? decodeImage(String b64) {
  if (b64.isEmpty) return null;
  try {
    final bytes = base64Decode(b64);
    return bytes.isEmpty ? null : bytes;
  } on FormatException {
    return null;
  }
}

/// يختار شعار المستند بترتيب السقوط: **مخصَّص ← شعار المحل ← المضمَّن**.
///
/// [bundled] تُمرَّر من الخارج لأن قراءة الأصول غير متزامنة ولا مكان لها هنا.
Uint8List? resolveDocLogo(
  DocConfig cfg,
  StoreSettings settings,
  Uint8List? bundled,
) =>
    switch (cfg.logoSource) {
      LogoSource.none => null,
      LogoSource.custom =>
        decodeImage(cfg.logoBase64) ?? decodeImage(settings.logoBase64) ?? bundled,
      LogoSource.store => decodeImage(settings.logoBase64) ?? bundled,
      LogoSource.bundled => bundled,
    };

/// أسطر الترويسة أو التذييل الحرّة.
List<pw.Widget> docLines(List<DocLine> lines) => [
      for (final l in lines)
        if (l.text.trim().isNotEmpty)
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(vertical: 1),
            child: pw.Text(
              l.text,
              textAlign: pwAlign(l.align),
              style: pw.TextStyle(
                fontSize: l.size,
                fontWeight: l.bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ),
    ];

pw.Widget? docLogo(DocConfig cfg, Uint8List? bytes) {
  if (bytes == null) return null;
  return pw.Center(
    child: pw.Container(
      width: cfg.logoWidthMm * PdfPageFormat.mm,
      margin: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.contain),
    ),
  );
}

pw.Widget? docStoreName(DocConfig cfg, StoreSettings settings, String override) {
  if (!cfg.showStoreName) return null;
  // الاسم المحلّي للجهاز يغلب اسم المحل؛ فارغ = الافتراضي.
  final name = override.trim().isNotEmpty ? override.trim() : settings.storeName;
  if (name.isEmpty) return null;
  return pw.Container(
    width: double.infinity,
    child: pw.Text(
      name,
      textAlign: pwAlign(cfg.nameAlign),
      style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
    ),
  );
}

/// صفّ رموز QR — **دالة مشتركة واحدة بين الوصل وملصق الشحن**.
///
/// نسختان منفصلتان كانتا ستعنيان أن تحسين محاذاة أو حجم في إحداهما لا يصل
/// الأخرى، فيخرج الملصق والوصل من نفس الطابعة بمظهرين مختلفين.
///
/// تحت كل رمز: **أيقونته** (SVG مضمَّن) و**اسم الحساب** الذي كتبه صاحب المحل.
/// رمز الموقع يُكتب تحته **النطاق فقط** بلا `https` ولا مسار — العنوان الكامل
/// لا يُقرأ على ورق حراري عرضه 8 سنتيمترات.
pw.Widget? qrRow(DocConfig cfg, StoreSettings settings, {double size = 24}) {
  final items = <({String svg, String data, String label})>[];

  if (cfg.showFacebookQr && settings.facebookUrl.trim().isNotEmpty) {
    items.add((
      svg: SocialIcons.facebook,
      data: settings.facebookUrl.trim(),
      label: settings.facebookName.trim().isEmpty
          ? 'Facebook'
          : settings.facebookName.trim(),
    ));
  }
  if (cfg.showInstagramQr && settings.instagramUrl.trim().isNotEmpty) {
    items.add((
      svg: SocialIcons.instagram,
      data: settings.instagramUrl.trim(),
      label: settings.instagramName.trim().isEmpty
          ? 'Instagram'
          : settings.instagramName.trim(),
    ));
  }
  if (cfg.showStoreQr && settings.storeUrlFull.isNotEmpty) {
    items.add((
      svg: SocialIcons.globe,
      data: settings.storeUrlFull,
      label: settings.storeDomain,
    ));
  }

  if (items.isEmpty) return null;

  return pw.Padding(
    padding: const pw.EdgeInsets.only(top: 4),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        for (final it in items)
          pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              pw.SizedBox(
                width: size * PdfPageFormat.mm,
                height: size * PdfPageFormat.mm,
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: it.data,
                  drawText: false,
                ),
              ),
              pw.SizedBox(height: 1),
              pw.SizedBox(
                width: 8,
                height: 8,
                child: pw.SvgImage(svg: it.svg),
              ),
              pw.SizedBox(height: 1),
              pw.SizedBox(
                width: size * PdfPageFormat.mm + 6,
                child: pw.Text(
                  it.label,
                  textAlign: pw.TextAlign.center,
                  maxLines: 1,
                  overflow: pw.TextOverflow.clip,
                  style: const pw.TextStyle(fontSize: 7),
                ),
              ),
            ],
          ),
      ],
    ),
  );
}

/// خطّ فاصل خفيف — تكراره بيده في كل مستند يجعل سماكته تختلف بينها.
pw.Widget divider() => pw.Container(
      height: 0.7,
      width: double.infinity,
      margin: const pw.EdgeInsets.symmetric(vertical: 3),
      color: PdfColors.grey600,
    );

/// سطر «عنوان: قيمة» بمحاذاة الطرفين.
pw.Widget kv(String label, String value, {bool bold = false, double size = 9}) =>
    pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label,
            style: pw.TextStyle(
                fontSize: size,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
        pw.Text(value,
            style: pw.TextStyle(
                fontSize: size,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
      ],
    );
