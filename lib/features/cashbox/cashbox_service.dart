import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/firestore_refs.dart';
import '../../data/session.dart';
import '../../models/cashbox.dart';

class CashboxService {
  CashboxService(this.ref);
  final Ref ref;

  StoreRefs get _refs {
    final r = ref.read(refsProvider);
    if (r == null) throw StateError('لا يوجد محل — أعد تسجيل الدخول');
    return r;
  }

  /// يسجّل حركة صندوق بفاعلها.
  Future<void> add({
    required CashTxType type,
    required double amount,
    String note = '',
    String accountId = '',
    String accountName = '',
    String refId = '',
    DateTime? date,
  }) {
    final actor = ref.read(actorProvider);
    return _refs.cashbox.doc().set(
          CashTx(
            id: '',
            type: type,
            amount: amount.abs(),
            date: date ?? DateTime.now(),
            note: note,
            accountId: accountId,
            accountName: accountName,
            refId: refId,
            createdBy: actor.uid,
            createdByName: actor.name,
          ).toMap(),
        );
  }

  Future<void> deleteTx(String id) => _refs.cashbox.doc(id).delete();

  /// إغلاق اليوم.
  ///
  /// 🔒 يضبط `lastDayClose` فيبدأ اليوم المحاسبي **فوراً** — لا انتظار منتصف
  /// الليل. محل يبيع حتى الواحدة صباحاً كان يجد ليلته موزّعة على يومين.
  ///
  /// [withdrawn] ما أخذه صاحب المحل من الدرج؛ يُسجَّل **سحب أرباح** لا
  /// مصروفاً — انظر [CashTxType].
  Future<void> closeDay({
    required double withdrawn,
    String note = '',
  }) async {
    final refs = _refs;
    final actor = ref.read(actorProvider);
    final now = DateTime.now();

    final batch = FirebaseFirestore.instance.batch();
    if (withdrawn > 0) {
      batch.set(
        refs.cashbox.doc(),
        CashTx(
          id: '',
          type: CashTxType.profitWithdrawal,
          amount: withdrawn,
          date: now,
          note: note.isEmpty ? 'إغلاق اليوم' : note,
          createdBy: actor.uid,
          createdByName: actor.name,
        ).toMap(),
      );
    }
    batch.set(
      refs.settings,
      {'lastDayClose': now.toIso8601String()},
      SetOptions(merge: true),
    );
    await batch.commit();
  }

  Future<void> addExpenseAccount(String name) =>
      _refs.expenseAccounts.doc().set({'name': name, 'note': ''});

  Future<void> deleteExpenseAccount(String id) =>
      _refs.expenseAccounts.doc(id).delete();
}

final cashboxServiceProvider = Provider<CashboxService>(CashboxService.new);
