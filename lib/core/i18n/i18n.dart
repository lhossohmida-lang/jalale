import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../prefs.dart';
import 'french_strings.dart';

/// اللغة الحالية كمتغيّر عام.
///
/// لماذا متغيّر عام لا قراءة من BuildContext؟ لأن `tr()` تُستدعى من أماكن لا
/// context فيها إطلاقاً: بناء مستندات PDF، رسائل الأخطاء في المستودعات،
/// والتحقّق من صحّة النماذج. تمرير context إلى كل واحدة منها يلوّث كل توقيع
/// دالة في المشروع مقابل لا شيء.
///
/// خطر هذا القرار أن Flutter لا يعرف أن اللغة تغيّرت فلا يعيد البناء — وهو
/// عطب حقيقي وقع: انظر [languageProvider] و`KeyedSubtree` في app.dart.
String _currentLanguage = 'ar';

String get currentLanguage => _currentLanguage;

bool get isFrench => _currentLanguage == 'fr';

/// ترجمة نصّ. المفتاح هو النص العربي نفسه.
///
/// السقوط الآمن مقصود: نصّ لم يُترجم بعد يظهر عربياً — مزعج قليلاً لكنه
/// مفهوم — بدل أن يظهر مفتاحاً خامّاً أو فراغاً.
String tr(String arabic) {
  if (_currentLanguage == 'ar') return arabic;
  return frenchStrings[arabic] ?? arabic;
}

/// ترجمة مع استيفاء: `trf('قالب {0}', [x])`.
String trf(String arabic, List<Object?> args) {
  var out = tr(arabic);
  for (var i = 0; i < args.length; i++) {
    out = out.replaceAll('{$i}', '${args[i]}');
  }
  return out;
}

/// اتّجاه النصّ تبعاً للغة. العربية RTL والفرنسية LTR.
TextDirection get currentTextDirection =>
    _currentLanguage == 'ar' ? TextDirection.rtl : TextDirection.ltr;

/// متحكّم اللغة. اللغة **محلّية لكل جهاز** (SharedPreferences لا Firestore):
/// لكل مستخدم لغته، وحاسوب المحل قد يكون بالعربية وهاتف العامل بالفرنسية.
class LanguageNotifier extends Notifier<String> {
  @override
  String build() {
    _currentLanguage = AppPrefs.instance.language;
    return _currentLanguage;
  }

  Future<void> set(String code) async {
    if (code != 'ar' && code != 'fr') return;
    _currentLanguage = code;
    state = code;
    await AppPrefs.instance.setLanguage(code);
  }

  Future<void> toggle() => set(_currentLanguage == 'ar' ? 'fr' : 'ar');
}

final languageProvider =
    NotifierProvider<LanguageNotifier, String>(LanguageNotifier.new);

/// نسخة اختبارية: تضبط اللغة العامة مباشرة بلا Riverpod ولا تخزين.
/// موجودة للاختبارات فقط — لا تستعملها في الواجهة.
@visibleForTesting
void debugSetLanguage(String code) => _currentLanguage = code;
