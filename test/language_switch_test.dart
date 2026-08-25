import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taqsit/core/i18n/i18n.dart';

/// 🔒 عطب تبديل اللغة — يُعاد إنتاجه هنا ثم يُثبت إصلاحه.
///
/// القصّة: شاشات الراوتر تُسجَّل نسخاً `const`. حين تتغيّر اللغة يرى Flutter
/// أن النسخة الجديدة **متطابقة** مع القديمة (نفس النوع ونفس المعاملات
/// الثابتة) فيتخطّى إعادة البناء كلّياً. النتيجة كانت خليطاً: ما يُبنى حديثاً
/// يُترجم، و**عناوين الخانات تبقى باللغة القديمة**.
///
/// الإصلاح: لفّ الشجرة في `MaterialApp.builder` بـ
/// `KeyedSubtree(key: ValueKey(languageCode))` — مفتاح جديد = هويّة جديدة =
/// هدمٌ وبناءٌ من الصفر بلا استثناء.

/// شاشة `const` تشبه ما يسجّله الراوتر تماماً.
class _ConstScreen extends StatelessWidget {
  const _ConstScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(child: Text(tr('نقطة البيع'))),
      );
}

/// غلاف يحاكي `MaterialApp.builder`، مع أو بلا المفتاح.
class _Harness extends StatefulWidget {
  const _Harness({super.key, required this.withKey});
  final bool withKey;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  String _lang = 'ar';

  void switchLanguage() {
    debugSetLanguage('fr');
    setState(() => _lang = 'fr');
  }

  @override
  Widget build(BuildContext context) {
    const screen = _ConstScreen();
    return MaterialApp(
      home: widget.withKey
          ? KeyedSubtree(key: ValueKey('lang-$_lang'), child: screen)
          : screen,
    );
  }
}

void main() {
  setUp(() => debugSetLanguage('ar'));
  tearDown(() => debugSetLanguage('ar'));

  testWidgets('🔒 بلا المفتاح: النصّ يبقى بالعربية بعد التبديل — العطب',
      (tester) async {
    final key = GlobalKey<_HarnessState>();
    await tester.pumpWidget(_Harness(key: key, withKey: false));
    expect(find.text('نقطة البيع'), findsOneWidget);

    key.currentState!.switchLanguage();
    await tester.pump();

    // إعادة إنتاج العطب: الشاشة const فلم تُبنَ من جديد.
    expect(find.text('نقطة البيع'), findsOneWidget,
        reason: 'هذا هو العطب نفسه — النصّ العربي ما زال معروضاً');
    expect(find.text('Point de vente'), findsNothing);
  });

  testWidgets('🔒 مع KeyedSubtree: النصّ يُترجم فوراً — الإصلاح',
      (tester) async {
    final key = GlobalKey<_HarnessState>();
    await tester.pumpWidget(_Harness(key: key, withKey: true));
    expect(find.text('نقطة البيع'), findsOneWidget);

    key.currentState!.switchLanguage();
    await tester.pump();

    expect(find.text('Point de vente'), findsOneWidget,
        reason: 'المفتاح الجديد يهدم الشجرة ويبنيها باللغة الجديدة');
    expect(find.text('نقطة البيع'), findsNothing);
  });

  group('دوال الترجمة', () {
    test('السقوط الآمن يُرجع العربية إن غابت الترجمة', () {
      debugSetLanguage('fr');
      expect(tr('نصّ لم يُترجم بعد إطلاقاً'), 'نصّ لم يُترجم بعد إطلاقاً');
    });

    test('الترجمة تعمل حين توجد', () {
      debugSetLanguage('fr');
      expect(tr('نقطة البيع'), 'Point de vente');
    });

    test('العربية تُرجع المفتاح نفسه بلا بحث', () {
      debugSetLanguage('ar');
      expect(tr('نقطة البيع'), 'نقطة البيع');
    });

    test('trf يستوفي القيم', () {
      debugSetLanguage('ar');
      expect(trf('الصف {0}: «{1}»', [7, 'س']), 'الصف 7: «س»');
    });

    test('اتّجاه النصّ يتبع اللغة', () {
      debugSetLanguage('ar');
      expect(currentTextDirection, TextDirection.rtl);
      debugSetLanguage('fr');
      expect(currentTextDirection, TextDirection.ltr);
    });
  });

  group('🔒 ملف الفرنسية سليم', () {
    test('لا فاصلة عليا عادية داخل النصوص الفرنسية', () {
      // `'` تُنهي نصّ Dart فتكسر الملف كلّه. القاعدة: الطباعية `’` حصراً.
      // الملف يُترجم أصلاً وإلا لما بُني الاختبار — هذا يحرس المستقبل.
      debugSetLanguage('fr');
      final translated = [
        tr('اليوم'),
        tr('المخزون'),
        tr('تعديل منتج'),
      ];
      for (final t in translated) {
        expect(t.contains("'"), isFalse,
            reason: 'استعمل الفاصلة الطباعية ’ لا العادية في «$t»');
      }
    });
  });
}
