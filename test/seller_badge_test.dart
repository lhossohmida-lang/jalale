import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taqsit/core/theme/palettes.dart';
import 'package:taqsit/core/widgets/glass.dart';

/// 🔒 شارة اسم الفاعل (§9) — **يقيس اللون فعلاً** لا يفترضه.
Future<void> pumpBadge(WidgetTester tester, String name,
    {bool compact = false}) =>
    tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(child: SellerBadge(name, compact: compact)),
      ),
    ));

void main() {
  testWidgets('🔒 اللون بنفسجي موحّد — مقيس من الويدجت', (tester) async {
    await pumpBadge(tester, 'أنيس');

    final text = tester.widget<Text>(find.text('أنيس'));
    expect(text.style?.color, Sem.actor,
        reason: 'لون اسم الفاعل يجب أن يكون البنفسجي الموحّد');

    final icon = tester.widget<Icon>(find.byIcon(Icons.person));
    expect(icon.color, Sem.actor);

    // الخلفية والحدّ مشتقّان من نفس اللون — لا لون ثانٍ يتسلّل.
    final container = tester.widget<Container>(
      find.ancestor(
        of: find.byIcon(Icons.person),
        matching: find.byType(Container),
      ).first,
    );
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.color!.r, closeTo(Sem.actor.r, 0.001));
    expect(
      (decoration.border! as Border).top.color.b,
      closeTo(Sem.actor.b, 0.001),
    );
  });

  testWidgets('🔒 الاسم الفارغ يُخفي الشارة تماماً', (tester) async {
    // الحركات القديمة بلا اسم: سطر فارغ أصدق من «غير معروف»، وتكرارها في
    // مئة سطر يُغرق السجل بلا فائدة.
    await pumpBadge(tester, '');
    expect(find.byIcon(Icons.person), findsNothing);
    expect(find.byType(Container), findsNothing);
  });

  testWidgets('🔒 المسافات وحدها تُعامل كاسم فارغ', (tester) async {
    await pumpBadge(tester, '   ');
    expect(find.byIcon(Icons.person), findsNothing);
  });

  testWidgets('🔒 الاسم الطويل يُقصّ ولا يفيض', (tester) async {
    const long = 'محمد الأمين بن عبد الرحمن الطويل جداً جداً جداً';
    await pumpBadge(tester, long);

    final text = tester.widget<Text>(find.text(long));
    expect(text.maxLines, 1);
    expect(text.overflow, TextOverflow.ellipsis);

    // العرض محدود بقيد صريح — بلا القيد تدفع الشارةُ بقيةَ السطر خارج الشاشة.
    final box = tester.widget<ConstrainedBox>(
      find.ancestor(
        of: find.text(long),
        matching: find.byType(ConstrainedBox),
      ).first,
    );
    expect(box.constraints.maxWidth, 140);

    expect(tester.takeException(), isNull);
  });

  testWidgets('النسخة المضغوطة أصغر وأضيق', (tester) async {
    const name = 'اسم طويل نوعاً ما هنا';
    await pumpBadge(tester, name, compact: true);
    final box = tester.widget<ConstrainedBox>(
      find.ancestor(
        of: find.text(name),
        matching: find.byType(ConstrainedBox),
      ).first,
    );
    expect(box.constraints.maxWidth, 90);

    final text = tester.widget<Text>(find.text(name));
    expect(text.style?.fontSize, 11);
  });
}
