import '../../models/installment_account.dart';
import 'installment_math.dart';

/// عمليات حساب التقسيط — **خالصة**: تأخذ حساباً وتُرجع حساباً جديداً.
///
/// لماذا خالصة ومنفصلة عن المستودع؟ لأن الاختبار حينها يُشغّل تسلسلاً كاملاً
/// من العمليات (دفع، إضافة شهر، سحب، دفع…) في مللي ثانية ويتحقّق من الثابت
/// المحاسبي بعد كل خطوة. لو كانت داخل كتابة Firestore لما اختُبرت أبداً.
///
/// كل دالة هنا **لا تمسّ `total` ولا `downPayment`** — و[InstallmentAccount]
/// لا يوفّر أصلاً معاملاً لتعديلهما في `copyWith`.

class OpResult {
  const OpResult(this.account, {this.error, this.unallocated = 0});

  final InstallmentAccount account;

  /// رسالة عربية تُعرض للمستخدم؛ null يعني نجاحاً.
  final String? error;

  /// ما فاض عن المتبقّي ولم يُسجَّل — تُخبر به الواجهةُ المستخدمَ.
  final double unallocated;

  bool get ok => error == null;
}

/// تسجيل دفعة. [startMonth] لدفع مباشر في شهر بعينه.
OpResult addPayment(
  InstallmentAccount acc, {
  required double amount,
  required DateTime date,
  required String entryId,
  required String createdBy,
  required String createdByName,
  int startMonth = 0,
  String note = '',
}) {
  if (amount <= 0) return OpResult(acc, error: 'المبلغ يجب أن يكون أكبر من صفر');
  if (acc.monthCount == 0) {
    return OpResult(acc, error: 'لا يوجد جدول أشهر لهذا الحساب');
  }

  final alloc = allocatePayment(
    paidPerMonth: acc.paidPerMonth,
    amountToDistribute: acc.scheduleAmount,
    amount: amount,
    startMonth: startMonth.clamp(0, acc.monthCount - 1),
  );

  if (alloc.parts.isEmpty) {
    return OpResult(acc, error: 'الحساب مسدَّد بالكامل — لا مكان لهذه الدفعة');
  }

  final entry = InstallmentEntry(
    id: entryId,
    kind: EntryKind.payment,
    // يُسجَّل ما وُزّع فعلاً لا ما أُدخل: الفائض لا يدخل الحساب أصلاً،
    // وتسجيله كاملاً كان سيجعل المدفوع يتجاوز المجموع بلا مقابل.
    amount: alloc.allocated,
    date: date,
    allocations: alloc.parts,
    note: note,
    createdBy: createdBy,
    createdByName: createdByName,
  );

  final next = acc.copyWith(entries: [...acc.entries, entry]);
  return OpResult(
    _syncClosed(next, date),
    unallocated: alloc.unallocated,
  );
}

/// سحب الزبون نقوداً من حسابه: **يزيد ما عليه** ولا يغيّر المجموع.
///
/// أثره على الجدول أن [InstallmentAccount.scheduleAmount] يكبر، فتُعاد قسمة
/// المتبقّي على الأشهر غير المكتملة — أي أن القسط الشهري يرتفع من تلقائه.
OpResult addWithdrawal(
  InstallmentAccount acc, {
  required double amount,
  required DateTime date,
  required String entryId,
  required String createdBy,
  required String createdByName,
  String note = '',
}) {
  if (amount <= 0) return OpResult(acc, error: 'المبلغ يجب أن يكون أكبر من صفر');

  final entry = InstallmentEntry(
    id: entryId,
    kind: EntryKind.withdrawal,
    amount: amount,
    date: date,
    note: note,
    createdBy: createdBy,
    createdByName: createdByName,
  );
  final next = acc.copyWith(entries: [...acc.entries, entry]);
  return OpResult(_syncClosed(next, date));
}

/// إضافة شهر أو أكثر في نهاية الجدول — **بلا تغيير النسبة ولا المجموع**.
/// القسط الشهري يُعاد حسابه وحده لأنه مشتقّ.
OpResult addMonths(InstallmentAccount acc, {int count = 1}) {
  if (count <= 0) return OpResult(acc, error: 'عدد الأشهر يجب أن يكون موجباً');
  if (acc.dueDates.isEmpty) {
    return OpResult(acc, error: 'لا يوجد جدول أشهر لهذا الحساب');
  }
  final first = acc.dueDates.first;
  final dates = [
    ...acc.dueDates,
    for (var i = 0; i < count; i++) dueDateFor(first, acc.monthCount + i),
  ];
  return OpResult(acc.copyWith(dueDates: dates));
}

/// حذف شهر — **مسموح فقط إذا كان فارغاً من الدفعات**.
///
/// لماذا الشرط؟ لأن حذف شهر فيه دفعات يتيّم توزيعاتها: القيد يبقى بمبلغه
/// والشهر الذي أشار إليه اختفى، فيصير المدفوع مجموعاً لا يُعرف أين ذهب.
OpResult removeMonth(InstallmentAccount acc, int index) {
  if (index < 0 || index >= acc.monthCount) {
    return OpResult(acc, error: 'شهر غير موجود');
  }
  if (acc.monthCount <= 1) {
    return OpResult(acc, error: 'لا يمكن حذف آخر شهر في الجدول');
  }
  if (acc.paidPerMonth[index] > 0.01) {
    return OpResult(acc, error: 'لا يمكن حذف شهر فيه دفعات');
  }

  final dates = [...acc.dueDates]..removeAt(index);

  // إزاحة توزيعات الأشهر التي بعد المحذوف — بلا هذه الإزاحة تنزلق كل دفعة
  // شهراً إلى الأمام فتظهر أشهر مسدَّدة لم تُدفع.
  final entries = acc.entries.map((e) {
    if (e.allocations.isEmpty) return e;
    return InstallmentEntry(
      id: e.id,
      kind: e.kind,
      amount: e.amount,
      date: e.date,
      allocations: [
        for (final a in e.allocations)
          if (a.month != index)
            (month: a.month > index ? a.month - 1 : a.month, amount: a.amount),
      ],
      note: e.note,
      createdBy: e.createdBy,
      createdByName: e.createdByName,
    );
  }).toList();

  return OpResult(acc.copyWith(dueDates: dates, entries: entries));
}

/// يضبط تاريخ الإغلاق تبعاً للمتبقّي.
///
/// يُفتح الحساب من جديد إن عاد المتبقّي موجباً (سحب بعد السداد) — الحالة
/// نادرة لكن تركها مغلقة يخفي ديناً حقيقياً عن التنبيهات والزكاة.
InstallmentAccount _syncClosed(InstallmentAccount acc, DateTime now) {
  if (acc.isSettled && acc.closedAt == null) {
    return acc.copyWith(closedAt: now);
  }
  if (!acc.isSettled && acc.closedAt != null) {
    return acc.copyWith(clearClosedAt: true);
  }
  return acc;
}
