import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/firestore_refs.dart';
import '../../data/session.dart';
import '../../models/app_user.dart';
import '../../models/store_settings.dart';

/// ينشئ محلاً **للحساب الداخل حالياً**.
///
/// 🔒 العطب الذي يوجد هذا الملف من أجله:
///
/// حسابٌ يُنشأ من **وحدة تحكّم Firebase** يُنشئ مستخدم Auth فقط — ولا يُنشئ
/// أياً من مستندات Firestore التي يحتاجها التطبيق: لا `user_store_map/{uid}`
/// ولا `stores/{uid}`. النتيجة أن المستخدم **يدخل بنجاح** ثم يجد التطبيق
/// عالقاً بلا تفسير، لأن كل شيء بعد الدخول يتفرّع عن خريطة الربط.
///
/// شاشة الدخول تُنشئ هذه المستندات، لكنها تفعل ذلك **مع إنشاء حساب جديد**
/// فقط. فمن سجّل حسابه خارج التطبيق لم يكن له سبيل إطلاقاً. هذه الدالة هي
/// ذلك السبيل: تعمل على حساب موجود بلا إنشاء حساب ثانٍ.
class StoreBootstrap {
  StoreBootstrap(this.ref);
  final Ref ref;

  /// ينشئ المحل ويربطه بالحساب الحالي.
  ///
  /// `storeId == uid` — نفس اصطلاح شاشة الدخول: يجعل `belongsToStore` صحيحاً
  /// لصاحب المحل بلا حاجة إلى مستند مستخدم، فيعمل أوّل دخول قبل كتابة أي شيء.
  ///
  /// الكتابة **دفعة واحدة**: لو نجحت خريطة الربط وفشلت الإعدادات لبقي الحساب
  /// في حالة نصف مهيّأة — وهي أسوأ من عدم التهيئة لأنها تبدو سليمة.
  Future<void> createStoreForCurrentUser({required String storeName}) async {
    final auth = ref.read(firebaseAuthProvider).currentUser;
    if (auth == null) {
      throw StateError('لا يوجد حساب داخل — سجّل الدخول أولاً');
    }
    final name = storeName.trim();
    if (name.isEmpty) throw StateError('اكتب اسم المحل');

    final db = ref.read(firestoreProvider);
    final uid = auth.uid;
    final refs = StoreRefs(db, uid);

    final batch = db.batch();
    batch.set(userStoreMap(db, uid), {'storeId': uid, 'role': 'owner'});
    batch.set(
      refs.users.doc(uid),
      AppUser(
        uid: uid,
        email: auth.email ?? '',
        name: nameFromEmail(auth.email ?? ''),
        isOwner: true,
        createdAt: DateTime.now(),
      ).toMap(),
    );
    batch.set(refs.settings, StoreSettings(storeName: name).toMap());
    await batch.commit();
  }

  /// يربط الحساب الحالي بمحل **قائم** كعامل.
  ///
  /// للحالة التي يكون فيها صاحب المحل قد أنشأ مستند العامل في `users` لكن
  /// خريطة الربط ضاعت (حذف يدوي، أو إنشاء الحساب من وحدة التحكّم).
  /// القواعد تسمح بإنشاء الخريطة لنفسه، والوصول الفعلي يبقى مشروطاً بوجود
  /// مستنده في `stores/{storeId}/users/{uid}` — فلا يمنح هذا أحداً شيئاً
  /// لم يمنحه صاحبُ المحل أصلاً.
  Future<void> linkToExistingStore(String storeId) async {
    final auth = ref.read(firebaseAuthProvider).currentUser;
    if (auth == null) {
      throw StateError('لا يوجد حساب داخل — سجّل الدخول أولاً');
    }
    final id = storeId.trim();
    if (id.isEmpty) throw StateError('اكتب معرّف المحل');

    final db = ref.read(firestoreProvider);

    // التحقّق أولاً: ربطٌ بمحل لا يملك المستخدمُ مستنداً فيه ينتج حساباً
    // يبدو مربوطاً ولا يقرأ شيئاً — وهو نفس الدوران الذي نعالجه هنا.
    final me = await StoreRefs(db, id).users.doc(auth.uid).get();
    if (!me.exists) {
      throw StateError(
        'هذا المحل لا يحوي حساباً باسمك — اطلب من صاحبه أن يضيفك عاملاً',
      );
    }

    await userStoreMap(db, auth.uid).set({
      'storeId': id,
      'role': 'employee',
    });
  }
}

final storeBootstrapProvider = Provider<StoreBootstrap>(StoreBootstrap.new);
