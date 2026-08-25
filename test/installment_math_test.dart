import 'package:flutter_test/flutter_test.dart';
import 'package:taqsit/features/installments/installment_math.dart';

/// 🔒 اختبارات تحرس قواعد التقسيط المالية.
/// كل اختبار هنا يسقط عمداً لو كُسرت القاعدة التي يحرسها.
void main() {
  group('السعر بالتقسيط', () {
    test('كاش × (1 + النسبة)', () {
      expect(installmentTotal(10000, 10), closeTo(11000, 0.001));
      expect(installmentTotal(10000, 15), closeTo(11500, 0.001));
      expect(installmentTotal(10000, 25), closeTo(12500, 0.001));
      expect(installmentTotal(10000, 0), closeTo(10000, 0.001));
    });
  });

  group('توزيع الأشهر', () {
    test('جدول جديد: قسط موحّد = المطلوب ÷ عدد الأشهر', () {
      final e = distributeMonths(
        paidPerMonth: [0, 0, 0],
        amountToDistribute: 1200,
      );
      expect(e, [400, 400, 400]);
    });

    test('دفعة جزئية لا تغيّر الجدول', () {
      final e = distributeMonths(
        paidPerMonth: [200, 0, 0],
        amountToDistribute: 1200,
      );
      expect(e, [400, 400, 400]);
    });

    test('شهر مكتمل يبقى على قسطه والباقي يوزَّع على غير المكتمل', () {
      // 🔒 إضافة شهر: المطلوب لم يتغيّر (1200)، والأشهر صارت أربعة.
      final e = distributeMonths(
        paidPerMonth: [400, 100, 0, 0],
        amountToDistribute: 1200,
      );
      expect(e[0], closeTo(400, 0.01)); // مكتمل — مجمَّد
      // الباقي 800 على ثلاثة أشهر
      expect(e[1], closeTo(266.666, 0.01));
      expect(e[2], closeTo(266.666, 0.01));
      expect(e[3], closeTo(266.666, 0.01));
      expect(e.reduce((a, b) => a + b), closeTo(1200, 0.01));
    });

    test('شهر دُفع فيه أكثر من نصيبه الجديد يُجمَّد على ما دُفع', () {
      // الحالة المرضية: 350 في شهر ثم إضافة خمسة أشهر دفعة واحدة.
      final e = distributeMonths(
        paidPerMonth: [400, 350, 0, 0, 0, 0, 0, 0],
        amountToDistribute: 1200,
      );
      expect(e[0], closeTo(400, 0.01));
      expect(e[1], closeTo(350, 0.01)); // مجمَّد على المدفوع لا أقلّ منه
      // ولا شهر تظهر بطاقته «مدفوع أكثر من المطلوب»
      for (var i = 0; i < e.length; i++) {
        expect(e[i] >= 0, isTrue);
      }
      expect(e.reduce((a, b) => a + b), closeTo(1200, 0.01),
          reason: 'مجموع الحصص يجب أن يساوي المطلوب دائماً');
    });

    test('مجموع الحصص = المطلوب في كل التركيبات', () {
      const cases = [
        ([0.0, 0.0], 1000.0),
        ([500.0, 0.0], 1000.0),
        ([500.0, 500.0], 1000.0),
        ([333.0, 0.0, 0.0], 1000.0),
        ([1000.0, 0.0, 0.0, 0.0], 1000.0),
      ];
      for (final (paid, amount) in cases) {
        final e = distributeMonths(
          paidPerMonth: paid,
          amountToDistribute: amount,
        );
        expect(e.reduce((a, b) => a + b), closeTo(amount, 0.01),
            reason: 'المدفوع=$paid المطلوب=$amount');
      }
    });

    test('جدول فارغ لا يرمي', () {
      expect(
        distributeMonths(paidPerMonth: const [], amountToDistribute: 100),
        isEmpty,
      );
    });
  });

  group('القسط الشهري المعروض', () {
    test('حصّة الأشهر غير المكتملة', () {
      expect(
        monthlyAmount(paidPerMonth: [0, 0, 0], amountToDistribute: 1200),
        closeTo(400, 0.01),
      );
    });

    test('صفر حين يكتمل الجدول', () {
      expect(
        monthlyAmount(
          paidPerMonth: [400, 400, 400],
          amountToDistribute: 1200,
        ),
        closeTo(0, 0.01),
      );
    });
  });

  group('فيض الدفعة عبر الأشهر', () {
    test('🔒 دفعة أكبر من القسط تفيض للشهر التالي', () {
      final a = allocatePayment(
        paidPerMonth: [0, 0, 0],
        amountToDistribute: 1200,
        amount: 500,
      );
      expect(a.parts.length, 2);
      expect(a.parts[0].month, 0);
      expect(a.parts[0].amount, closeTo(400, 0.01));
      expect(a.parts[1].month, 1);
      expect(a.parts[1].amount, closeTo(100, 0.01));
      expect(a.unallocated, closeTo(0, 0.01));
    });

    test('الدفعة تبدأ من أقدم شهر غير مكتمل لا من الأول', () {
      final a = allocatePayment(
        paidPerMonth: [400, 0, 0],
        amountToDistribute: 1200,
        amount: 100,
      );
      expect(a.parts.single.month, 1);
    });

    test('دفعة تغطّي الجدول كلّه', () {
      final a = allocatePayment(
        paidPerMonth: [0, 0, 0],
        amountToDistribute: 1200,
        amount: 1200,
      );
      expect(a.allocated, closeTo(1200, 0.01));
      expect(a.unallocated, closeTo(0, 0.01));
    });

    test('🔒 الفائض عن كامل المتبقّي لا يُسجَّل بل يُبلَّغ عنه', () {
      final a = allocatePayment(
        paidPerMonth: [0, 0, 0],
        amountToDistribute: 1200,
        amount: 1500,
      );
      expect(a.allocated, closeTo(1200, 0.01));
      expect(a.unallocated, closeTo(300, 0.01));
    });

    test('الدفع في شهر بعينه يفيض لما بعده', () {
      final a = allocatePayment(
        paidPerMonth: [0, 0, 0],
        amountToDistribute: 1200,
        amount: 500,
        startMonth: 1,
      );
      expect(a.parts.first.month, 1);
      expect(a.parts.last.month, 2);
    });

    test('الدفع في شهر أخير يعود لما قبله بدل رفض المبلغ', () {
      final a = allocatePayment(
        paidPerMonth: [0, 0, 0],
        amountToDistribute: 1200,
        amount: 900,
        startMonth: 2,
      );
      // 400 في الشهر المقصود، ثم يلتفّ إلى ما قبله: 400 ثم 100.
      expect(a.allocated, closeTo(900, 0.01));
      expect(a.parts.map((p) => p.month).toList(), [0, 1, 2]);
      expect(a.parts[2].amount, closeTo(400, 0.01));
      expect(a.unallocated, closeTo(0, 0.01));
    });

    test('مبلغ صفر أو سالب لا يُسجّل شيئاً', () {
      expect(
        allocatePayment(
          paidPerMonth: [0],
          amountToDistribute: 100,
          amount: 0,
        ).parts,
        isEmpty,
      );
      expect(
        allocatePayment(
          paidPerMonth: [0],
          amountToDistribute: 100,
          amount: -50,
        ).parts,
        isEmpty,
      );
    });
  });

  group('حالة الشهر', () {
    final today = DateTime(2026, 6, 15);

    test('مسدَّد', () {
      expect(
        monthStatus(
          paid: 400,
          expected: 400,
          due: DateTime(2026, 5, 1),
          today: today,
        ),
        MonthStatus.paid,
      );
    });

    test('🔒 جزئي مضى موعده = متأخّر لا جزئي', () {
      expect(
        monthStatus(
          paid: 100,
          expected: 400,
          due: DateTime(2026, 5, 1),
          today: today,
        ),
        MonthStatus.late,
      );
    });

    test('جزئي لم يحل موعده', () {
      expect(
        monthStatus(
          paid: 100,
          expected: 400,
          due: DateTime(2026, 7, 1),
          today: today,
        ),
        MonthStatus.partial,
      );
    });

    test('قادم', () {
      expect(
        monthStatus(
          paid: 0,
          expected: 400,
          due: DateTime(2026, 7, 1),
          today: today,
        ),
        MonthStatus.upcoming,
      );
    });

    test('اليوم نفسه هو استحقاق حالّ — متأخّر لا قادم', () {
      expect(
        monthStatus(
          paid: 0,
          expected: 400,
          due: today,
          today: today,
        ),
        MonthStatus.late,
      );
    });
  });

  group('جدول التواريخ', () {
    test('نفس اليوم من كل شهر', () {
      final s = buildSchedule(DateTime(2026, 1, 10), 3);
      expect(s[0], DateTime(2026, 1, 10));
      expect(s[1], DateTime(2026, 2, 10));
      expect(s[2], DateTime(2026, 3, 10));
    });

    test('🔒 يوم 31 يُقصّ إلى آخر الشهر ولا ينزلق إلى الشهر التالي', () {
      final s = buildSchedule(DateTime(2026, 1, 31), 4);
      expect(s[1], DateTime(2026, 2, 28)); // 2026 ليست كبيسة
      expect(s[2], DateTime(2026, 3, 31));
      expect(s[3], DateTime(2026, 4, 30));
    });

    test('العبور إلى السنة التالية', () {
      final s = buildSchedule(DateTime(2026, 11, 5), 4);
      expect(s[2], DateTime(2027, 1, 5));
      expect(s[3], DateTime(2027, 2, 5));
    });

    test('سنة كبيسة', () {
      expect(dueDateFor(DateTime(2028, 1, 31), 1), DateTime(2028, 2, 29));
    });
  });
}
