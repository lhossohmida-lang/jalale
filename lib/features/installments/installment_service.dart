import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/firestore_refs.dart';
import '../../data/session.dart';
import '../../models/cashbox.dart';
import '../../models/installment_account.dart';
import 'installment_ops.dart';

/// يكتب عمليات التقسيط إلى Firestore.
///
/// المنطق كلّه في [installment_ops] الخالص؛ هنا **الكتابة فقط**. الفصل يعني
/// أن أي قاعدة مالية تُختبَر في مللي ثانية بلا شبكة ولا محاكي.
class InstallmentService {
  InstallmentService(this.ref);
  final Ref ref;

  StoreRefs get _refs {
    final r = ref.read(refsProvider);
    if (r == null) throw StateError('لا يوجد محل — أعد تسجيل الدخول');
    return r;
  }

  String _newId() => _refs.installmentAccounts.doc().id;

  /// دفعة: تُحدَّث الحساب **وتُسجَّل حركة صندوق داخلة** في دفعة واحدة.
  ///
  /// الدفعة الواحدة ليست ترفاً: لو نجح تحديث الحساب وفشلت حركة الصندوق
  /// لظهر الزبون مسدِّداً والنقود غير موجودة في الصندوق — وهو فرق يظهر
  /// عند الجرد آخر اليوم بلا أي أثر يدلّ على سببه.
  Future<OpResult> pay(
    InstallmentAccount account, {
    required double amount,
    int startMonth = 0,
    DateTime? date,
    String note = '',
  }) async {
    final actor = ref.read(actorProvider);
    final when = date ?? DateTime.now();

    final result = addPayment(
      account,
      amount: amount,
      date: when,
      entryId: _newId(),
      createdBy: actor.uid,
      createdByName: actor.name,
      startMonth: startMonth,
      note: note,
    );
    if (!result.ok) return result;

    final refs = _refs;
    final batch = FirebaseFirestore.instance.batch();
    batch.set(
      refs.installmentAccounts.doc(account.id),
      result.account.toMap(),
    );
    batch.set(
      refs.cashbox.doc(),
      CashTx(
        id: '',
        type: CashTxType.installmentPayment,
        // ما وُزّع فعلاً لا ما أُدخل: الفائض لم يدخل الحساب فلا يدخل الصندوق.
        amount: result.account.paymentsTotal - account.paymentsTotal,
        date: when,
        note: 'دفعة تقسيط — ${account.customerName}',
        accountId: account.customerId,
        accountName: account.customerName,
        refId: account.id,
        createdBy: actor.uid,
        createdByName: actor.name,
      ).toMap(),
    );
    await batch.commit();
    return result;
  }

  /// سحب الزبون نقوداً من حسابه.
  ///
  /// يزيد ما عليه، ويُسجَّل حركة صندوق **خارجة** بنوع
  /// [CashTxType.customerWithdrawal] باسم الزبون **واسم من نفّذها**.
  Future<OpResult> withdraw(
    InstallmentAccount account, {
    required double amount,
    DateTime? date,
    String note = '',
  }) async {
    final actor = ref.read(actorProvider);
    final when = date ?? DateTime.now();

    final result = addWithdrawal(
      account,
      amount: amount,
      date: when,
      entryId: _newId(),
      createdBy: actor.uid,
      createdByName: actor.name,
      note: note,
    );
    if (!result.ok) return result;

    final refs = _refs;
    final batch = FirebaseFirestore.instance.batch();
    batch.set(
      refs.installmentAccounts.doc(account.id),
      result.account.toMap(),
    );
    batch.set(
      refs.cashbox.doc(),
      CashTx(
        id: '',
        type: CashTxType.customerWithdrawal,
        amount: amount,
        date: when,
        note: 'سحب زبون — ${account.customerName}',
        accountId: account.customerId,
        accountName: account.customerName,
        refId: account.id,
        createdBy: actor.uid,
        createdByName: actor.name,
      ).toMap(),
    );
    await batch.commit();
    return result;
  }

  /// إضافة أشهر — لا تمسّ الصندوق: لا نقود تحرّكت.
  Future<OpResult> addMonthsTo(InstallmentAccount account, int count) async {
    final result = addMonths(account, count: count);
    if (!result.ok) return result;
    await _refs.installmentAccounts.doc(account.id).set(result.account.toMap());
    return result;
  }

  Future<OpResult> removeMonthFrom(
    InstallmentAccount account,
    int index,
  ) async {
    final result = removeMonth(account, index);
    if (!result.ok) return result;
    await _refs.installmentAccounts.doc(account.id).set(result.account.toMap());
    return result;
  }

  /// حذف حساب — للأخطاء وحدها.
  ///
  /// **لا يعيد نقود الصندوق**: حركات الصندوق تبقى كما هي لأنها وقعت فعلاً؛
  /// محوها يجعل رصيد الصندوق المحسوب يخالف النقود الموجودة في الدرج.
  Future<void> deleteAccount(String id) =>
      _refs.installmentAccounts.doc(id).delete();
}

final installmentServiceProvider =
    Provider<InstallmentService>(InstallmentService.new);
