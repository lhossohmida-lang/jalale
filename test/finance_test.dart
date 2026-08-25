import 'package:flutter_test/flutter_test.dart';
import 'package:taqsit/features/installments/installment_math.dart';
import 'package:taqsit/features/reports/finance.dart';
import 'package:taqsit/models/cashbox.dart';
import 'package:taqsit/models/installment_account.dart';
import 'package:taqsit/models/product.dart';
import 'package:taqsit/models/sale.dart';
import 'package:taqsit/models/supplier.dart';

/// 🔒 القواعد المحاسبية التي كسرُها يجعل المحل يبدو خاسراً وهو رابح.
void main() {
  final day = DateTime(2026, 8, 25, 12);
  final from = DateTime(2026, 8, 25);
  final to = DateTime(2026, 8, 25, 23, 59, 59);

  Sale sale(double price, double cost, {int qty = 1}) => Sale(
        id: 's${price.toInt()}',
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
        date: day,
      );

  CashTx tx(CashTxType type, double amount) => CashTx(
        id: 't${type.id}$amount',
        type: type,
        amount: amount,
        date: day,
      );

  group('أنواع حركات الصندوق', () {
    test('🔒 المصروف وحده يُطرح من الفائدة', () {
      expect(CashTxType.expense.isExpense, isTrue);
      for (final t in CashTxType.values) {
        if (t == CashTxType.expense) continue;
        expect(t.isExpense, isFalse, reason: '${t.id} ليس مصروفاً');
      }
    });

    test('اتّجاه الحركات صحيح', () {
      expect(CashTxType.sale.isIncoming, isTrue);
      expect(CashTxType.installmentPayment.isIncoming, isTrue);
      expect(CashTxType.customerWithdrawal.isIncoming, isFalse);
      expect(CashTxType.profitWithdrawal.isIncoming, isFalse);
      expect(CashTxType.purchase.isIncoming, isFalse);
    });

    test('نوع مجهول من بيانات قديمة لا يُسقط شيئاً', () {
      expect(CashTxType.byId('نوع_لم_يعد_موجوداً'), CashTxType.manualOut);
    });
  });

  group('تقرير الفترة', () {
    test('الفائدة قبل وبعد المصاريف', () {
      final r = buildReport(
        sales: [sale(2500, 1500), sale(1000, 400)],
        transactions: [tx(CashTxType.expense, 300)],
        from: from,
        to: to,
      );
      expect(r.salesTotal, 3500);
      expect(r.costOfGoodsSold, 1900);
      expect(r.grossProfit, 1600);
      expect(r.netProfit, 1300);
      expect(r.saleCount, 2);
    });

    test('🔒 سحب الأرباح **ليس مصروفاً** — لا يُنقص الفائدة', () {
      final withdrawal = buildReport(
        sales: [sale(2500, 1500)],
        transactions: [tx(CashTxType.profitWithdrawal, 900)],
        from: from,
        to: to,
      );
      expect(withdrawal.expenses, 0);
      expect(withdrawal.netProfit, 1000,
          reason: 'المحل ربح 1000 سواء سحب صاحبه ربحه أم تركه');
      expect(withdrawal.profitWithdrawals, 900,
          reason: 'يُعرض في سطره ليعرف صاحب المحل كم أخذ');
    });

    test('🔒 شراء البضاعة **ليس مصروفاً** — لا يُحسب مرّتين', () {
      final r = buildReport(
        sales: [sale(2500, 1500)],
        transactions: [tx(CashTxType.purchase, 20000)],
        from: from,
        to: to,
      );
      expect(r.expenses, 0);
      expect(r.netProfit, 1000,
          reason: 'ثمن البضاعة يدخل الحساب عند البيع كتكلفة مبيعات فقط');
      expect(r.purchases, 20000, reason: 'يُعرض في سطره المستقلّ');
    });

    test('🔒 المصروف وسحب الأرباح والشراء معاً: المصروف وحده يُطرح', () {
      final r = buildReport(
        sales: [sale(10000, 6000)],
        transactions: [
          tx(CashTxType.expense, 500),
          tx(CashTxType.profitWithdrawal, 3000),
          tx(CashTxType.purchase, 8000),
          tx(CashTxType.employeeWithdrawal, 200),
          tx(CashTxType.customerWithdrawal, 700),
        ],
        from: from,
        to: to,
      );
      expect(r.grossProfit, 4000);
      expect(r.netProfit, 3500);
    });

    test('ما خارج الفترة لا يُحتسب', () {
      final old = Sale(
        id: 'old',
        items: const [
          SaleItem(
              productId: 'p',
              name: 'س',
              quantity: 1,
              unitPrice: 9999,
              unitCost: 0),
        ],
        total: 9999,
        date: DateTime(2026, 1, 1),
      );
      final r = buildReport(
        sales: [old, sale(1000, 400)],
        transactions: const [],
        from: from,
        to: to,
      );
      expect(r.salesTotal, 1000);
      expect(r.saleCount, 1);
    });
  });

  group('رصيد الصندوق', () {
    test('الداخل يزيد والخارج ينقص', () {
      final balance = cashBalance([
        tx(CashTxType.sale, 5000),
        tx(CashTxType.installmentPayment, 2000),
        tx(CashTxType.expense, 300),
        tx(CashTxType.profitWithdrawal, 1000),
        tx(CashTxType.customerWithdrawal, 700),
      ]);
      expect(balance, 5000 + 2000 - 300 - 1000 - 700);
    });
  });

  group('رأس المال والزكاة', () {
    const products = [
      Product(id: 'a', name: 'أ', purchasePrice: 1000, salePrice: 1500, quantity: 10),
      Product(id: 'b', name: 'ب', purchasePrice: 2000, salePrice: 2600, quantity: 5),
    ];

    final installments = [
      InstallmentAccount(
        id: 'i1',
        customerId: 'c',
        customerName: 'ز',
        customerPhone: '',
        cashTotal: 10000,
        ratePercent: 20,
        total: installmentTotal(10000, 20),
        downPayment: 2000,
        dueDates: buildSchedule(DateTime(2026, 9, 1), 3),
        createdAt: day,
      ),
    ];

    final suppliers = [
      Supplier(
        id: 's1',
        name: 'مورّد',
        entries: [
          SupplierEntry(
              id: 'x', amount: 7000, date: day, isPayment: false),
          SupplierEntry(id: 'y', amount: 2000, date: day, isPayment: true),
        ],
      ),
    ];

    CapitalReport report({List<CashTx> cash = const []}) =>
        buildCapitalReport(
          products: products,
            installments: installments,
          suppliers: suppliers,
          transactions: cash,
        );

    test('رأس المال = المخزون بسعر الشراء', () {
      expect(report().stockCost, 1000 * 10 + 2000 * 5);
    });

    test('القيمة المنتظرة بسعر البيع', () {
      expect(report().stockValue, 1500 * 10 + 2600 * 5);
      expect(report().expectedProfit, 28000 - 20000);
    });

    test('ما يدين به الناس = المتبقّي من حسابات التقسيط', () {
      // تقسيط: 12000 − 2000 = 10000. (الكريدي والفارسمون أُلغيا من التطبيق.)
      expect(report().owedToUs, 10000);
    });

    test('ما ندين به = أرصدة الموردين', () {
      expect(report().owedByUs, 5000);
    });

    test('معادلة الزكاة', () {
      final r = report();
      // 28000 + 10000 − 5000 = 33000
      expect(r.zakatBase, 33000);
      expect(r.zakatDue, closeTo(825, 0.001));
    });

    test('🔒 نقد الصندوق **خارج** وعاء الزكاة', () {
      final without = report().zakatBase;
      final with100k = report(cash: [tx(CashTxType.sale, 100000)]);
      expect(with100k.zakatBase, without,
          reason: 'إضافة النقد إلى الوعاء «تحسيناً» تغيّر مبلغ الزكاة');
      expect(with100k.cash, 100000,
          reason: 'يُعرض في الشاشة مع ملاحظة أنه خارج الحساب');
    });

    test('🔒 الوعاء لا يهبط تحت الصفر', () {
      final r = buildCapitalReport(
        products: const [],
        installments: const [],
        suppliers: [
          Supplier(
            id: 's',
            name: 'م',
            entries: [
              SupplierEntry(
                  id: 'z', amount: 50000, date: day, isPayment: false),
            ],
          ),
        ],
        transactions: const [],
      );
      expect(r.owedByUs, 50000);
      expect(r.zakatBase, 0);
      expect(r.zakatDue, 0, reason: 'زكاة سالبة بلا معنى');
    });
  });

  group('اليوم المحاسبي', () {
    test('🔒 يبدأ من آخر إغلاق يوم لا من منتصف الليل', () {
      final close = DateTime(2026, 8, 24, 22, 30);
      expect(accountingDayStart(close, DateTime(2026, 8, 25, 1)), close);
    });

    test('بلا إغلاق سابق يبدأ من منتصف الليل', () {
      expect(
        accountingDayStart(null, DateTime(2026, 8, 25, 14)),
        DateTime(2026, 8, 25),
      );
    });
  });
}
