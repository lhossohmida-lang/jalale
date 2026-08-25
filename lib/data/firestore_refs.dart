import 'package:cloud_firestore/cloud_firestore.dart';

/// مسارات Firestore في مكان واحد.
///
/// لماذا؟ لأن مسار مجموعة مكتوباً بيده في عشرين ملفاً هو خطأ إملائي واحد
/// ينتظر: مجموعة جديدة فارغة لا تُخطئ ولا تُنبّه، فقط تبدو البيانات ضائعة.
class StoreRefs {
  StoreRefs(this.db, this.storeId);

  final FirebaseFirestore db;
  final String storeId;

  DocumentReference<Map<String, dynamic>> get store =>
      db.collection('stores').doc(storeId);

  CollectionReference<Map<String, dynamic>> get users =>
      store.collection('users');
  CollectionReference<Map<String, dynamic>> get products =>
      store.collection('products');
  CollectionReference<Map<String, dynamic>> get sales =>
      store.collection('sales');
  CollectionReference<Map<String, dynamic>> get cashbox =>
      store.collection('cashbox_transactions');
  CollectionReference<Map<String, dynamic>> get expenseAccounts =>
      store.collection('expense_accounts');
  CollectionReference<Map<String, dynamic>> get suppliers =>
      store.collection('suppliers');
  CollectionReference<Map<String, dynamic>> get purchases =>
      store.collection('purchases');
  CollectionReference<Map<String, dynamic>> get customers =>
      store.collection('customers');
  CollectionReference<Map<String, dynamic>> get creditAccounts =>
      store.collection('credit_accounts');
  CollectionReference<Map<String, dynamic>> get installmentAccounts =>
      store.collection('installment_accounts');
  CollectionReference<Map<String, dynamic>> get reservations =>
      store.collection('reservations');
  CollectionReference<Map<String, dynamic>> get heldCarts =>
      store.collection('held_carts');
  CollectionReference<Map<String, dynamic>> get printJobs =>
      store.collection('print_jobs');

  /// مستند الإعدادات المشتركة — واحد لكل محل.
  DocumentReference<Map<String, dynamic>> get settings =>
      store.collection('settings').doc('store');

  // — المرآة العامة: يقرؤها أي زائر بلا مصادقة —
  DocumentReference<Map<String, dynamic>> get publicCatalog =>
      db.collection('publicCatalog').doc(storeId);
  CollectionReference<Map<String, dynamic>> get publicProducts =>
      publicCatalog.collection('products');
  DocumentReference<Map<String, dynamic>> get storefront =>
      publicCatalog.collection('meta').doc('storefront');

  /// أقسام المحل كما يراها المتجر العام.
  DocumentReference<Map<String, dynamic>> get publicDepartments =>
      publicCatalog.collection('meta').doc('departments');

  DocumentReference<Map<String, dynamic>> get publicOrdersRoot =>
      db.collection('publicOrders').doc(storeId);
  CollectionReference<Map<String, dynamic>> get publicOrders =>
      publicOrdersRoot.collection('orders');
  DocumentReference<Map<String, dynamic>> get orderCounter =>
      publicOrdersRoot.collection('meta').doc('counter');
}

/// خريطة الدخول: من المستخدم إلى محلّه ودوره فيه.
DocumentReference<Map<String, dynamic>> userStoreMap(
  FirebaseFirestore db,
  String uid,
) =>
    db.collection('user_store_map').doc(uid);
