import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../../core/branding/logo.dart';
import '../../core/prefs.dart';
import '../../core/utils/platform.dart';
import '../../data/session.dart';
import '../../models/sale.dart';
import '../../models/store_settings.dart';
import 'label_pdf.dart';
import 'receipt_pdf.dart';
import 'win_printer_form.dart';

export 'receipt_pdf.dart' show InstallmentReceiptInfo, BuiltDoc;

/// أغراض الطباعة — لكل غرض طابعته المحفوظة محلياً.
///
/// الفصل ضروري: المحل فيه طابعة حرارية للوصولات وطابعة ملصقات للباركود،
/// وإرسال وصل إلى طابعة الملصقات يُخرج شريطاً من الورق المقصوص.
abstract final class PrintPurpose {
  static const receipt = 'receipt';
  static const label = 'label';
  static const barcode = 'barcode';
  static const files = 'files';
}

class PrintOutcome {
  const PrintOutcome(this.ok, [this.message = '']);
  final bool ok;
  final String message;
}

class ReceiptPrinter {
  ReceiptPrinter(this.ref);
  final Ref ref;

  Uint8List? _bundledLogo;

  /// الشعار المضمَّن يُقرأ مرّة واحدة — قراءة الأصول عند كل وصل تأخير بلا داعٍ.
  Future<Uint8List?> _bundled() async {
    if (_bundledLogo != null) return _bundledLogo;
    try {
      final data = await rootBundle.load(bundledLogoAsset);
      return _bundledLogo = data.buffer.asUint8List();
    } catch (_) {
      // لا شعار مضمَّن بعد — الطباعة تستمرّ بلا صورة.
      return null;
    }
  }

  /// الشعار المضمَّن — يستعمله تقرير A4 أيضاً.
  Future<Uint8List?> bundledLogoBytes() => _bundled();

  StoreSettings get _settings => ref.read(settingsValueProvider);

  /// يبني وصلاً جاهزاً للطباعة أو المعاينة.
  Future<BuiltDoc> buildSaleReceipt(
    Sale sale, {
    InstallmentReceiptInfo? installment,
  }) async =>
      buildReceipt(
        sale: sale,
        settings: _settings,
        nameOverride: AppPrefs.instance.receiptNameOverride,
        bundledLogo: await _bundled(),
        installment: installment,
      );

  Future<PrintOutcome> printReceipt(
    Sale sale, {
    InstallmentReceiptInfo? installment,
  }) async {
    final doc = await buildSaleReceipt(sale, installment: installment);
    return printBuilt(doc, PrintPurpose.receipt);
  }

  Future<PrintOutcome> printShippingLabel(ShippingLabelData data) async {
    final doc = await buildShippingLabel(
      data: data,
      settings: _settings,
      nameOverride: AppPrefs.instance.receiptNameOverride,
      bundledLogo: await _bundled(),
    );
    return printBuilt(doc, PrintPurpose.label);
  }

  Future<PrintOutcome> printBarcodeTicket({
    required String barcode,
    required String productName,
    required double price,
    int copies = 1,
  }) async {
    final doc = await buildBarcodeTicket(
      barcode: barcode,
      productName: productName,
      price: price,
      settings: _settings,
      copies: copies,
    );
    return printBuilt(doc, PrintPurpose.barcode);
  }

  /// يطبع مستنداً مبنيّاً على الطابعة المحفوظة لهذا الغرض.
  ///
  /// 🔒 **وإن أرجعت الطباعة المباشرة `false` لا تُعِد الإرسال عبر نافذة
  /// الطباعة.** القيمة `false` لا تعني «لم تُطبع»: قد تكون الورقة خرجت فعلاً
  /// وفشل شيء بعدها في سلسلة الإرجاع. إعادة الإرسال حينئذ تُخرج وصلاً ثانياً
  /// للزبون نفسه — وهو ما حدث. الصواب: إبلاغ المستخدم وترك القرار له.
  Future<PrintOutcome> printBuilt(BuiltDoc doc, String purpose) async {
    final printerName = AppPrefs.instance.printerFor(purpose);

    if (printerName == null || printerName.isEmpty) {
      // لا طابعة مختارة بعد: نافذة النظام خيارٌ معقول لأول مرّة.
      await Printing.layoutPdf(
        onLayout: (_) async => doc.bytes,
        format: doc.format,
      );
      return const PrintOutcome(true, 'أُرسل عبر نافذة الطباعة');
    }

    // معايرة الفورم قبل الإرسال — وقياسها.
    if (isWindows) {
      final form = setPrinterPaperSize(
        printerName: printerName,
        widthMm: doc.widthMm,
        heightMm: doc.heightMm,
      );
      if (!form.ok) {
        // تحذير لا توقّف: الطباعة قد تنجح مع فورم غير مضبوط، بفراغ زائد.
        // إيقافها هنا كان سيمنع البيع بسبب مليمترات.
        _warn(form.message);
      }
    }

    final printer = await _findPrinter(printerName);
    if (printer == null) {
      return PrintOutcome(false, 'لم تُعثَر الطابعة: $printerName');
    }

    final ok = await Printing.directPrintPdf(
      printer: printer,
      onLayout: (_) async => doc.bytes,
      format: doc.format,
      usePrinterSettings: true,
    );

    // ⬇️ لا إعادة إرسال هنا. عمداً.
    return ok
        ? const PrintOutcome(true)
        : const PrintOutcome(
            false,
            'الطابعة لم تؤكّد الطباعة — تحقّق من الورقة قبل إعادة المحاولة',
          );
  }

  Future<Printer?> _findPrinter(String name) async {
    final list = await Printing.listPrinters();
    for (final p in list) {
      if (p.name == name || p.url == name) return p;
    }
    return null;
  }

  String _lastWarning = '';
  String get lastWarning => _lastWarning;
  void _warn(String m) => _lastWarning = m;

  /// معاينة على الشاشة — لا تمسّ الطابعة.
  Future<void> preview(BuiltDoc doc) => Printing.layoutPdf(
        onLayout: (_) async => doc.bytes,
        format: doc.format,
      );

  /// يطبع بايتات PDF جاهزة (ملفات المستخدم في §8).
  Future<PrintOutcome> printRawPdf(
    Uint8List bytes, {
    String purpose = PrintPurpose.files,
  }) async {
    final printerName = AppPrefs.instance.printerFor(purpose);
    if (printerName == null || printerName.isEmpty) {
      await Printing.layoutPdf(onLayout: (_) async => bytes);
      return const PrintOutcome(true);
    }
    final printer = await _findPrinter(printerName);
    if (printer == null) {
      return PrintOutcome(false, 'لم تُعثَر الطابعة: $printerName');
    }
    final ok = await Printing.directPrintPdf(
      printer: printer,
      onLayout: (_) async => bytes,
      usePrinterSettings: true,
    );
    return ok
        ? const PrintOutcome(true)
        : const PrintOutcome(false, 'الطابعة لم تؤكّد الطباعة');
  }
}

final receiptPrinterProvider = Provider<ReceiptPrinter>(ReceiptPrinter.new);

/// قائمة الطابعات المتاحة — للاختيار في الإعدادات.
final availablePrintersProvider = FutureProvider<List<Printer>>(
  (_) => Printing.listPrinters(),
);

/// مقاسات ورق شائعة للمعاينة في الإعدادات.
const receiptWidthsMm = <double>[58, 80];
const a4Format = PdfPageFormat.a4;
