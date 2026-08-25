import '../features/installments/installment_math.dart';
import 'convert.dart';

enum EntryKind {
  payment('payment'),
  withdrawal('withdrawal');

  const EntryKind(this.id);
  final String id;

  static EntryKind byId(String id) =>
      id == 'withdrawal' ? EntryKind.withdrawal : EntryKind.payment;
}

/// قيد في حساب التقسيط: دفعة أو سحب.
class InstallmentEntry {
  const InstallmentEntry({
    required this.id,
    required this.kind,
    required this.amount,
    required this.date,
    this.allocations = const [],
    this.note = '',
    this.createdBy = '',
    this.createdByName = '',
  });

  final String id;
  final EntryKind kind;

  /// موجب دائماً؛ المعنى من [kind].
  final double amount;
  final DateTime date;

  /// توزيع الدفعة على الأشهر: `{month, amount}`.
  /// دفعة واحدة قد تمسّ عدّة أشهر (الفيض)، لكنها تبقى **قيداً واحداً** في
  /// سجل الدفعات — الزبون سلّم مبلغاً واحداً ولا يفهم أن يراه ثلاثة سطور.
  final List<({int month, double amount})> allocations;
  final String note;

  /// **من نفّذها** — كل دفعة وكل سحب يحمل فاعله (§9).
  final String createdBy;
  final String createdByName;

  factory InstallmentEntry.fromMap(Map<String, dynamic> m) => InstallmentEntry(
        id: strOf(m['id']),
        kind: EntryKind.byId(strOf(m['kind'], 'payment')),
        amount: numOf(m['amount']).abs(),
        date: dateOrNow(m['date']),
        allocations: mapsOf(m['allocations'])
            .map((a) => (month: intOf(a['month']), amount: numOf(a['amount'])))
            .toList(),
        note: strOf(m['note']),
        createdBy: strOf(m['createdBy']),
        createdByName: strOf(m['createdByName']),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'kind': kind.id,
        'amount': amount.abs(),
        'date': date.toIso8601String(),
        'allocations': allocations
            .map((a) => {'month': a.month, 'amount': a.amount})
            .toList(),
        'note': note,
        'createdBy': createdBy,
        'createdByName': createdByName,
      };
}

/// حساب تقسيط.
///
/// **ما يُخزَّن قليل عمداً**: المجموع، السعر كاش، النسبة، العربون، تواريخ
/// الأشهر، والقيود. القسط الشهري وحصّة كل شهر والمتبقّي **كلّها مشتقّة** من
/// [installment_math]. ما لا يُخزَّن لا يمكن أن يتناقض مع مصدره، وهذا هو ضمان
/// الثابت المحاسبي: `total` لا تكتبه أيّ عملية بعد الإنشاء.
class InstallmentAccount {
  const InstallmentAccount({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.cashTotal,
    required this.ratePercent,
    required this.total,
    required this.downPayment,
    required this.dueDates,
    required this.createdAt,
    this.entries = const [],
    this.saleId = '',
    this.itemsLabel = '',
    this.closedAt,
    this.createdBy = '',
    this.createdByName = '',
  });

  final String id;
  final String customerId;
  final String customerName;
  final String customerPhone;

  /// السعر لو كان البيع كاش — يُحفظ للمراجعة ولحساب الفائدة الحقيقية.
  final double cashTotal;
  final double ratePercent;

  /// 🔒 **المجموع المثبَّت لحظة البيع.** لا تكتبه أيّ عملية لاحقة.
  final double total;

  /// ما دفعه الزبون في المحل يوم البيع. جزء من المدفوع، وليس قيداً في الجدول.
  final double downPayment;

  /// تواريخ استحقاق الأشهر بالترتيب. طولها = عدد الأشهر.
  final List<DateTime> dueDates;

  final List<InstallmentEntry> entries;
  final DateTime createdAt;
  final String saleId;

  /// أسماء ما بيع — ليقرأ صاحب المحل الحسابَ بما فيه لا برقمه.
  final String itemsLabel;
  final DateTime? closedAt;
  final String createdBy;
  final String createdByName;

  int get monthCount => dueDates.length;

  List<InstallmentEntry> get payments =>
      entries.where((e) => e.kind == EntryKind.payment).toList();

  List<InstallmentEntry> get withdrawals =>
      entries.where((e) => e.kind == EntryKind.withdrawal).toList();

  double get paymentsTotal =>
      payments.fold<double>(0, (s, e) => s + e.amount);

  /// السحوبات: نقود أخذها الزبون من حسابه، **فتزيد ما عليه**.
  double get withdrawalsTotal =>
      withdrawals.fold<double>(0, (s, e) => s + e.amount);

  /// كل ما دفعه الزبون: العربون + الدفعات.
  double get paidTotal => downPayment + paymentsTotal;

  /// المتبقّي عليه. السحب يرفعه، الدفع يخفضه، والمجموع لا يتحرّك.
  double get remaining => total + withdrawalsTotal - paidTotal;

  bool get isSettled => remaining <= 0.01;

  /// ما يجب أن يُدفع أقساطاً على مدى الجدول كلّه.
  double get scheduleAmount => total - downPayment + withdrawalsTotal;

  /// ما دُفع فعلاً في كل شهر، مجموعاً من توزيعات القيود.
  List<double> get paidPerMonth {
    final out = List<double>.filled(monthCount, 0);
    for (final e in payments) {
      for (final a in e.allocations) {
        if (a.month >= 0 && a.month < monthCount) out[a.month] += a.amount;
      }
    }
    return out;
  }

  /// حصّة كل شهر — مشتقّة، لا مخزَّنة.
  List<double> get expectedPerMonth => distributeMonths(
        paidPerMonth: paidPerMonth,
        amountToDistribute: scheduleAmount,
      );

  /// القسط الشهري المعروض للزبون.
  double get monthly => monthlyAmount(
        paidPerMonth: paidPerMonth,
        amountToDistribute: scheduleAmount,
      );

  /// حالة كل شهر بالنسبة إلى [today].
  List<MonthStatus> statuses(DateTime today) {
    final paid = paidPerMonth;
    final exp = expectedPerMonth;
    return List.generate(
      monthCount,
      (i) => monthStatus(
        paid: paid[i],
        expected: exp[i],
        due: dueDates[i],
        today: today,
      ),
    );
  }

  /// الأشهر المتأخّرة — مصدر تنبيهات زر الإشعارات في نقطة البيع (§8).
  List<int> lateMonths(DateTime today) {
    final st = statuses(today);
    return [
      for (var i = 0; i < st.length; i++)
        if (st[i] == MonthStatus.late) i,
    ];
  }

  factory InstallmentAccount.fromMap(String id, Map<String, dynamic> m) =>
      InstallmentAccount(
        id: id,
        customerId: strOf(m['customerId']),
        customerName: strOf(m['customerName']),
        customerPhone: strOf(m['customerPhone']),
        cashTotal: numOf(m['cashTotal']),
        ratePercent: numOf(m['ratePercent']),
        total: numOf(m['total']),
        downPayment: numOf(m['downPayment']),
        dueDates: (m['dueDates'] is List)
            ? (m['dueDates'] as List)
                .map(dateOf)
                .whereType<DateTime>()
                .toList()
            : const [],
        entries: mapsOf(m['entries']).map(InstallmentEntry.fromMap).toList(),
        createdAt: dateOrNow(m['createdAt']),
        saleId: strOf(m['saleId']),
        itemsLabel: strOf(m['itemsLabel']),
        closedAt: dateOf(m['closedAt']),
        createdBy: strOf(m['createdBy']),
        createdByName: strOf(m['createdByName']),
      );

  Map<String, dynamic> toMap() => {
        'customerId': customerId,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'cashTotal': cashTotal,
        'ratePercent': ratePercent,
        'total': total,
        'downPayment': downPayment,
        'dueDates': dueDates.map((d) => d.toIso8601String()).toList(),
        'entries': entries.map((e) => e.toMap()).toList(),
        'createdAt': createdAt.toIso8601String(),
        'saleId': saleId,
        'itemsLabel': itemsLabel,
        'closedAt': closedAt?.toIso8601String(),
        'createdBy': createdBy,
        'createdByName': createdByName,
        // حقول مشتقّة تُكتب للفرز والفلترة محلياً فقط — لا يُقرأ منها حساب.
        'remainingCache': remaining,
      };

  InstallmentAccount copyWith({
    List<DateTime>? dueDates,
    List<InstallmentEntry>? entries,
    DateTime? closedAt,
    bool clearClosedAt = false,
    String? customerName,
    String? customerPhone,
  }) =>
      InstallmentAccount(
        id: id,
        customerId: customerId,
        customerName: customerName ?? this.customerName,
        customerPhone: customerPhone ?? this.customerPhone,
        cashTotal: cashTotal,
        ratePercent: ratePercent,
        // 🔒 لا معامل لـ total ولا لـ downPayment: البنية نفسها تمنع تعديلهما.
        total: total,
        downPayment: downPayment,
        dueDates: dueDates ?? this.dueDates,
        entries: entries ?? this.entries,
        createdAt: createdAt,
        saleId: saleId,
        itemsLabel: itemsLabel,
        closedAt: clearClosedAt ? null : (closedAt ?? this.closedAt),
        createdBy: createdBy,
        createdByName: createdByName,
      );
}
