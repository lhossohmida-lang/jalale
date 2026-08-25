import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/i18n/i18n.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/glass.dart';
import 'features/printing/print_job_watcher.dart';
import 'router.dart';

class TaqsitApp extends ConsumerWidget {
  const TaqsitApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(paletteProvider);
    final lang = ref.watch(languageProvider);
    final router = ref.watch(routerProvider);
    final theme = buildGlassTheme(palette);

    return MaterialApp.router(
      title: 'نقطة البيع',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      theme: theme,

      // 🔒 الثيم الفاتح **إجباري**: `darkTheme` هو نفسه و`themeMode` ثابت.
      //
      // العطب الذي يمنعه هذا السطر: مع `ThemeMode.system` كان هاتف العامل
      // المضبوط على الوضع الليلي يفتح التطبيق بألوان داكنة، فتصير نصوص
      // البطاقات بيضاء على تعبئة فاتحة — أي غير مقروءة إطلاقاً. والتطبيق
      // زجاجي فاتح بطبيعته ولا نسخة داكنة له أصلاً.
      darkTheme: theme,
      themeMode: ThemeMode.light,

      builder: (context, child) {
        // 🔒 مفتاح إصلاح تبديل اللغة — عطب حقيقي دُفع ثمنه:
        //
        // شاشات الراوتر تُسجَّل نسخاً `const`. حين تتغيّر اللغة يرى Flutter أن
        // النسخة الجديدة **متطابقة** مع القديمة (نفس النوع ونفس المعاملات
        // الثابتة) فيتخطّى إعادة البناء كلّياً. النتيجة كانت خليطاً: المحتوى
        // المبني حديثاً يُترجم و**عناوين الخانات تبقى باللغة القديمة**.
        //
        // `KeyedSubtree` بمفتاح اللغة يجعل الشجرة كلّها ذات هويّة جديدة عند
        // كل تبديل، فتُهدم وتُبنى من الصفر بلا استثناء.
        // يحرسه اختبار widget يعيد إنتاج العطب بلا المفتاح.
        return KeyedSubtree(
          key: ValueKey('lang-$lang'),
          child: Directionality(
            textDirection: currentTextDirection,
            // مراقب الطباعة عن بُعد يُركَّب **مرّة واحدة** هنا قرب الجذر:
            // تركيبه في كل شاشة يعني مراقبين يتسابقون على نفس الأوامر
            // فيطبعون الوصل مرّتين.
            child: PrintJobHost(
              child: GlassBackground(
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
    );
  }
}
