import 'dart:math' as math;

/// محرّك التقسيط — **دوال خالصة بلا Firestore ولا Flutter**.
///
/// لماذا منفصل؟ لأن هذه القواعد هي المال نفسه: كل واحدة منها يحرسها اختبار
/// وحدة يعمل في أجزاء الثانية. لو كانت مدفونة في شاشة لما اختُبرت إلا بالنقر.
///
/// ## الثابت المحاسبي الأهم
/// **المجموع يُثبَّت لحظة البيع** = السعر كاش × (1 + نسبة عدد الأشهر المتفق).
/// كل ما بعده — دفعات حرّة، إضافة أشهر، حذف شهر، سحب — لا يغيّره أبداً.
///
/// طريقة ضمانه ليست حراسة بل بنية: `total` هو الحقل الوحيد المخزَّن، و**كل**
/// رقم آخر (القسط الشهري، المتبقّي، حصّة كل شهر) يُشتقّ منه هنا. ما لا يُخزَّن
/// لا يمكن أن يتناقض.

/// حصّة كل شهر من الأقساط، مشتقّة لا مخزَّنة.
///
/// [paidPerMonth] ما دُفع فعلاً في كل شهر (بالترتيب).
/// [amountToDistribute] كامل ما يجب أن يُدفع أقساطاً على مدى الجدول
///   = المجموع − المدفوع مبدئياً + السحوبات.
///
/// الخوارزمية: توزيع بالتساوي، مع **تجميد** أي شهر دُفع فيه أكثر من نصيبه
/// على ما دُفع فيه فعلاً، وإعادة التوزيع على الباقي — بالتكرار حتى الاستقرار.
///
/// لماذا التجميد؟ لأن الزبون قد يدفع 350 في شهر قسطه 400 ثم يطلب إضافة خمسة
/// أشهر. بلا تجميد تصير حصّة ذلك الشهر 114 وهو دفع فيه 350، فتظهر بطاقته
/// «مدفوع أكثر من المطلوب» ويختلّ مجموع الجدول. التجميد يُبقي مجموع الحصص
/// مساوياً لـ [amountToDistribute] دائماً.
List<double> distributeMonths({
  required List<double> paidPerMonth,
  required double amountToDistribute,
}) {
  final n = paidPerMonth.length;
  if (n == 0) return const [];

  final expected = List<double>.filled(n, 0);
  final frozen = List<bool>.filled(n, false);

  // كل دورة تُجمّد شهراً واحداً على الأقل، فالحلقة تنتهي حتماً بعد n دورة.
  for (var guard = 0; guard <= n; guard++) {
    var frozenSum = 0.0;
    var freeCount = 0;
    for (var i = 0; i < n; i++) {
      if (frozen[i]) {
        frozenSum += expected[i];
      } else {
        freeCount++;
      }
    }
    if (freeCount == 0) break;

    final share = math.max(0.0, (amountToDistribute - frozenSum) / freeCount);

    var changed = false;
    for (var i = 0; i < n; i++) {
      // المقارنة بهامش سنت واحد: قسمة 1000 على 3 لا تعطي أرقاماً نظيفة،
      // وبلا الهامش يبقى شهر «غير مكتمل» بفارق 0.0000001 إلى الأبد.
      if (!frozen[i] && paidPerMonth[i] >= share - 0.01) {
        expected[i] = paidPerMonth[i];
        frozen[i] = true;
        changed = true;
      }
    }
    if (!changed) {
      for (var i = 0; i < n; i++) {
        if (!frozen[i]) expected[i] = share;
      }
      break;
    }
  }
  return expected;
}

/// القسط الشهري المعروض = حصّة الأشهر غير المكتملة.
/// يُرجع صفراً حين لا يبقى شهر غير مكتمل (الحساب مسدَّد).
double monthlyAmount({
  required List<double> paidPerMonth,
  required double amountToDistribute,
}) {
  final exp = distributeMonths(
    paidPerMonth: paidPerMonth,
    amountToDistribute: amountToDistribute,
  );
  for (var i = 0; i < exp.length; i++) {
    if (paidPerMonth[i] < exp[i] - 0.01) return exp[i];
  }
  return 0;
}

/// توزيع دفعة على الأشهر.
class PaymentAllocation {
  const PaymentAllocation(this.parts, this.unallocated);

  /// {رقم الشهر: المبلغ الذي ذهب إليه}، مرتّبة من الأقدم.
  final List<({int month, double amount})> parts;

  /// ما فاض عن كامل المتبقّي — تُخبر به الواجهةُ المستخدمَ ولا يُسجَّل.
  final double unallocated;

  double get allocated =>
      parts.fold<double>(0, (s, p) => s + p.amount);
}

/// يضع [amount] في **أقدم شهر غير مكتمل**، والفائض يفيض للشهر التالي تلقائياً.
///
/// [startMonth] لدفع مباشر في بطاقة شهر بعينه؛ الافتراضي من أول الجدول.
/// الدفع في شهر بعينه قد يتجاوز حصّته: الفائض يفيض لما بعده لا لما قبله —
/// لأن صاحب المحل الذي يضغط بطاقة شهر يقصد ذلك الشهر فما بعده.
PaymentAllocation allocatePayment({
  required List<double> paidPerMonth,
  required double amountToDistribute,
  required double amount,
  int startMonth = 0,
}) {
  if (amount <= 0) return const PaymentAllocation([], 0);

  final expected = distributeMonths(
    paidPerMonth: paidPerMonth,
    amountToDistribute: amountToDistribute,
  );

  var left = amount;
  final parts = <({int month, double amount})>[];

  for (var i = startMonth; i < expected.length && left > 0.001; i++) {
    final shortfall = expected[i] - paidPerMonth[i];
    if (shortfall <= 0.01) continue;
    final take = math.min(left, shortfall);
    parts.add((month: i, amount: take));
    left -= take;
  }

  // الدفع في شهر بعينه: لو استُنفدت الأشهر التي بعده وبقي مبلغ، جرّب ما قبله
  // بدل رفضه — الزبون سلّم نقوداً فعلاً والمحل لا يعيدها لأن ترتيب البطاقات.
  if (left > 0.001 && startMonth > 0) {
    for (var i = 0; i < startMonth && left > 0.001; i++) {
      final shortfall = expected[i] - paidPerMonth[i];
      if (shortfall <= 0.01) continue;
      final take = math.min(left, shortfall);
      parts.add((month: i, amount: take));
      left -= take;
    }
    parts.sort((a, b) => a.month.compareTo(b.month));
  }

  return PaymentAllocation(parts, left <= 0.001 ? 0 : left);
}

/// حالة شهر في الجدول.
enum MonthStatus {
  /// مسدَّد بالكامل — أخضر.
  paid,

  /// دُفع فيه شيء وما زال ناقصاً وموعده لم يحل — برتقالي.
  partial,

  /// حلّ موعده أو مضى وما فيه أقلّ من قسطه — أحمر.
  late,

  /// لم يحل موعده ولم يُدفع فيه شيء — رمادي.
  upcoming,
}

/// يحدّد حالة الشهر. [today] يُمرَّر صراحةً حتى تكون الاختبارات حتمية.
MonthStatus monthStatus({
  required double paid,
  required double expected,
  required DateTime due,
  required DateTime today,
}) {
  if (expected <= 0.01 || paid >= expected - 0.01) return MonthStatus.paid;
  final overdue = !DateTime(due.year, due.month, due.day)
      .isAfter(DateTime(today.year, today.month, today.day));
  // الأولوية للتأخّر: شهر جزئي مضى موعده هو متأخّر لا جزئي — صاحب المحل
  // يحتاج أن يراه أحمر ليتصرّف، لا برتقالياً يطمئنه.
  if (overdue) return MonthStatus.late;
  return paid > 0.01 ? MonthStatus.partial : MonthStatus.upcoming;
}

/// تاريخ استحقاق الشهر رقم [index] انطلاقاً من [first]، بنفس اليوم من كل شهر.
///
/// القصّ عند نهاية الشهر مقصود: أول تسديد في 31 يناير يجعل التالي 28 فبراير
/// (أو 29) لا 3 مارس. `DateTime(y, 2, 31)` في Dart يتدحرج إلى مارس، وهو ما
/// يجعل جدولاً كاملاً ينزلق يوماً كل شهر لو تُرك بلا قصّ.
DateTime dueDateFor(DateTime first, int index) {
  final targetMonth = first.month + index;
  final year = first.year + (targetMonth - 1) ~/ 12;
  final month = (targetMonth - 1) % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, math.min(first.day, lastDay));
}

/// جدول تواريخ لعدد أشهر معلوم.
List<DateTime> buildSchedule(DateTime first, int months) =>
    List.generate(months, (i) => dueDateFor(first, i));

/// السعر بالتقسيط = كاش × (1 + النسبة ÷ 100). هنا وحده — لا يُعاد حسابه
/// في الواجهة كي لا يختلف رقم الوصل عن رقم الحساب.
double installmentTotal(double cashTotal, double ratePercent) =>
    cashTotal * (1 + ratePercent / 100);
