import 'package:shared_preferences/shared_preferences.dart';

/// الإعدادات **المحلّية لكل جهاز** — لا تُزامَن مع Firestore أبداً.
///
/// لماذا الفصل؟ لأن ثلاثة أشياء تخصّ الجهاز لا المحل: الطابعة ومعايرتها
/// (لكل حاسوب طابعته)، اللغة (لكل مستخدم لغته)، والثيم. لو حُفظت في إعدادات
/// المتجر المشتركة لغيّر عاملٌ على هاتفه طابعةَ الحاسوب في الصندوق.
///
/// تُحمَّل مرّة واحدة في `main()` قبل `runApp` فتصبح القراءة متزامنة — وهذا
/// شرط عمل `tr()` كدالة عامة بلا `await`.
class AppPrefs {
  AppPrefs._(this._prefs);

  static AppPrefs? _instance;
  static AppPrefs get instance {
    final i = _instance;
    if (i == null) {
      throw StateError('AppPrefs.load() لم تُستدعَ قبل استعمال الإعدادات');
    }
    return i;
  }

  final SharedPreferences _prefs;

  static Future<AppPrefs> load() async {
    final p = await SharedPreferences.getInstance();
    return _instance = AppPrefs._(p);
  }

  /// إعادة الضبط بين الاختبارات. القيم الوهمية تُحقن من الاختبار نفسه بـ
  /// `SharedPreferences.setMockInitialValues` قبل استدعاء [load].
  static void debugReset() => _instance = null;

  // — اللغة —
  String get language => _prefs.getString('lang') ?? 'ar';
  Future<void> setLanguage(String v) => _prefs.setString('lang', v);

  // — الثيم: معرّف الزوج اللوني —
  String get palette => _prefs.getString('palette') ?? 'sandy';
  Future<void> setPalette(String v) => _prefs.setString('palette', v);

  // — الطابعات: لكل غرض طابعته المحفوظة باسمها —
  String? printerFor(String purpose) => _prefs.getString('printer_$purpose');
  Future<void> setPrinterFor(String purpose, String name) =>
      _prefs.setString('printer_$purpose', name);

  /// اسم يُطبع على الوصل بدل اسم المحل. فارغ = الافتراضي.
  /// محلّي عمداً: فرع أو نقطة بيع ثانية قد تريد اسماً آخر على وصولاتها.
  String get receiptNameOverride => _prefs.getString('receipt_name') ?? '';
  Future<void> setReceiptNameOverride(String v) =>
      _prefs.setString('receipt_name', v);

  // — آخر محل دخل إليه المستخدم، لتسريع الإقلاع —
  String? get lastStoreId => _prefs.getString('last_store');
  Future<void> setLastStoreId(String v) => _prefs.setString('last_store', v);

  // — ملفات الطباعة المضافة يدوياً (مسارات داخل مجلد التطبيق) —
  List<String> get printFiles => _prefs.getStringList('print_files') ?? const [];
  Future<void> setPrintFiles(List<String> v) =>
      _prefs.setStringList('print_files', v);

  Future<void> remove(String key) => _prefs.remove(key);
}
