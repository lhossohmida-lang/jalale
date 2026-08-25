import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import '../../core/utils/platform.dart';

/// `DMPAPER_USER` = 256. غير معرَّف في حزمة win32 الحالية فيُكتب هنا.
///
/// 🔒 **ليس صفراً.** الصفر يبدو الخيار الطبيعي لـ«مقاس مخصَّص»، لكن بعض
/// الدرايفرات ترفضه وتُبقي المقاس القديم **بلا أي خطأ** — فتظنّ أنك ضبطت
/// شيئاً ولم يتغيّر شيء.
const dmPaperUser = 256;

/// ضبط **فورم الورق** في درايفر الطابعة عبر winspool/gdi32.
///
/// ## العطب الذي يعالجه هذا الملف
///
/// الطابعة الحرارية **لا تتقدّم بمقدار الصفحة المرسلة إليها**، بل بمقدار
/// الفورم المضبوط في درايفرها. أرسل وصلاً بطول 82مم إلى درايفر مضبوط على
/// فورم 297مم، وستخرج ورقة طويلة فيها وصلك في أعلاها وفراغ كبير بعده — أو
/// ملصقات فارغة بينها.
///
/// ومكتبة `printing` تبني DEVMODE **مصفَّراً** حين ترسل، والدرايفر يتجاهل
/// DEVMODE مصفَّراً ويستعمل إعداده المحفوظ. فلا سبيل إلى ضبط المقاس من
/// المستند نفسه؛ لا بدّ من تعديل إعداد الدرايفر.
///
/// ## الوصفة التي نجحت — خطوة خطوة، وكلّها ضرورية
/// 1. `DocumentProperties(DM_OUT_BUFFER)` لأخذ DEVMODE **الحقيقي** من
///    الدرايفر (لا بناء واحد من الصفر).
/// 2. `dmPaperSize = DMPAPER_USER (256)` — **ليس صفراً**: بعض الدرايفرات
///    ترفض الصفر وتُرجع القيمة القديمة بصمت.
/// 3. تمريره مرّة أخرى على الدرايفر بـ `DM_IN_BUFFER | DM_OUT_BUFFER` ليصحّحه
///    ويملأ ما يشتقّه بنفسه.
/// 4. الحفظ بـ `SetPrinter` **مستوى 9** (إعدادات المستخدم) — المستوى 2 يحتاج
///    صلاحيات مدير ويفشل على حساب المستخدم العادي في المحل.
/// 5. 🔒 **القياس بعد الضبط** بـ `GetDeviceCaps`: نجاح النداء وحده **لا
///    يُصدَّق**. كل النداءات أعلاه قد تُرجع نجاحاً والفورم لم يتغيّر.
///    المعيار: صفحة الجهاز = المقاس المطلوب ±0.6مم.
class PrinterFormResult {
  const PrinterFormResult({
    required this.ok,
    required this.measuredWidthMm,
    required this.measuredHeightMm,
    this.message = '',
  });

  final bool ok;
  final double measuredWidthMm;
  final double measuredHeightMm;
  final String message;

  static const unsupported = PrinterFormResult(
    ok: false,
    measuredWidthMm: 0,
    measuredHeightMm: 0,
    message: 'ضبط فورم الورق متاح على ويندوز فقط',
  );
}

/// الفارق المسموح بين المقاس المطلوب والمقاس المقيس.
const formToleranceMm = 0.6;

/// يضبط مقاس ورق الطابعة [printerName] إلى [widthMm]×[heightMm] **ويقيس**.
PrinterFormResult setPrinterPaperSize({
  required String printerName,
  required double widthMm,
  required double heightMm,
}) {
  if (!isWindows) return PrinterFormResult.unsupported;

  final name = printerName.toNativeUtf16();
  final hPrinter = calloc<HANDLE>();
  Pointer<DEVMODE> devmode = nullptr;
  Pointer<Uint8> buffer = nullptr;

  try {
    if (OpenPrinter(name, hPrinter, nullptr) == 0) {
      return PrinterFormResult(
        ok: false,
        measuredWidthMm: 0,
        measuredHeightMm: 0,
        message: 'تعذّر فتح الطابعة: $printerName',
      );
    }

    // 1) حجم DEVMODE الذي يريده هذا الدرايفر بالذات.
    final size = DocumentProperties(
      NULL,
      hPrinter.value,
      name,
      nullptr,
      nullptr,
      0,
    );
    if (size <= 0) {
      return PrinterFormResult(
        ok: false,
        measuredWidthMm: 0,
        measuredHeightMm: 0,
        message: 'الدرايفر لم يُرجع حجم DEVMODE',
      );
    }

    buffer = calloc<Uint8>(size);
    devmode = buffer.cast<DEVMODE>();

    // 2) DEVMODE الحقيقي من الدرايفر — لا نبني واحداً من الصفر.
    if (DocumentProperties(
          NULL,
          hPrinter.value,
          name,
          devmode,
          nullptr,
          DM_OUT_BUFFER,
        ) <
        0) {
      return PrinterFormResult(
        ok: false,
        measuredWidthMm: 0,
        measuredHeightMm: 0,
        message: 'تعذّر قراءة إعدادات الدرايفر',
      );
    }

    // 3) المقاس بوحدة **عُشر المليمتر** كما تتطلّب بنية DEVMODE.
    devmode.ref.dmPaperSize = dmPaperUser;
    devmode.ref.dmPaperWidth = (widthMm * 10).round();
    devmode.ref.dmPaperLength = (heightMm * 10).round();
    devmode.ref.dmFields = devmode.ref.dmFields |
        DM_PAPERSIZE |
        DM_PAPERWIDTH |
        DM_PAPERLENGTH;

    // 4) تمريره على الدرايفر ليصحّحه ويشتقّ ما يلزمه.
    DocumentProperties(
      NULL,
      hPrinter.value,
      name,
      devmode,
      devmode,
      DM_IN_BUFFER | DM_OUT_BUFFER,
    );

    // 5) الحفظ بمستوى 9 — إعدادات المستخدم، بلا صلاحيات مدير.
    // بنية PRINTER_INFO_9 حقلٌ واحدٌ فقط: مؤشّر إلى DEVMODE. تُبنى هنا
    // كمؤشّر خام بدل تعريف Struct كاملة — حزمة win32 لا تصدّرها، وتعريف
    // بنية بحقل واحد لهذا الاستعمال الوحيد زيادةٌ بلا فائدة.
    final info9 = calloc<IntPtr>();
    try {
      info9.value = devmode.address;
      SetPrinter(hPrinter.value, 9, info9.cast(), 0);
    } finally {
      free(info9);
    }

    // 6) 🔒 القياس. نجاح النداءات أعلاه لا يعني شيئاً حتى يقيسه الجهاز.
    final measured = _measureDeviceMm(printerName, devmode);
    final ok = (measured.$1 - widthMm).abs() <= formToleranceMm &&
        (measured.$2 - heightMm).abs() <= formToleranceMm;

    return PrinterFormResult(
      ok: ok,
      measuredWidthMm: measured.$1,
      measuredHeightMm: measured.$2,
      message: ok
          ? 'مضبوط ومقيس'
          : 'الدرايفر قبل النداء لكن القياس مختلف: '
              '${measured.$1.toStringAsFixed(1)}×'
              '${measured.$2.toStringAsFixed(1)}مم',
    );
  } finally {
    if (hPrinter.value != 0) ClosePrinter(hPrinter.value);
    free(hPrinter);
    if (buffer != nullptr) free(buffer);
    free(name);
  }
}

/// يقيس صفحة الجهاز الفعلية بالمليمترات عبر `GetDeviceCaps`.
(double, double) _measureDeviceMm(String printerName, Pointer<DEVMODE> dm) {
  final name = printerName.toNativeUtf16();
  final driver = 'WINSPOOL'.toNativeUtf16();
  try {
    final hdc = CreateDC(driver, name, nullptr, dm);
    if (hdc == 0) return (0, 0);
    try {
      // PHYSICALWIDTH بالنقاط، وLOGPIXELSX نقطة لكل بوصة.
      final wDots = GetDeviceCaps(hdc, PHYSICALWIDTH);
      final hDots = GetDeviceCaps(hdc, PHYSICALHEIGHT);
      final dpiX = GetDeviceCaps(hdc, LOGPIXELSX);
      final dpiY = GetDeviceCaps(hdc, LOGPIXELSY);
      if (dpiX <= 0 || dpiY <= 0) return (0, 0);
      return (wDots / dpiX * 25.4, hDots / dpiY * 25.4);
    } finally {
      DeleteDC(hdc);
    }
  } finally {
    free(name);
    free(driver);
  }
}
