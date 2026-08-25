import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/firestore_refs.dart';
import '../../data/session.dart';
import '../../models/cashbox.dart';
import '../../models/customer.dart';
import '../../models/installment_account.dart';
import '../../models/sale.dart';
import '../installments/installment_math.dart';
import 'cart.dart';

/// نتيجة بيع: المعرّفات مولَّدة **قبل** الكتابة، فتستعملها الواجهة فوراً.
class SaleResult {
  const SaleResult({required this.sale, this.accountId = ''});
  final Sale sale;
  final String accountId;
}

class SaleService {
  SaleService(this.ref);
  final Ref ref;

  StoreRefs get _refs {
    final r = ref.read(refsProvider);
    if (r == null) throw StateError('لا يوجد محل — أعد تسجيل الدخول');
    return r;
  }

  /// **بيع متفائل**: يُولَّد معرّف المستند محلياً وتُبنى الفاتورة كاملة، ثم
  /// تُرسل الكتابة بلا انتظار (`unawaited`).
  ///
  /// لماذا؟ لأن `await` على كتابة Firestore في محل بشبكة ضعيفة يعني بائعاً
  /// واقفاً أمام زبون ينتظر دائرةً تدور. الاستمرارية المحلّية (offline
  /// persistence) تضمن وصول الكتابة لاحقاً، ومعرّف المستند معروف من الآن
  /// فيمكن طباعة الوصل فوراً.
  SaleResult sellCash({
    required CartState cart,
    String note = '',
  }) {
    final refs = _refs;
    final actor = ref.read(actorProvider);
    final doc = refs.sales.doc();
    final now = DateTime.now();

    final sale = Sale(
      id: doc.id,
      items: [for (final l in cart.lines) l.toSaleItem(cart.discountPercent)],
      total: cart.total,
      date: now,
      mode: PaymentMode.cash,
      discount: cart.discountValue,
      customerId: cart.customerId,
      customerName: cart.customerName,
      createdBy: actor.uid,
      createdByName: actor.name,
      note: note,
    );

    final batch = FirebaseFirestore.instance.batch();
    batch.set(doc, sale.toMap());
    _decrementStock(batch, sale);
    batch.set(refs.cashbox.doc(), CashTx(
      id: '',
      type: CashTxType.sale,
      amount: sale.total,
      date: now,
      note: sale.title,
      refId: sale.id,
      createdBy: actor.uid,
      createdByName: actor.name,
    ).toMap());

    unawaited(batch.commit());
    return SaleResult(sale: sale);
  }

  /// بيع بالتقسيط: فاتورة + حساب تقسيط + حركة صندوق بالعربون + إنقاص المخزون
  /// — **دفعة Firestore واحدة**.
  ///
  /// الدفعة الواحدة ليست تحسيناً بل صحّة: لو كُتبت الفاتورة ونجحت ثم فشل
  /// حساب التقسيط، لصار في السجل بيعٌ بمبلغ لا يقابله دين على أحد.
  SaleResult sellInstallment({
    required CartState cart,
    required double cashTotal,
    required int months,
    required double ratePercent,
    required double downPayment,
    required DateTime firstDueDate,
    required String customerId,
    required String customerName,
    required String customerPhone,
    String note = '',
  }) {
    final refs = _refs;
    final actor = ref.read(actorProvider);
    final saleDoc = refs.sales.doc();
    final accDoc = refs.installmentAccounts.doc();
    final now = DateTime.now();

    final total = installmentTotal(cashTotal, ratePercent);

    final items = [
      for (final l in cart.lines) l.toSaleItem(cart.discountPercent),
    ];

    final sale = Sale(
      id: saleDoc.id,
      items: items,
      // الفاتورة توثّق ما التزم به الزبون: **السعر بالتقسيط** لا الكاش.
      total: total,
      date: now,
      mode: PaymentMode.installment,
      discount: cart.discountValue,
      customerId: customerId,
      customerName: customerName,
      installmentAccountId: accDoc.id,
      createdBy: actor.uid,
      createdByName: actor.name,
      note: note,
    );

    final account = InstallmentAccount(
      id: accDoc.id,
      customerId: customerId,
      customerName: customerName,
      customerPhone: customerPhone,
      cashTotal: cashTotal,
      ratePercent: ratePercent,
      total: total,
      downPayment: downPayment,
      dueDates: buildSchedule(firstDueDate, months),
      createdAt: now,
      saleId: sale.id,
      itemsLabel: sale.title,
      createdBy: actor.uid,
      createdByName: actor.name,
    );

    final batch = FirebaseFirestore.instance.batch();
    batch.set(saleDoc, sale.toMap());
    batch.set(accDoc, account.toMap());
    _decrementStock(batch, sale);

    if (downPayment > 0) {
      batch.set(refs.cashbox.doc(), CashTx(
        id: '',
        type: CashTxType.installmentPayment,
        amount: downPayment,
        date: now,
        note: 'عربون تقسيط — $customerName',
        accountId: customerId,
        accountName: customerName,
        refId: accDoc.id,
        createdBy: actor.uid,
        createdByName: actor.name,
      ).toMap());
    }

    unawaited(batch.commit());
    return SaleResult(sale: sale, accountId: accDoc.id);
  }

  /// إنقاص المخزون بـ `FieldValue.increment`.
  ///
  /// لماذا increment لا كتابة قيمة محسوبة؟ لأن هاتف البائع وحاسوب الصندوق قد
  /// يبيعان نفس المنتج في نفس اللحظة: كتابة `quantity = 7` من الجهازين تُضيع
  /// إحدى البيعتين، بينما `increment(-1)` مرّتين تُنقص اثنتين دائماً.
  void _decrementStock(WriteBatch batch, Sale sale) {
    for (final item in sale.items) {
      if (item.productId.isEmpty) continue;
      batch.update(_refs.products.doc(item.productId), {
        'quantity': FieldValue.increment(-item.quantity),
      });
    }
  }

  /// ينشئ زبوناً جديداً ويُرجع معرّفه — للبيع بالتقسيط لزبون غير مسجَّل.
  String createCustomer(String name, String phone) {
    final doc = _refs.customers.doc();
    unawaited(doc.set(Customer(
      id: doc.id,
      name: name,
      phone: phone,
      createdAt: DateTime.now(),
    ).toMap()));
    return doc.id;
  }

  /// تعليق السلّة الحالية.
  void holdCart(CartState cart, String label) {
    final doc = _refs.heldCarts.doc();
    unawaited(doc.set(HeldCart(
      id: doc.id,
      items: [for (final l in cart.lines) l.toSaleItem(0)],
      date: DateTime.now(),
      label: label,
      discount: cart.discountPercent,
    ).toMap()));
  }

  void deleteHeldCart(String id) =>
      unawaited(_refs.heldCarts.doc(id).delete());
}

final saleServiceProvider = Provider<SaleService>(SaleService.new);
