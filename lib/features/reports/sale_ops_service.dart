import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/firestore_refs.dart';
import '../../data/repos.dart';
import '../../data/session.dart';
import '../../models/cashbox.dart';
import '../../models/installment_account.dart';
import '../../models/sale.dart';
import 'finance.dart';

/// إرجاع سطر من فاتورة وحذف فاتورة — **كأن البيعة لم تقع**.
///
/// القاعدة كما طلبها صاحب المحل حرفياً: إرجاع منتج = حذف ذلك المنتج وحده
/// وإرجاعه للمخزون، وتعود كل القيم كأنه لم يُبَع.
class SaleOpsService {
  SaleOpsService(this.ref);
  final Ref ref;

  StoreRefs get _refs {
    final r = ref.read(refsProvider);
    if (r == null) throw StateError('لا يوجد محل — أعد تسجيل الدخول');
    return r;
  }

  /// يُرجع سطراً واحداً من فاتورة.
  ///
  /// كل شيء في **دفعة واحدة ذرّية**: لو نجحت إعادة الكمية وفشل تعديل
  /// الفاتورة لصار في المخزون قطعة زائدة تقابلها فاتورة تدّعي أنها بِيعت.
  Future<ReturnSplit> returnItem({
    required Sale sale,
    required int itemIndex,
    required int quantity,
  }) async {
    if (itemIndex < 0 || itemIndex >= sale.items.length) {
      throw StateError('سطر غير موجود في الفاتورة');
    }
    final item = sale.items[itemIndex];
    final qty = quantity.clamp(1, item.quantity);

    final refs = _refs;
    final actor = ref.read(actorProvider);
    final now = DateTime.now();

    // الفاتورة بعد الإرجاع.
    final nextItems = [...sale.items];
    if (qty >= item.quantity) {
      nextItems.removeAt(itemIndex);
    } else {
      nextItems[itemIndex] = SaleItem(
        productId: item.productId,
        name: item.name,
        quantity: item.quantity - qty,
        unitPrice: item.unitPrice,
        unitCost: item.unitCost,
        size: item.size,
        color: item.color,
        barcode: item.barcode,
      );
    }
    final newTotal =
        nextItems.fold<double>(0, (s, i) => s + i.lineTotal);

    final split = splitReturn(
      paidAmount: sale.paidAmount,
      oldTotal: sale.total,
      newTotal: newTotal,
    );

    final batch = FirebaseFirestore.instance.batch();

    // 1) الكمية تعود إلى المخزون.
    if (item.productId.isNotEmpty) {
      batch.update(refs.products.doc(item.productId), {
        'quantity': FieldValue.increment(qty),
      });
    }

    // 2) الفاتورة تنقص، أو تُحذف إن فرغت.
    if (nextItems.isEmpty) {
      batch.delete(refs.sales.doc(sale.id));
    } else {
      batch.update(refs.sales.doc(sale.id), {
        'items': nextItems.map((i) => i.toMap()).toList(),
        'total': newTotal,
        'paidAmount': split.newPaidAmount,
      });
    }

    // 3) حركة صندوق **بنوع الإرجاع** — وفقط بالنقد المردود فعلاً.
    //
    // 🔒 النوع `saleReturn` لا `expense`: الفاتورة نقصت أصلاً بقيمة السلعة
    // فنقصت الفائدة الخام؛ عدُّه مصروفاً يخصمه مرّة ثانية.
    if (split.cashRefund > 0.01) {
      batch.set(
        refs.cashbox.doc(),
        CashTx(
          id: '',
          type: CashTxType.saleReturn,
          amount: split.cashRefund,
          date: now,
          note: 'إرجاع — ${item.name}',
          refId: sale.id,
          accountId: sale.customerId,
          accountName: sale.customerName,
          createdBy: actor.uid,
          createdByName: actor.name,
        ).toMap(),
      );
    }

    // 4) الذمّة تنقص في حساب التقسيط المرتبط.
    if (split.debtDrop > 0.01) {
      _reduceDebt(batch, sale, split.debtDrop, actor, now);
    }

    await batch.commit();
    return split;
  }

  /// يحذف فاتورة كاملةً ويعيد كل أثر لها.
  Future<void> deleteSale(Sale sale) async {
    final refs = _refs;
    final actor = ref.read(actorProvider);
    final now = DateTime.now();

    final batch = FirebaseFirestore.instance.batch();

    // 1) حذف **كل** حركات الصندوق المرتبطة بالفاتورة.
    //
    // تُلتقط بالمعرّف، وأيضاً بالحركات القديمة التي تحمل رقم الفاتورة في
    // ملاحظتها — تلك سُجّلت قبل وجود حقل `refId` ولا سبيل إليها غير النصّ.
    final txs = ref.read(cashboxProvider).value ?? const <CashTx>[];
    for (final t in txs) {
      final linked = t.refId == sale.id ||
          (t.refId.isEmpty && sale.number > 0 &&
              t.note.contains('#${sale.number}'));
      if (linked) batch.delete(refs.cashbox.doc(t.id));
    }

    // 2) إرجاع البضاعة للمخزون.
    for (final item in sale.items) {
      if (item.productId.isEmpty) continue;
      batch.update(refs.products.doc(item.productId), {
        'quantity': FieldValue.increment(item.quantity),
      });
    }

    // 3) 🔒 الذمّة تنقص بالمتبقّي.
    //
    // الحذف كان يترك الذمّة كما هي، فيُحذف بيع كريدي **ويبقى الدَّين
    // مطالَباً به إلى الأبد بلا فاتورة تسنده** — والزبون يُطالَب بثمن بضاعة
    // عادت إلى الرفّ.
    if (sale.remaining > 0.01) {
      _reduceDebt(batch, sale, sale.remaining, actor, now);
    }

    batch.delete(refs.sales.doc(sale.id));
    await batch.commit();
  }

  /// يخصم [amount] من حساب التقسيط المرتبط بالفاتورة.
  void _reduceDebt(
    WriteBatch batch,
    Sale sale,
    double amount,
    Actor actor,
    DateTime now,
  ) {
    if (sale.installmentAccountId.isEmpty) return;
    final accounts =
        ref.read(installmentAccountsProvider).value ?? const <InstallmentAccount>[];
    final acc = accounts
        .where((a) => a.id == sale.installmentAccountId)
        .firstOrNull;
    if (acc == null) return;

    // يُسجَّل دفعةً بقيمة الخصم: الحساب يُشتقّ من قيوده كلّها، فالخصم
    // يجب أن يكون قيداً لا تعديلاً لرقم مخزَّن — وإلا اختلّ الاشتقاق.
    final entry = InstallmentEntry(
      id: '${sale.id}_ret_${now.microsecondsSinceEpoch}',
      kind: EntryKind.payment,
      amount: amount,
      date: now,
      allocations: const [],
      note: 'خصم إرجاع بضاعة',
      createdBy: actor.uid,
      createdByName: actor.name,
    );
    batch.update(_refs.installmentAccounts.doc(acc.id), {
      'entries': [...acc.entries, entry].map((e) => e.toMap()).toList(),
    });
  }
}

final saleOpsServiceProvider =
    Provider<SaleOpsService>(SaleOpsService.new);
