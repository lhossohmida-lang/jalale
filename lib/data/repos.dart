import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_user.dart';
import '../models/cashbox.dart';
import '../models/customer.dart';
import '../models/installment_account.dart';
import '../models/print_job.dart';
import '../models/product.dart';
import '../models/sale.dart';
import '../models/supplier.dart';
import 'session.dart';

/// ⚠️ **قاعدة الاستعلامات — لا `where` مع `orderBy` على حقلين مختلفين.**
///
/// كل تركيب من هذا النوع يطلب **فهرساً مركّباً** في Firestore. أوّل مرّة
/// يحدث ذلك عند الزبون تتجمّد الشاشة برسالة إنجليزية غامضة تحمل رابطاً
/// لإنشاء الفهرس — والزبون لا يملك حساب Firebase ولا يفهم الرسالة.
///
/// لذلك: **الفرز والفلترة محلياً**. حجم بيانات محل واحد (بضعة آلاف مستند)
/// يسمح بذلك بلا أن يُحسّ، والذاكرة أرخص بكثير من مكالمة دعم.
/// `orderBy` على حقل واحد بلا `where` مسموح — فهرسه تلقائي.
Stream<List<T>> _collection<T>(
  CollectionReference<Map<String, dynamic>>? ref,
  T Function(String id, Map<String, dynamic> data) build,
) {
  if (ref == null) return Stream.value(const []);
  return ref.snapshots().map(
        (s) => s.docs.map((d) => build(d.id, d.data())).toList(),
      );
}

final productsProvider = StreamProvider<List<Product>>((ref) {
  final refs = ref.watch(refsProvider);
  return _collection(refs?.products, Product.fromMap).map(
    (list) => list..sort((a, b) => a.name.compareTo(b.name)),
  );
});

/// آخر الفواتير. الحدّ 1000 يكفي شهوراً لمحل واحد، ويمنع تحميل سجلّ سنوات
/// كاملة في ذاكرة هاتف عند كل فتح للشاشة.
final salesProvider = StreamProvider<List<Sale>>((ref) {
  final refs = ref.watch(refsProvider);
  if (refs == null) return Stream.value(const []);
  return refs.sales
      .orderBy('date', descending: true)
      .limit(1000)
      .snapshots()
      .map((s) => s.docs.map((d) => Sale.fromMap(d.id, d.data())).toList());
});

final cashboxProvider = StreamProvider<List<CashTx>>((ref) {
  final refs = ref.watch(refsProvider);
  if (refs == null) return Stream.value(const []);
  return refs.cashbox
      .orderBy('date', descending: true)
      .limit(1500)
      .snapshots()
      .map((s) => s.docs.map((d) => CashTx.fromMap(d.id, d.data())).toList());
});

/// رصيد الصندوق = مجموع الحركات بإشاراتها.
final cashBalanceProvider = Provider<double>((ref) {
  final txs = ref.watch(cashboxProvider).value ?? const <CashTx>[];
  return txs.fold<double>(0, (s, t) => s + t.signed);
});

final expenseAccountsProvider = StreamProvider<List<ExpenseAccount>>((ref) {
  final refs = ref.watch(refsProvider);
  return _collection(refs?.expenseAccounts, ExpenseAccount.fromMap);
});

final customersProvider = StreamProvider<List<Customer>>((ref) {
  final refs = ref.watch(refsProvider);
  return _collection(refs?.customers, Customer.fromMap).map(
    (l) => l..sort((a, b) => a.name.compareTo(b.name)),
  );
});

final installmentAccountsProvider =
    StreamProvider<List<InstallmentAccount>>((ref) {
  final refs = ref.watch(refsProvider);
  return _collection(refs?.installmentAccounts, InstallmentAccount.fromMap).map(
    (l) => l..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
  );
});

final suppliersProvider = StreamProvider<List<Supplier>>((ref) {
  final refs = ref.watch(refsProvider);
  return _collection(refs?.suppliers, Supplier.fromMap).map(
    (l) => l..sort((a, b) => a.name.compareTo(b.name)),
  );
});

final purchasesProvider = StreamProvider<List<Purchase>>((ref) {
  final refs = ref.watch(refsProvider);
  return _collection(refs?.purchases, Purchase.fromMap).map(
    (l) => l..sort((a, b) => b.date.compareTo(a.date)),
  );
});

final heldCartsProvider = StreamProvider<List<HeldCart>>((ref) {
  final refs = ref.watch(refsProvider);
  return _collection(refs?.heldCarts, HeldCart.fromMap).map(
    (l) => l..sort((a, b) => b.date.compareTo(a.date)),
  );
});

final storeUsersProvider = StreamProvider<List<AppUser>>((ref) {
  final refs = ref.watch(refsProvider);
  return _collection(refs?.users, AppUser.fromMap).map(
    (l) => l..sort((a, b) => a.name.compareTo(b.name)),
  );
});

final printJobsProvider = StreamProvider<List<PrintJob>>((ref) {
  final refs = ref.watch(refsProvider);
  return _collection(refs?.printJobs, PrintJob.fromMap).map(
    (l) => l..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
  );
});

final publicOrdersProvider = StreamProvider<List<PublicOrder>>((ref) {
  final refs = ref.watch(refsProvider);
  return _collection(refs?.publicOrders, PublicOrder.fromMap).map(
    (l) => l..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
  );
});
