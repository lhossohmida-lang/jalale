import 'dart:math' as math;

import '../../models/cashbox.dart';
import '../../models/installment_account.dart';
import '../../models/product.dart';
import '../../models/sale.dart';
import '../../models/supplier.dart';

/// حسابات التقارير ورأس المال والزكاة — **دوال خالصة**.
///
/// كل قاعدة هنا كلّفت مالاً حقيقياً حين كُسرت، ولكل واحدة اختبار يسقط عمداً
/// عند إعادة كسرها.
///
/// ## مصدران لا أكثر
/// كل رقم يُشتقّ من **الفواتير** و**حركات الصندوق** وقت العرض. لا جداول
/// ملخّصات محفوظة ولا عدّادات تُزاد يدوياً: أي عدّاد محفوظ ينحرف عن الحقيقة
/// عند أول عملية تفشل في منتصفها أو تُحذف لاحقاً، ثم لا يعرف أحد أيّ
/// الرقمين الصحيح.

/// ملخّص فترة.
class PeriodReport {
  const PeriodReport({
    required this.salesTotal,
    required this.costOfGoodsSold,
    required this.expenses,
    required this.purchases,
    required this.profitWithdrawals,
    required this.returns,
    required this.cashIn,
    required this.cashOut,
    required this.saleCount,
    required this.pieces,
  });

  /// رقم الأعمال: مجموع الفواتير.
  final double salesTotal;

  /// رأس المال المُباع: سعر شراء ما بيع فعلاً.
  final double costOfGoodsSold;

  /// المصاريف الحقيقية **وحدها**.
  final double expenses;

  /// المشتريات — تُعرض في سطرها ولا تُطرح من الفائدة.
  final double purchases;

  /// سحوبات الأرباح — تُعرض وحدها ولا تُطرح من شيء.
  final double profitWithdrawals;

  /// نقد ردّ للزبائن عن بضاعة أُرجعت.
  final double returns;

  final double cashIn;
  final double cashOut;

  final int saleCount;
  final int pieces;

  /// الفائدة الخام = المبيعات − رأس المال المُباع.
  double get grossProfit => salesTotal - costOfGoodsSold;

  /// **الفائدة بعد المصاريف.**
  ///
  /// 🔒 يُطرح **المصروف وحده**. ثلاثة أنواع تبدو مصاريف وليست منها:
  /// * **شراء البضاعة** — تحويل النقد إلى مخزون لا استهلاك. كلفته تُحسب وقت
  ///   البيع؛ طرحُه هنا أيضاً يحسبه مرّتين ويُظهر المحل خاسراً في **كل يوم
  ///   يستلم فيه بضاعة**.
  /// * **سحب الأرباح** — نقل مال من المحل إلى مالكه، لا كلفة على المحل.
  /// * **الإرجاع** — انظر [returns] أدناه، وهو أخطرها.
  double get netProfit => grossProfit - expenses;

  /// **لاروسات بعد المصاريف** = ما دخل الدرج ناقص ما خرج منه.
  ///
  /// ⚠️ [netCash] ≠ [netProfit] **عمداً**: البيع بالكريدي أو التقسيط يزيد
  /// الفائدة ولا يزيد النقد، والعربون يزيد النقد قبل أن تكتمل البيعة.
  /// الرقمان يُعرضان معاً بتسميتين مختلفتين ولا يُخلطان أبداً.
  double get netCash => cashIn - cashOut;
}

/// يبني تقرير فترة من الفواتير وحركات الصندوق.
PeriodReport buildReport({
  required List<Sale> sales,
  required List<CashTx> transactions,
  required DateTime from,
  required DateTime to,
}) {
  bool inRange(DateTime d) => !d.isBefore(from) && !d.isAfter(to);

  final periodSales = sales.where((s) => inRange(s.date)).toList();
  final periodTx = transactions.where((t) => inRange(t.date)).toList();

  double sumWhere(bool Function(CashTxType) test) => periodTx
      .where((t) => test(t.effectiveType))
      .fold<double>(0, (s, t) => s + t.amount);

  return PeriodReport(
    salesTotal: periodSales.fold<double>(0, (s, x) => s + x.total),
    costOfGoodsSold: periodSales.fold<double>(0, (s, x) => s + x.cost),
    // المصدر الوحيد لتقرير ما يُطرح: `CashTxType.isExpense`.
    expenses: sumWhere((t) => t.isExpense),
    purchases: sumWhere((t) => t == CashTxType.purchase),
    profitWithdrawals: sumWhere((t) => t == CashTxType.profitWithdrawal),
    returns: sumWhere((t) => t == CashTxType.saleReturn),
    cashIn: sumWhere((t) => t.isIncoming),
    cashOut: sumWhere((t) => t.isCashOut),
    saleCount: periodSales.length,
    pieces: periodSales.fold<int>(0, (s, x) => s + x.pieces),
  );
}

/// رصيد الصندوق = مجموع الحركات بإشاراتها **منذ البداية** لا الفترة.
double cashBalance(List<CashTx> transactions) =>
    transactions.fold<double>(0, (s, t) => s + t.signed);

/// توزيع مال الإرجاع بين نقدٍ يُردّ وذمّةٍ تنقص.
class ReturnSplit {
  const ReturnSplit({
    required this.cashRefund,
    required this.debtDrop,
    required this.newPaidAmount,
  });

  /// ما يخرج من الدرج فعلاً.
  final double cashRefund;

  /// ما يُخصم من ذمّة الزبون.
  final double debtDrop;

  /// المدفوع بعد الإرجاع.
  final double newPaidAmount;

  double get total => cashRefund + debtDrop;
}

/// يوزّع قيمة ما أُرجع.
///
/// القاعدة: **ما دفعه الزبون يبقى ما دام لا يتجاوز الفاتورة الجديدة، ويُردّ
/// نقداً ما زاد عنها فقط، والباقي يُخصم من ذمّته.**
///
/// 🔒 ثابت يحرسه اختبار: `cashRefund + debtDrop` = قيمة المُرجَع بالضبط،
/// لأي مبلغ مدفوع. لا مال يُخترع ولا يُبتلع.
ReturnSplit splitReturn({
  required double paidAmount,
  required double oldTotal,
  required double newTotal,
}) {
  final newPaid = math.min(paidAmount, newTotal);
  final cashRefund = paidAmount - newPaid;
  final remainingBefore = math.max(0.0, oldTotal - paidAmount);
  final remainingAfter = math.max(0.0, newTotal - newPaid);
  return ReturnSplit(
    cashRefund: cashRefund,
    debtDrop: remainingBefore - remainingAfter,
    newPaidAmount: newPaid,
  );
}

/// رأس المال والزكاة.
class CapitalReport {
  const CapitalReport({
    required this.stockCost,
    required this.stockValue,
    required this.owedToUs,
    required this.owedByUs,
    required this.cash,
  });

  /// **رأس المال = المخزون بسعر الشراء.**
  final double stockCost;

  /// القيمة المنتظرة لو بيع كل المخزون بسعر البيع.
  final double stockValue;

  /// ما يدين به الناس لنا: **المتبقّي من حسابات التقسيط**.
  final double owedToUs;

  /// ما ندين به للموردين.
  final double owedByUs;

  /// نقد الصندوق — **معروض للاطّلاع وخارج وعاء الزكاة**.
  final double cash;

  double get expectedProfit => stockValue - stockCost;

  /// وعاء الزكاة:
  /// (سعر بيع كل منتج × كميته) + ما يدين به الناس لنا − ما ندين به للموردين.
  ///
  /// 🔒 **نقد الصندوق خارج الوعاء.** هذا قرار صاحب المحل صراحةً؛ إضافته
  /// «تحسيناً» بحسن نيّة تغيّر مبلغ الزكاة الذي يُخرجه — يحرسه اختبار.
  ///
  /// ولا يهبط الوعاء تحت الصفر: محل ديونه أكبر من موجوداته لا زكاة عليه،
  /// ووعاء سالب كان سيعطي زكاة سالبة وهي بلا معنى.
  double get zakatBase {
    final base = stockValue + owedToUs - owedByUs;
    return base < 0 ? 0 : base;
  }

  /// 2.5٪ من الوعاء.
  double get zakatDue => zakatBase * 0.025;
}

CapitalReport buildCapitalReport({
  required List<Product> products,
  required List<InstallmentAccount> installments,
  required List<Supplier> suppliers,
  required List<CashTx> transactions,
}) =>
    CapitalReport(
      stockCost: products.fold<double>(0, (s, p) => s + p.stockCost),
      stockValue: products.fold<double>(0, (s, p) => s + p.stockValue),
      owedToUs: installments.fold<double>(0, (s, a) => s + a.remaining),
      owedByUs: suppliers.fold<double>(0, (s, x) => s + x.balance),
      cash: cashBalance(transactions),
    );

/// بداية اليوم المحاسبي.
///
/// 🔒 **من آخر إغلاق صندوق ما دام ضمن آخر 24 ساعة، وإلا من منتصف الليل.**
///
/// القاعدة توفّق بين مطلبين متعارضين ظاهرياً، كلاهما عطبٌ حقيقي:
///
/// 1. **لا تُقسَم ليلة عمل واحدة بين يومين.** محلٌّ يُغلق صندوقه 22:30 ثم
///    يبيع حتى الواحدة صباحاً: البدء من منتصف الليل يضع نصف الليلة في يوم
///    ونصفها في يوم آخر. لذلك لا يكفي شرط «نفس اليوم التقويمي».
///
/// 2. **ولا يمتدّ «اليوم» إلى أيام مضت.** محلٌّ أغلق صندوقه قبل ثلاثة أيام
///    ولم يُغلقه بعدها كان تقرير «اليوم» عنده يجمع مبيعات ثلاثة أيام.
///
/// نافذة 24 ساعة هي الحدّ الطبيعي ليوم عمل واحد: تسع السهر بعد منتصف الليل،
/// ولا تسع إغلاقاً منسيّاً من الأمس البعيد.
///
/// وإغلاق الصندوق يبدأ يوماً محاسبياً **فوراً**: تعود أرقام «اليوم» صفراً
/// أمام صاحب المحل بدل أن ينتظر منتصف الليل.
DateTime accountingDayStart(DateTime? lastDayClose, DateTime now) {
  final midnight = DateTime(now.year, now.month, now.day);
  if (lastDayClose == null) return midnight;
  final age = now.difference(lastDayClose);
  if (age.isNegative || age > const Duration(hours: 24)) return midnight;
  return lastDayClose;
}
