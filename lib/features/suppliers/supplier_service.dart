import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/firestore_refs.dart';
import '../../data/session.dart';
import '../../models/cashbox.dart';
import '../../models/supplier.dart';

class SupplierService {
  SupplierService(this.ref);
  final Ref ref;

  StoreRefs get _refs {
    final r = ref.read(refsProvider);
    if (r == null) throw StateError('لا يوجد محل — أعد تسجيل الدخول');
    return r;
  }

  Future<String> saveSupplier(Supplier s) async {
    final doc = s.id.isEmpty ? _refs.suppliers.doc() : _refs.suppliers.doc(s.id);
    await doc.set(s.toMap(), SetOptions(merge: true));
    return doc.id;
  }

  Future<void> deleteSupplier(String id) => _refs.suppliers.doc(id).delete();

  /// دفعة لمورّد: تنقص رصيده **وتخرج من الصندوق**.
  ///
  /// نوعها [CashTxType.supplierPayment] لا `expense`: تسديد دينٍ ثمنُ بضاعةٍ
  /// حُسبت تكلفتها عند البيع. عدّه مصروفاً يحسب البضاعة مرّتين.
  Future<void> paySupplier(Supplier supplier, double amount,
      {String note = ''}) async {
    if (amount <= 0) return;
    final actor = ref.read(actorProvider);
    final now = DateTime.now();

    final updated = supplier.copyWith(entries: [
      ...supplier.entries,
      SupplierEntry(
        id: _refs.suppliers.doc().id,
        amount: amount,
        date: now,
        isPayment: true,
        note: note,
        createdBy: actor.uid,
        createdByName: actor.name,
      ),
    ]);

    final batch = FirebaseFirestore.instance.batch();
    batch.set(_refs.suppliers.doc(supplier.id), updated.toMap());
    batch.set(
      _refs.cashbox.doc(),
      CashTx(
        id: '',
        type: CashTxType.supplierPayment,
        amount: amount,
        date: now,
        note: 'دفعة مورّد — ${supplier.name}',
        accountId: supplier.id,
        accountName: supplier.name,
        refId: supplier.id,
        createdBy: actor.uid,
        createdByName: actor.name,
      ).toMap(),
    );
    await batch.commit();
  }

  /// تسجيل مشترى.
  ///
  /// 🔒 **دفعة واحدة تفعل أربعة أشياء معاً**: تحدّث الكمية **وسعر الشراء** في
  /// كل منتج، وتزيد رصيد المورّد، وتُخرج المدفوع من الصندوق بنوع
  /// [CashTxType.purchase] المستقلّ، وتحفظ الفاتورة.
  ///
  /// لماذا معاً؟ لأن تحديث الكمية بلا تحديث التكلفة يترك المحل يبيع بسعر
  /// شراء قديم فيظنّ نفسه رابحاً وهو خاسر — واكتشاف الهامش السالب بعد أسبوع
  /// متأخّر جداً.
  Future<String> recordPurchase({
    required Supplier supplier,
    required List<PurchaseItem> items,
    required double paidNow,
    String note = '',
  }) async {
    final actor = ref.read(actorProvider);
    final doc = _refs.purchases.doc();
    final now = DateTime.now();

    final purchase = Purchase(
      id: doc.id,
      supplierId: supplier.id,
      supplierName: supplier.name,
      items: items,
      date: now,
      paidNow: paidNow,
      note: note,
      createdBy: actor.uid,
      createdByName: actor.name,
    );

    final batch = FirebaseFirestore.instance.batch();
    batch.set(doc, purchase.toMap());

    for (final item in items) {
      if (item.productId.isEmpty) continue;
      batch.update(_refs.products.doc(item.productId), {
        // increment لا كتابة قيمة محسوبة: جهازان قد يستلمان بضاعة معاً.
        'quantity': FieldValue.increment(item.quantity),
        'purchasePrice': item.unitCost,
        if (item.newSalePrice > 0) 'salePrice': item.newSalePrice,
        'updatedAt': now.toIso8601String(),
      });
    }

    // رصيد المورّد: المشترى كلّه ديناً، والمدفوع الآن ينقصه.
    final entries = <SupplierEntry>[
      ...supplier.entries,
      SupplierEntry(
        id: doc.id,
        amount: purchase.total,
        date: now,
        isPayment: false,
        note: purchase.title,
        refId: doc.id,
        createdBy: actor.uid,
        createdByName: actor.name,
      ),
      if (paidNow > 0)
        SupplierEntry(
          id: '${doc.id}_p',
          amount: paidNow,
          date: now,
          isPayment: true,
          note: 'مدفوع عند الشراء',
          refId: doc.id,
          createdBy: actor.uid,
          createdByName: actor.name,
        ),
    ];
    batch.set(
      _refs.suppliers.doc(supplier.id),
      supplier.copyWith(entries: entries).toMap(),
    );

    if (paidNow > 0) {
      batch.set(
        _refs.cashbox.doc(),
        CashTx(
          id: '',
          // 🔒 نوع مستقلّ — **ليس مصروفاً**.
          type: CashTxType.purchase,
          amount: paidNow,
          date: now,
          note: 'شراء — ${supplier.name}',
          accountId: supplier.id,
          accountName: supplier.name,
          refId: doc.id,
          createdBy: actor.uid,
          createdByName: actor.name,
        ).toMap(),
      );
    }

    await batch.commit();
    return doc.id;
  }
}

final supplierServiceProvider =
    Provider<SupplierService>(SupplierService.new);
