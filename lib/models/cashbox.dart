import 'convert.dart';

/// أنواع حركات الصندوق.
///
/// 🔒 **قاعدتان محاسبيّتان دُفع ثمنهما، مثبَّتتان في نوعين مستقلّين:**
///
/// 1. **سحب الأرباح ليس مصروفاً** ([profitWithdrawal]). صاحب المحل يسحب ربحه
///    من الصندوق؛ لو عُدّ ذلك مصروفاً لطُرح من الفائدة فظهر المحل خاسراً وهو
///    رابح، وكلّما سحب أكثر بدا أخسر.
///
/// 2. **شراء البضاعة ليس مصروفاً** ([purchase]). ثمن البضاعة يدخل الحساب مرّة
///    واحدة عند البيع كـ«تكلفة مبيعات»؛ لو عُدّ مصروفاً يوم الشراء أيضاً
///    لحُسب مرّتين وظهر شهرُ تموينٍ كارثةً ماليةً.
///
/// المعرّفات نصوص ثابتة لأنها مخزَّنة، و[isExpense] هي **المصدر الوحيد**
/// لتقرير ما يُطرح من الفائدة.
enum CashTxType {
  sale('sale', 'بيع', true),
  expense('expense', 'مصروف', false),
  profitWithdrawal('profitWithdrawal', 'سحب أرباح', false),
  purchase('purchase', 'شراء بضاعة', false),
  saleReturn('saleReturn', 'إرجاع بضاعة', false),
  installmentPayment('installmentPayment', 'دفعة تقسيط', true),
  customerWithdrawal('customerWithdrawal', 'سحب زبون', false),
  employeeWithdrawal('employeeWithdrawal', 'سحب عامل', false),
  dayClose('dayClose', 'إغلاق اليوم', false),
  supplierPayment('supplierPayment', 'دفعة مورّد', false),
  manualIn('manualIn', 'إيداع يدوي', true),
  manualOut('manualOut', 'سحب يدوي', false);

  const CashTxType(this.id, this.arabicName, this.isIncoming);

  final String id;
  final String arabicName;

  /// داخلة إلى الصندوق (تزيد الرصيد) أم خارجة منه.
  final bool isIncoming;

  /// هل تُطرح من الفائدة في التقارير؟
  ///
  /// **المصروف وحده.** ثلاثة أنواع تُشبه المصروف وليست منه:
  ///
  /// 1. [purchase] — تحويل نقد إلى مخزون. كلفته تُحسب وقت البيع؛ عدّه
  ///    مصروفاً أيضاً يحسبه مرّتين فيظهر المحل خاسراً كل يوم يستلم بضاعة.
  /// 2. [profitWithdrawal] — صاحب المحل يأخذ ربحه إلى جيبه: نقل مال لا كلفة.
  /// 3. 🔒 [saleReturn] — **العطب الأهم**. كان الإرجاع يُسجَّل `expense`،
  ///    فيُخصم **مرّتين**: مرّة لأن الفاتورة نفسها نقصت بقيمة السلعة فنقصت
  ///    الفائدة الخام، ومرّة كمصروف وهمي. فتُقرأ «الفائدة بعد المصاريف»
  ///    أقلّ من الحقيقة **بقيمة الإرجاع كاملةً**.
  ///
  ///    مثال مقيس: فاتورة سلعتين بـ3000 (كلفة 1800)، أُرجعت واحدة بـ1500
  ///    (كلفتها 900). الصحيح: فائدة خام 600، مصاريف 0، **صافي 600**.
  ///    الخطأ القديم: 600 − 1500 = **−900**.
  ///
  ///    وحين تُحذف الفاتورة بعدها تختفي حركة المصروف فيقفز الرقم إلى أعلى —
  ///    وهو ما يبدو لصاحب المحل «مالاً ظهر من العدم».
  bool get isExpense => this == CashTxType.expense;

  /// هل تُعدّ **نقداً خرج** من الدرج في حساب «لاروسات بعد المصاريف»؟
  ///
  /// المصروف والإرجاع فقط. الإرجاع نقدٌ خرج فعلاً (فهو هنا) لكنه **ليس
  /// كلفة** (فهو خارج [isExpense]) — التمييز بين السطرين هو كل القصّة.
  ///
  /// شراء البضاعة وسحب الأرباح ينقصان الرصيد لكنهما خارج هذا الحساب:
  /// الأول تحويلٌ إلى مخزون، والثاني نقلٌ إلى جيب المالك.
  bool get isCashOut =>
      this == CashTxType.expense || this == CashTxType.saleReturn;

  static CashTxType byId(String id) {
    for (final t in CashTxType.values) {
      if (t.id == id) return t;
    }
    // التوافق الرجعي: بيانات قديمة قد تحمل نوعاً غير معروف — تُعرض
    // كإيداع/سحب يدوي بدل إسقاط الشاشة.
    return CashTxType.manualOut;
  }
}

/// يصنّف حركة قديمة **بنصّ ملاحظتها**.
///
/// 🔒 الحركات المسجَّلة قبل وجود الأنواع المستقلّة تحمل `type` عامّاً وتُعرف
/// بملاحظتها وحدها. إهمال ذلك يعني تصنيف أشهرٍ مضت تصنيفاً خاطئاً — وبيانات
/// الماضي لا تُعدَّل يدوياً. لو صُنّفت تلك الحركات مصاريف لأفسدت **كل**
/// تقارير الفترات السابقة.
CashTxType classifyLegacy(String rawType, String note) {
  final known = CashTxType.byId(rawType);

  // **الأنواع العامّة وحدها** تُفحص ملاحظتها. ما عداها كتبه أحدٌ صراحةً
  // فيغلب الملاحظة دائماً.
  //
  // ⚠️ الحارس هنا دقيق: `byId` تُرجع [manualOut] أيضاً لأي معرّف **مجهول**،
  // وهو بالضبط شكل البيانات القديمة التي نريد فحصها. إخراج manualOut من
  // الفحص يُبطل التوافق الرجعي كلّه بلا أن يفشل شيء ظاهر.
  final isGeneric =
      known == CashTxType.manualOut || known == CashTxType.manualIn;
  if (!isGeneric) return known;

  final n = note.trim();
  if (n.contains('سحب أرباح') || n.contains('إغلاق الصندوق') ||
      n.contains('إغلاق اليوم')) {
    return CashTxType.profitWithdrawal;
  }
  if (n.contains('إرجاع') || n.contains('استرجاع')) {
    return CashTxType.saleReturn;
  }
  if (n.contains('شراء')) return CashTxType.purchase;
  return known;
}

class CashTx {
  const CashTx({
    required this.id,
    required this.type,
    required this.amount,
    required this.date,
    this.note = '',
    this.accountId = '',
    this.accountName = '',
    this.refId = '',
    this.createdBy = '',
    this.createdByName = '',
  });

  final String id;
  final CashTxType type;

  /// **موجب دائماً.** الاتّجاه من [CashTxType.isIncoming] لا من إشارة الرقم —
  /// خلط الإشارتين مع النوع كان يجعل جمع الرصيد يعتمد على أيّ الحقلين أصدق.
  final double amount;
  final DateTime date;

  /// ملاحظة الحركة — **تبقى عربية دائماً ولا تُترجم**: هي بيانات مخزَّنة،
  /// وترجمتها تفسد مطابقة الحركات القديمة عند التصفية والبحث.
  final String note;

  /// حساب المصروف أو وجهة السحب (عامل، زبون، مورّد).
  final String accountId;
  final String accountName;

  /// معرّف المستند المرتبط: فاتورة، حساب تقسيط، مشترى…
  final String refId;

  final String createdBy;
  final String createdByName;

  /// النوع بعد مراعاة التوافق الرجعي — **هو المستعمل في كل حساب**.
  ///
  /// قراءة `type` مباشرةً في التقارير تتجاهل الحركات القديمة التي لا يُعرَف
  /// نوعها إلا من ملاحظتها.
  CashTxType get effectiveType => classifyLegacy(type.id, note);

  /// أثر الحركة على الرصيد: موجب للداخل وسالب للخارج.
  double get signed => type.isIncoming ? amount : -amount;

  factory CashTx.fromMap(String id, Map<String, dynamic> m) => CashTx(
        id: id,
        type: CashTxType.byId(strOf(m['type'], 'manualOut')),
        amount: numOf(m['amount']).abs(),
        date: dateOrNow(m['date']),
        note: strOf(m['note']),
        accountId: strOf(m['accountId']),
        accountName: strOf(m['accountName']),
        refId: strOf(m['refId']),
        createdBy: strOf(m['createdBy']),
        createdByName: strOf(m['createdByName']),
      );

  Map<String, dynamic> toMap() => {
        'type': type.id,
        'amount': amount.abs(),
        'date': date.toIso8601String(),
        'note': note,
        'accountId': accountId,
        'accountName': accountName,
        'refId': refId,
        'createdBy': createdBy,
        'createdByName': createdByName,
      };
}

/// حساب مصاريف (كهرباء، كراء، نقل…).
class ExpenseAccount {
  const ExpenseAccount({required this.id, required this.name, this.note = ''});
  final String id;
  final String name;
  final String note;

  factory ExpenseAccount.fromMap(String id, Map<String, dynamic> m) =>
      ExpenseAccount(id: id, name: strOf(m['name']), note: strOf(m['note']));

  Map<String, dynamic> toMap() => {'name': name, 'note': note};
}
