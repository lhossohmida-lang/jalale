import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 🔒 عطب «الدوران الأبدي» — يُعاد إنتاجه ثم يُثبت إصلاحه.
///
/// القصّة: حسابٌ أُنشئ من وحدة تحكّم Firebase يُنشئ مستخدم Auth **فقط** بلا
/// مستند `user_store_map`. البوابة كانت تختصر ثلاث حالات في شرط واحد
/// (`user == null`) فتعرض لكلّها دائرةً تدور: لا نصّ، ولا زرّ، ولا حتى خروج.
/// المستخدم يظن أنه «لا يستطيع الدخول» وهو داخلٌ فعلاً.
///
/// القاعدة: **كل انتظار ينتهي إلى نتيجة أو إلى تفسير وخيار.**

/// خريطة الربط كما يراها التطبيق.
typedef Mapping = AsyncValue<String?>;

/// البوابة القديمة — تُبقى هنا **عمداً** لإثبات أن الاختبار يرصد العطب.
Widget oldGuard(Mapping mapping) {
  final storeId = mapping.value;
  if (storeId == null) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
  return const Scaffold(body: Center(child: Text('POS')));
}

/// البوابة المصلَحة: تفصل الحالات الثلاث.
Widget newGuard(Mapping mapping) {
  if (mapping.hasError) {
    return const Scaffold(body: Center(child: Text('SETUP_ERROR')));
  }
  if (mapping.isLoading) {
    return const Scaffold(body: Center(child: Text('LOADING')));
  }
  if (mapping.value == null) {
    return const Scaffold(body: Center(child: Text('SETUP')));
  }
  return const Scaffold(body: Center(child: Text('POS')));
}

Future<void> pump(WidgetTester tester, Widget child) =>
    tester.pumpWidget(MaterialApp(home: child));

void main() {
  const loading = AsyncValue<String?>.loading();
  const noStore = AsyncValue<String?>.data(null);
  const linked = AsyncValue<String?>.data('store123');
  final failed = AsyncValue<String?>.error(
    Exception('permission-denied'),
    StackTrace.empty,
  );

  group('🔒 إعادة إنتاج العطب في البوابة القديمة', () {
    testWidgets('حساب بلا محل ← دائرة تدور بلا تفسير', (tester) async {
      await pump(tester, oldGuard(noStore));
      expect(find.byType(CircularProgressIndicator), findsOneWidget,
          reason: 'هذا هو العطب: انتظار أبدي لحالة لن تتغيّر أبداً');
      // ولا مخرج: لا نصّ ولا زرّ.
      expect(find.byType(Text), findsNothing);
      expect(find.byType(TextButton), findsNothing);
    });

    testWidgets('خطأ القواعد ← نفس الدائرة، لا تمييز', (tester) async {
      await pump(tester, oldGuard(failed));
      expect(find.byType(CircularProgressIndicator), findsOneWidget,
          reason: 'القواعد غير المنشورة تبدو كالتحميل تماماً');
    });
  });

  group('🔒 البوابة المصلَحة تفصل الحالات', () {
    testWidgets('يُحمَّل ← شاشة تحميل', (tester) async {
      await pump(tester, newGuard(loading));
      expect(find.text('LOADING'), findsOneWidget);
    });

    testWidgets('داخل بلا محل ← شاشة إنشاء المحل لا دائرة', (tester) async {
      await pump(tester, newGuard(noStore));
      expect(find.text('SETUP'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing,
          reason: 'الحالة النهائية لا يجوز أن تُعرض كتحميل');
    });

    testWidgets('خطأ ← شاشة خطأ مميَّزة عن التحميل', (tester) async {
      await pump(tester, newGuard(failed));
      expect(find.text('SETUP_ERROR'), findsOneWidget);
      expect(find.text('LOADING'), findsNothing);
    });

    testWidgets('مرتبط ← التطبيق', (tester) async {
      await pump(tester, newGuard(linked));
      expect(find.text('POS'), findsOneWidget);
    });

    testWidgets('🔒 لا حالة تنتهي إلى دائرة بلا مخرج', (tester) async {
      // الحالات الأربع كلّها يجب أن تُعرض بنصّ يفهمه المستخدم.
      for (final m in [loading, noStore, linked, failed]) {
        await pump(tester, newGuard(m));
        expect(find.byType(Text), findsWidgets,
            reason: 'كل حالة تحتاج نصّاً يشرحها');
      }
    });
  });
}
