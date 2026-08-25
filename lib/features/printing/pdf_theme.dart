import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;

/// خطوط المستندات المطبوعة.
///
/// 🔒 **الخطوط الافتراضية في مكتبة pdf لا ترسم العربية إطلاقاً.**
///
/// وهذا أخبث ما في الأمر: لا ترمي استثناءً ولا تطبع تحذيراً. تخرج الوصولات
/// **فراغات بيضاء** وكأن الطابعة معطّلة، فيُقلَّب الدرايفر والكابل والطابعة
/// ساعاتٍ والسبب سطرٌ واحد ناقص هنا.
///
/// لذلك: Amiri مضمَّن في `assets/fonts`، و**كل** صفحة تُبنى بـ
/// [arabicTheme] و`textDirection: rtl`. لا استثناء ولا صفحة «بسيطة».
abstract final class PdfFonts {
  static pw.Font? _regular;
  static pw.Font? _bold;

  /// تُحمَّل مرّة واحدة وتُحفظ: قراءة 430 كيلوبايت من الأصول عند كل وصل
  /// تضيف تأخيراً محسوساً على حاسوب متواضع وقت الذروة.
  static Future<void> ensureLoaded() async {
    if (_regular != null && _bold != null) return;
    _regular ??= pw.Font.ttf(
      await rootBundle.load('assets/fonts/Amiri-Regular.ttf'),
    );
    _bold ??= pw.Font.ttf(
      await rootBundle.load('assets/fonts/Amiri-Bold.ttf'),
    );
  }

  static pw.Font get regular {
    final f = _regular;
    if (f == null) {
      throw StateError('PdfFonts.ensureLoaded() لم تُستدعَ قبل بناء المستند');
    }
    return f;
  }

  static pw.Font get bold {
    final f = _bold;
    if (f == null) {
      throw StateError('PdfFonts.ensureLoaded() لم تُستدعَ قبل بناء المستند');
    }
    return f;
  }

  /// السمة التي تُبنى بها **كل** صفحة في التطبيق.
  static pw.ThemeData get theme => pw.ThemeData.withFont(
        base: regular,
        bold: bold,
        italic: regular,
        boldItalic: bold,
      );
}
