import 'package:flutter_test/flutter_test.dart';
import 'package:taqsit/features/installments/installment_math.dart';
import 'package:taqsit/features/installments/installment_ops.dart';
import 'package:taqsit/models/installment_account.dart';

/// 🔒 اختبارات الثابت المحاسبي الأهم: **المجموع لا يتغيّر أبداً بعد البيع**.

InstallmentAccount makeAccount({
  double cash = 10000,
  double rate = 20,
  double down = 0,
  int months = 3,
  DateTime? first,
}) {
  final total = installmentTotal(cash, rate);
  return InstallmentAccount(
    id: 'acc1',
    customerId: 'c1',
    customerName: 'زبون',
    customerPhone: '0555',
    cashTotal: cash,
    ratePercent: rate,
    total: total,
    downPayment: down,
    dueDates: buildSchedule(first ?? DateTime(2026, 1, 10), months),
    createdAt: DateTime(2026, 1, 10),
  );
}

InstallmentAccount pay(
  InstallmentAccount a,
  double amount, {
  int startMonth = 0,
  DateTime? when,
}) {
  final r = addPayment(
    a,
    amount: amount,
    date: when ?? DateTime(2026, 2, 10),
    entryId: 'e${a.entries.length}',
    createdBy: 'u1',
    createdByName: 'البائع',
    startMonth: startMonth,
  );
  expect(r.ok, isTrue, reason: r.error);
  return r.account;
}

void main() {
  group('🔒 المجموع مثبَّت لحظة البيع', () {
    test('السعر بالتقسيط = كاش × (1 + النسبة)', () {
      final a = makeAccount(cash: 10000, rate: 20);
      expect(a.total, closeTo(12000, 0.01));
      expect(a.monthly, closeTo(4000, 0.01));
    });

    test('أي تسلسل عمليات يُبقي المجموع ثابتاً', () {
      var a = makeAccount(cash: 10000, rate: 20, down: 2000, months: 4);
      const fixed = 12000.0;
      expect(a.total, closeTo(fixed, 0.01));

      a = pay(a, 1000);
      expect(a.total, closeTo(fixed, 0.01), reason: 'بعد دفعة');

      a = addMonths(a, count: 2).account;
      expect(a.total, closeTo(fixed, 0.01), reason: 'بعد إضافة شهرين');

      a = addWithdrawal(a,
              amount: 500,
              date: DateTime(2026, 3, 1),
              entryId: 'w1',
              createdBy: 'u1',
              createdByName: 'البائع')
          .account;
      expect(a.total, closeTo(fixed, 0.01), reason: 'بعد سحب');

      a = pay(a, 3000);
      expect(a.total, closeTo(fixed, 0.01), reason: 'بعد دفعة كبيرة');

      a = removeMonth(a, a.monthCount - 1).account;
      expect(a.total, closeTo(fixed, 0.01), reason: 'بعد حذف شهر');

      // المجموع نفسه لم يمسّه شيء، والمتبقّي وحده تحرّك.
      expect(a.remaining, closeTo(12000 + 500 - 2000 - 4000, 0.01));
    });

    test('العربون يدخل المدفوع ولا ينقص المجموع', () {
      final a = makeAccount(cash: 10000, rate: 20, down: 3000, months: 3);
      expect(a.total, closeTo(12000, 0.01));
      expect(a.paidTotal, closeTo(3000, 0.01));
      expect(a.remaining, closeTo(9000, 0.01));
      // القسط الشهري = (المجموع − المدفوع مبدئياً) ÷ عدد الأشهر
      expect(a.monthly, closeTo(3000, 0.01));
    });
  });

  group('الدفع الحرّ', () {
    test('دفعة تذهب لأقدم شهر غير مكتمل والفائض يفيض', () {
      var a = makeAccount(cash: 3000, rate: 0, months: 3); // 1000 شهرياً
      a = pay(a, 1500);
      expect(a.paidPerMonth[0], closeTo(1000, 0.01));
      expect(a.paidPerMonth[1], closeTo(500, 0.01));
      expect(a.remaining, closeTo(1500, 0.01));
    });

    test('🔒 الفائض عن المتبقّي لا يُسجَّل ويُبلَّغ عنه', () {
      final a = makeAccount(cash: 3000, rate: 0, months: 3);
      final r = addPayment(a,
          amount: 5000,
          date: DateTime(2026, 2, 1),
          entryId: 'e1',
          createdBy: 'u',
          createdByName: 'ب');
      expect(r.ok, isTrue);
      expect(r.unallocated, closeTo(2000, 0.01));
      expect(r.account.paidTotal, closeTo(3000, 0.01));
      expect(r.account.remaining, closeTo(0, 0.01));
    });

    test('الدفع في شهر بعينه', () {
      var a = makeAccount(cash: 3000, rate: 0, months: 3);
      a = pay(a, 1000, startMonth: 2);
      expect(a.paidPerMonth[0], closeTo(0, 0.01));
      expect(a.paidPerMonth[2], closeTo(1000, 0.01));
    });

    test('مبلغ غير موجب مرفوض برسالة', () {
      final r = addPayment(makeAccount(),
          amount: 0,
          date: DateTime(2026, 1, 1),
          entryId: 'e',
          createdBy: '',
          createdByName: '');
      expect(r.ok, isFalse);
      expect(r.error, isNotNull);
    });

    test('كل دفعة تحمل فاعلها', () {
      final a = pay(makeAccount(), 1000);
      expect(a.entries.single.createdBy, 'u1');
      expect(a.entries.single.createdByName, 'البائع');
    });
  });

  group('إضافة شهر', () {
    test('🔒 تعيد التوزيع ولا تغيّر المجموع ولا النسبة', () {
      var a = makeAccount(cash: 12000, rate: 0, months: 3); // 4000 شهرياً
      expect(a.monthly, closeTo(4000, 0.01));
      final rate = a.ratePercent;

      a = addMonths(a, count: 1).account;
      expect(a.monthCount, 4);
      expect(a.total, closeTo(12000, 0.01));
      expect(a.ratePercent, rate);
      expect(a.monthly, closeTo(3000, 0.01)); // 12000 ÷ 4
    });

    test('بعد دفعات: الشهر المكتمل يبقى والباقي يوزَّع', () {
      var a = makeAccount(cash: 12000, rate: 0, months: 3);
      a = pay(a, 4000); // أكمل الشهر الأول
      a = addMonths(a, count: 1).account;
      final exp = a.expectedPerMonth;
      expect(exp[0], closeTo(4000, 0.01));
      expect(exp[1], closeTo(8000 / 3, 0.01));
      expect(exp.reduce((x, y) => x + y), closeTo(12000, 0.01));
    });

    test('تاريخ الشهر المضاف يتبع الجدول', () {
      final a = addMonths(
        makeAccount(months: 3, first: DateTime(2026, 1, 31)),
        count: 1,
      ).account;
      expect(a.dueDates.last, DateTime(2026, 4, 30));
    });

    test('عدد غير موجب مرفوض', () {
      expect(addMonths(makeAccount(), count: 0).ok, isFalse);
    });
  });

  group('حذف شهر', () {
    test('🔒 شهر فيه دفعات مرفوض برسالة', () {
      var a = makeAccount(cash: 3000, rate: 0, months: 3);
      a = pay(a, 500); // في الشهر الأول
      final r = removeMonth(a, 0);
      expect(r.ok, isFalse);
      expect(r.error, contains('دفعات'));
      expect(r.account.monthCount, 3, reason: 'لا يتغيّر شيء عند الرفض');
    });

    test('شهر فارغ يُحذف والتوزيعات تنزاح', () {
      var a = makeAccount(cash: 3000, rate: 0, months: 3);
      a = pay(a, 1000); // الشهر 0 مكتمل
      final r = removeMonth(a, 2); // آخر شهر فارغ
      expect(r.ok, isTrue);
      expect(r.account.monthCount, 2);
      expect(r.account.paidPerMonth[0], closeTo(1000, 0.01));
      expect(r.account.total, closeTo(3000, 0.01));
    });

    test('حذف شهر قبل شهر فيه دفعات يزيح التوزيعات', () {
      var a = makeAccount(cash: 3000, rate: 0, months: 3);
      a = pay(a, 1000, startMonth: 2); // كل شيء في الشهر 2
      final r = removeMonth(a, 0); // الشهر 0 فارغ
      expect(r.ok, isTrue);
      expect(r.account.monthCount, 2);
      // ما كان في الشهر 2 صار في الشهر 1 — لا في الشهر 2 غير الموجود
      expect(r.account.paidPerMonth[1], closeTo(1000, 0.01));
      expect(r.account.paidTotal, closeTo(1000, 0.01));
    });

    test('لا يُحذف آخر شهر في الجدول', () {
      expect(removeMonth(makeAccount(months: 1), 0).ok, isFalse);
    });
  });

  group('السحب', () {
    test('🔒 السحب يزيد الباقي ولا يمسّ المجموع', () {
      final a = makeAccount(cash: 3000, rate: 0, months: 3);
      final r = addWithdrawal(a,
          amount: 600,
          date: DateTime(2026, 2, 1),
          entryId: 'w',
          createdBy: 'u1',
          createdByName: 'البائع');
      expect(r.ok, isTrue);
      expect(r.account.total, closeTo(3000, 0.01));
      expect(r.account.remaining, closeTo(3600, 0.01));
      // القسط الشهري ارتفع من تلقائه لأنه مشتقّ
      expect(r.account.monthly, closeTo(1200, 0.01));
    });

    test('السحب يحمل فاعله', () {
      final r = addWithdrawal(makeAccount(),
          amount: 100,
          date: DateTime(2026, 2, 1),
          entryId: 'w',
          createdBy: 'u9',
          createdByName: 'العامل');
      expect(r.account.withdrawals.single.createdByName, 'العامل');
    });
  });

  group('اكتمال الحساب', () {
    test('🔒 يُغلق عند باقٍ = صفر', () {
      var a = makeAccount(cash: 3000, rate: 0, months: 3);
      expect(a.isSettled, isFalse);
      expect(a.closedAt, isNull);
      a = pay(a, 3000);
      expect(a.isSettled, isTrue);
      expect(a.closedAt, isNotNull);
      expect(a.remaining, closeTo(0, 0.01));
    });

    test('سحب بعد السداد يعيد فتح الحساب', () {
      var a = makeAccount(cash: 3000, rate: 0, months: 3);
      a = pay(a, 3000);
      expect(a.closedAt, isNotNull);
      a = addWithdrawal(a,
              amount: 200,
              date: DateTime(2026, 5, 1),
              entryId: 'w',
              createdBy: '',
              createdByName: '')
          .account;
      expect(a.isSettled, isFalse);
      expect(a.closedAt, isNull, reason: 'دين حقيقي لا يجوز أن يبقى مخفياً');
    });

    test('دفعة على حساب مسدَّد مرفوضة', () {
      var a = makeAccount(cash: 3000, rate: 0, months: 3);
      a = pay(a, 3000);
      final r = addPayment(a,
          amount: 100,
          date: DateTime(2026, 6, 1),
          entryId: 'x',
          createdBy: '',
          createdByName: '');
      expect(r.ok, isFalse);
    });
  });

  group('حالات الأشهر والتنبيهات', () {
    test('الأشهر المتأخّرة تُرصد بالأقدم', () {
      final a = makeAccount(
        cash: 3000,
        rate: 0,
        months: 3,
        first: DateTime(2026, 1, 10),
      );
      final late = a.lateMonths(DateTime(2026, 3, 15));
      expect(late, [0, 1, 2]);
    });

    test('شهر مسدَّد لا يظهر متأخّراً', () {
      var a = makeAccount(
        cash: 3000,
        rate: 0,
        months: 3,
        first: DateTime(2026, 1, 10),
      );
      a = pay(a, 1000);
      expect(a.lateMonths(DateTime(2026, 2, 15)), [1]);
    });
  });

  group('الذهاب والإياب عبر Firestore', () {
    test('الحساب يُعاد بناؤه بأرقامه كلّها', () {
      var a = makeAccount(cash: 10000, rate: 15, down: 1000, months: 4);
      a = pay(a, 2000);
      a = addWithdrawal(a,
              amount: 300,
              date: DateTime(2026, 3, 1),
              entryId: 'w',
              createdBy: 'u',
              createdByName: 'ب')
          .account;

      final back = InstallmentAccount.fromMap('acc1', a.toMap());
      expect(back.total, closeTo(a.total, 0.01));
      expect(back.remaining, closeTo(a.remaining, 0.01));
      expect(back.monthCount, a.monthCount);
      expect(back.paidPerMonth, a.paidPerMonth);
      expect(back.entries.length, a.entries.length);
      expect(back.entries.first.allocations.length,
          a.entries.first.allocations.length);
      expect(back.dueDates, a.dueDates);
    });
  });
}
