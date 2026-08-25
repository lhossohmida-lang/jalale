import 'package:flutter_test/flutter_test.dart';
import 'package:taqsit/features/reports/finance.dart';
import 'package:taqsit/models/cashbox.dart';
import 'package:taqsit/models/sale.dart';

/// 🔒 محاسبة التقارير — كل اختبار هنا يحرس قاعدة كلّفت مالاً حين كُسرت.

final _day = DateTime(2026, 8, 25, 12);
final _from = DateTime(2026, 8, 25);
final _to = DateTime(2026, 8, 25, 23, 59, 59);

CashTx tx(CashTxType type, double amount, {String note = ''}) => CashTx(
      id: 't${type.id}$amount',
      type: type,
      amount: amount,
      date: _day,
      note: note,
    );

Sale sale({
  required double price,
  required double cost,
  int qty = 1,
  double? paid,
}) =>
    Sale(
      id: 's',
      items: [
        SaleItem(
          productId: 'p',
          name: 'سلعة',
          quantity: qty,
          unitPrice: price,
          unitCost: cost,
        ),
      ],
      total: price * qty,
      paidAmountOrNull: paid,
      date: _day,
    );

PeriodReport report(List<Sale> sales, List<CashTx> txs) =>
    buildReport(sales: sales, transactions: txs, from: _from, to: _to);

void main() {
  group('🔒 جدول أنواع الحركات', () {
    test('شراء البضاعة: خارج المصاريف وخارج النقد الخارج، ويُنقص الرصيد', () {
      final r = report(
        [sale(price: 3000, cost: 1800)],
        [tx(CashTxType.purchase, 5000)],
      );
      expect(r.expenses, 0, reason: 'الشراء ليس مصروفاً');
      expect(r.purchases, 5000, reason: 'يُعرض في سطره');
      expect(r.netProfit, 1200, reason: 'الفائدة لا تتأثّر بالشراء');
      expect(cashBalance([tx(CashTxType.purchase, 5000)]), -5000,
          reason: 'لكنه يُنقص رصيد الدرج فعلاً');
      expect(r.cashOut, 0);
    });

    test('سحب الأرباح: خارج المصاريف والنقد الخارج معاً، ويُنقص الرصيد', () {
      final r = report(
        [sale(price: 3000, cost: 1800)],
        [tx(CashTxType.profitWithdrawal, 1000)],
      );
      expect(r.expenses, 0);
      expect(r.profitWithdrawals, 1000, reason: 'يُعرض في سطر وحده');
      expect(r.netProfit, 1200);
      expect(r.cashOut, 0);
      expect(cashBalance([tx(CashTxType.profitWithdrawal, 1000)]), -1000);
    });

    test('🔒 الإرجاع: خارج المصاريف، داخل النقد الخارج والرصيد', () {
      final t = tx(CashTxType.saleReturn, 1500);
      expect(t.type.isExpense, isFalse,
          reason: 'العطب الأصلي: كان يُسجَّل expense فيُخصم مرّتين');
      expect(t.type.isCashOut, isTrue, reason: 'لكنه نقدٌ خرج فعلاً');
      expect(cashBalance([t]), -1500);
    });

    test('المصروف وحده يجمع الصفتين', () {
      expect(CashTxType.expense.isExpense, isTrue);
      expect(CashTxType.expense.isCashOut, isTrue);
    });
  });

  group('🔒 الإرجاع لا يُخصم مرّتين', () {
    test('إرجاع جزئي ⇒ الفائدة تنقص بهامش السلعة فقط (600 لا −900)', () {
      // فاتورة سلعتين بـ1500 للواحدة (كلفة 900)، أُرجعت واحدة.
      // بعد الإرجاع تصير الفاتورة سلعةً واحدة: 1500 بكلفة 900.
      final after = sale(price: 1500, cost: 900);
      final r = report([after], [tx(CashTxType.saleReturn, 1500)]);

      expect(r.grossProfit, 600, reason: '1500 − 900');
      expect(r.expenses, 0, reason: 'الإرجاع ليس مصروفاً');
      expect(r.netProfit, 600,
          reason: 'الخطأ القديم كان يعطي 600 − 1500 = −900');

      // والنقد يعكس الحركة الحقيقية: 3000 دخلت و1500 خرجت.
      final r2 = report(
        [after],
        [tx(CashTxType.sale, 3000), tx(CashTxType.saleReturn, 1500)],
      );
      expect(r2.netCash, 1500);
    });

    test('🔒 إرجاع كامل ⇒ الفائدة صفر لا سالبة', () {
      // الفاتورة فرغت فحُذفت: لا مبيعات ولا كلفة، وحركة إرجاع بقيمتها.
      final r = report(const [], [tx(CashTxType.saleReturn, 3000)]);
      expect(r.grossProfit, 0);
      expect(r.netProfit, 0, reason: 'صفر — لا −3000');
      expect(r.expenses, 0);
      expect(r.netCash, -3000, reason: 'النقد وحده هو ما خرج');
    });

    test('لو عُدّ الإرجاع مصروفاً لظهر الخصم المزدوج — إثبات الفرق', () {
      final correct = report(
        [sale(price: 1500, cost: 900)],
        [tx(CashTxType.saleReturn, 1500)],
      );
      final wrong = report(
        [sale(price: 1500, cost: 900)],
        [tx(CashTxType.expense, 1500)],
      );
      expect(correct.netProfit, 600);
      expect(wrong.netProfit, -900);
      expect(correct.netProfit - wrong.netProfit, 1500,
          reason: 'الفارق = قيمة الإرجاع كاملةً — وهو الخصم المزدوج');
    });
  });

  group('🔒 توزيع مال الإرجاع', () {
    test('نقدي مدفوع كاملاً: كل المُرجَع نقداً', () {
      final s = splitReturn(paidAmount: 3000, oldTotal: 3000, newTotal: 1500);
      expect(s.cashRefund, 1500);
      expect(s.debtDrop, 0);
      expect(s.newPaidAmount, 1500);
    });

    test('كريدي دُفع 1000 من 3000، أُرجع 1500: لا نقد، الذمّة تنقص', () {
      final s = splitReturn(paidAmount: 1000, oldTotal: 3000, newTotal: 1500);
      expect(s.cashRefund, 0, reason: 'المدفوع لا يتجاوز الفاتورة الجديدة');
      expect(s.debtDrop, 1500);
      expect(s.newPaidAmount, 1000);
    });

    test('كريدي دُفع 1000، أُرجع الكل: نقد 1000 وذمّة 2000', () {
      final s = splitReturn(paidAmount: 1000, oldTotal: 3000, newTotal: 0);
      expect(s.cashRefund, 1000);
      expect(s.debtDrop, 2000);
    });

    test('🔒 cashRefund + debtDrop = قيمة المُرجَع — لأي مبلغ مدفوع', () {
      const oldTotal = 3000.0;
      for (final newTotal in [0.0, 500.0, 1500.0, 2999.0]) {
        for (final paid in [0.0, 250.0, 1000.0, 1500.0, 2000.0, 3000.0]) {
          final s = splitReturn(
            paidAmount: paid,
            oldTotal: oldTotal,
            newTotal: newTotal,
          );
          expect(s.total, closeTo(oldTotal - newTotal, 0.001),
              reason: 'مدفوع=$paid جديد=$newTotal — لا مال يُخترع ولا يُبتلع');
          expect(s.cashRefund >= 0, isTrue);
          expect(s.debtDrop >= 0, isTrue);
        }
      }
    });
  });

  group('🔒 الفائدة ليست النقد', () {
    test('بيع كريدي: الفائدة موجبة والنقد صفر', () {
      // بيعت بضاعة بـ3000 كلفتها 1800 كريدياً — لم يدخل الدرج شيء.
      final r = report([sale(price: 3000, cost: 1800, paid: 0)], const []);
      expect(r.netProfit, 1200, reason: 'الفائدة تحقّقت لحظة البيع');
      expect(r.netCash, 0, reason: 'ولا دينار دخل الدرج');
      expect(r.netProfit == r.netCash, isFalse,
          reason: 'خلط الرقمين هو أصل معظم الشكاوى');
    });

    test('إيداع نقدي يزيد النقد بلا فائدة', () {
      final r = report(const [], [tx(CashTxType.manualIn, 1000)]);
      expect(r.netCash, 1000);
      expect(r.netProfit, 0, reason: 'لا بيع — نقدٌ دخل فقط');
    });
  });

  group('🔒 التوافق الرجعي: التصنيف بالملاحظة', () {
    test('حركة قديمة بملاحظة «سحب أرباح» لا تُعدّ مصروفاً', () {
      final t = tx(CashTxType.manualOut, 2000, note: 'سحب أرباح نهاية اليوم');
      expect(t.effectiveType, CashTxType.profitWithdrawal);
      final r = report(const [], [t]);
      expect(r.expenses, 0);
      expect(r.profitWithdrawals, 2000);
    });

    test('«إغلاق الصندوق» تُصنَّف سحب أرباح', () {
      expect(
        tx(CashTxType.manualOut, 500, note: 'إغلاق الصندوق').effectiveType,
        CashTxType.profitWithdrawal,
      );
    });

    test('ملاحظة «إرجاع» تُصنَّف إرجاعاً لا مصروفاً', () {
      final t = tx(CashTxType.manualOut, 700, note: 'إرجاع سلعة للزبون');
      expect(t.effectiveType, CashTxType.saleReturn);
      expect(report(const [], [t]).expenses, 0);
    });

    test('النوع الصريح يغلب الملاحظة', () {
      final t = tx(CashTxType.expense, 300, note: 'شراء أكياس');
      expect(t.effectiveType, CashTxType.expense,
          reason: 'من كتب النوع صراحةً قصده');
    });
  });

  group('حدود الفترات', () {
    test('🔒 إغلاق صندوق اليوم يبدأ اليوم المحاسبي منه', () {
      final now = DateTime(2026, 8, 25, 20);
      final close = DateTime(2026, 8, 25, 14);
      expect(accountingDayStart(close, now), close);
    });

    test('🔒 إغلاق قديم لا يمدّ «اليوم» إلى أيام مضت', () {
      final now = DateTime(2026, 8, 25, 20);
      final oldClose = DateTime(2026, 8, 22, 21);
      expect(accountingDayStart(oldClose, now), DateTime(2026, 8, 25),
          reason: 'وإلا قرأ صاحب المحل مبيعات ثلاثة أيام كأنها مبيعات اليوم');
    });

    test('🔒 السهر بعد منتصف الليل لا يقسم الليلة بين يومين', () {
      // أُغلق الصندوق 22:30 والبيع مستمرّ حتى 01:00 — ليلة عمل واحدة.
      final close = DateTime(2026, 8, 24, 22, 30);
      final now = DateTime(2026, 8, 25, 1);
      expect(accountingDayStart(close, now), close,
          reason: 'شرط «نفس اليوم التقويمي» وحده كان سيقسم الليلة');
    });

    test('حدّ الـ24 ساعة هو الفاصل', () {
      final close = DateTime(2026, 8, 24, 10);
      expect(accountingDayStart(close, DateTime(2026, 8, 25, 9)), close,
          reason: '23 ساعة — ما زال نفس يوم العمل');
      expect(accountingDayStart(close, DateTime(2026, 8, 25, 11)),
          DateTime(2026, 8, 25),
          reason: '25 ساعة — إغلاق منسيّ، ابدأ من منتصف الليل');
    });

    test('بلا إغلاق إطلاقاً ⇒ منتصف الليل', () {
      final now = DateTime(2026, 8, 25, 3);
      expect(accountingDayStart(null, now), DateTime(2026, 8, 25));
    });

    test('الفترة تشمل حدّيها', () {
      final r = buildReport(
        sales: [sale(price: 1000, cost: 400)],
        transactions: const [],
        from: _day,
        to: _day,
      );
      expect(r.saleCount, 1, reason: 'فاتورة على الحدّ تماماً تُحتسب');
    });

    test('ما خارج الفترة لا يُحتسب', () {
      final r = buildReport(
        sales: [sale(price: 1000, cost: 400)],
        transactions: const [],
        from: DateTime(2026, 8, 26),
        to: DateTime(2026, 8, 26, 23, 59),
      );
      expect(r.saleCount, 0);
      expect(r.salesTotal, 0);
    });
  });

  group('المدفوع والمتبقّي', () {
    test('الافتراض: الفاتورة مدفوعة بالكامل', () {
      final s = sale(price: 2000, cost: 1000);
      expect(s.paidAmount, 2000);
      expect(s.remaining, 0);
    });

    test('كريدي: المتبقّي في ذمّة الزبون', () {
      final s = sale(price: 2000, cost: 1000, paid: 500);
      expect(s.remaining, 1500);
    });

    test('المتبقّي لا يكون سالباً حتى لو دُفع أكثر', () {
      expect(sale(price: 1000, cost: 400, paid: 1500).remaining, 0);
    });

    test('الذهاب والإياب يحفظ المدفوع', () {
      final s = sale(price: 2000, cost: 1000, paid: 700);
      final back = Sale.fromMap('s', s.toMap());
      expect(back.paidAmount, 700);
      expect(back.remaining, 1300);
    });
  });
}
