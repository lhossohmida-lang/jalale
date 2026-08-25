import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/prefs.dart';
import 'features/auth/login_screen.dart';
import 'features/printing/pdf_theme.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // الإعدادات المحلّية أولاً: `tr()` دالة عامة تقرأ اللغة بلا await، فلا
  // يجوز أن تُبنى أي شاشة قبل تحميلها.
  await AppPrefs.load();

  // الخط العربي يُحمَّل مسبقاً: تحميله عند أول وصل يضيف تأخيراً محسوساً
  // بالضبط في اللحظة التي يقف فيها الزبون ينتظر.
  unawaitedLoadFonts();

  final error = await _initFirebase();

  runApp(
    ProviderScope(
      child: error == null
          ? const TaqsitApp()
          : MaterialApp(
              debugShowCheckedModeBanner: false,
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: NotConfiguredScreen(details: error),
              ),
            ),
    ),
  );
}

/// يهيّئ Firebase ويُرجع رسالة الخطأ، أو null عند النجاح.
///
/// لماذا لا نترك الاستثناء ينتشر؟ لأن الانهيار عند الإقلاع يُظهر شاشة سوداء
/// أو رسالة إنجليزية عن `[core/not-initialized]` لا تدلّ صاحبَ المحل على شيء.
/// [NotConfiguredScreen] تقول بالضبط ما ينقص.
Future<String?> _initFirebase() async {
  if (DefaultFirebaseOptions.isPlaceholder) {
    return 'lib/firebase_options.dart ما زال يحمل قيم REPLACE_ME';
  }
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    // 🔒 الاستمرارية المحلّية هي ما يجعل التطبيق يعمل **دون إنترنت**:
    // القراءات تأتي من الذاكرة المخبَّأة والكتابات تُصفّ وتُرسل عند عودة
    // الشبكة. بدونها يتجمّد البيع كلّما انقطع الاتصال — وهو ينقطع كثيراً.
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
    return null;
  } catch (e) {
    return '$e';
  }
}

void unawaitedLoadFonts() {
  PdfFonts.ensureLoaded().catchError((Object _) {
    // فشل تحميل الخط لا يمنع الإقلاع؛ يظهر أثره عند أول طباعة برسالة واضحة.
  });
}
