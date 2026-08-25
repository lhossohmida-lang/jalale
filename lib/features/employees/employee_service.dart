import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/firestore_refs.dart';
import '../../data/session.dart';
import '../../models/app_user.dart';

class EmployeeService {
  EmployeeService(this.ref);
  final Ref ref;

  StoreRefs get _refs {
    final r = ref.read(refsProvider);
    if (r == null) throw StateError('لا يوجد محل — أعد تسجيل الدخول');
    return r;
  }

  /// إنشاء حساب عامل.
  ///
  /// 🔒 **تطبيق Firebase ثانوي باسم فريد لكل محاولة.** سببان، كلاهما عطبٌ وقع:
  ///
  /// 1. `createUserWithEmailAndPassword` **يسجّل دخول المستخدم الجديد تلقائياً**
  ///    على النسخة التي نُودي عليها. لو استُعملت النسخة الافتراضية لخرج
  ///    صاحبُ المحل من حسابه ودخل بحساب عامله الذي أنشأه للتوّ.
  /// 2. اسم ثابت للتطبيق الثانوي (مثل `'secondary'`) **يورّث جلسة المحاولة
  ///    السابقة**: المحاولة الثانية تجد نسخةً فيها مستخدم قديم فتتصرّف
  ///    تصرّفاً غير متوقّع. الاسم الفريد يضمن نسخة نظيفة في كل مرّة.
  ///
  /// وإن فشل حفظ المستندات **يُحذف حساب Auth اليتيم**: بدون ذلك يبقى البريد
  /// محجوزاً إلى الأبد ولا يمكن إعادة إنشاء العامل بنفسه، ولا حذفه من
  /// التطبيق لأنه يتطلّب Admin SDK.
  Future<AppUser> createEmployee({
    required String email,
    required String password,
    required String name,
    required Set<AppSection> sections,
    double salary = 0,
    SalaryKind salaryKind = SalaryKind.monthly,
  }) async {
    final refs = _refs;
    final storeId = refs.storeId;

    final appName = 'emp_${DateTime.now().microsecondsSinceEpoch}';
    final secondary = await Firebase.initializeApp(
      name: appName,
      options: Firebase.app().options,
    );

    User? created;
    try {
      final auth = FirebaseAuth.instanceFor(app: secondary);
      final cred = await auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      created = cred.user;
      final uid = created!.uid;

      final user = AppUser(
        uid: uid,
        email: email.trim(),
        name: name.trim().isEmpty ? nameFromEmail(email) : name.trim(),
        isOwner: false,
        sections: sections,
        salary: salary,
        salaryKind: salaryKind,
        createdAt: DateTime.now(),
      );

      // خريطة الدخول أولاً: بدونها لا يستطيع العامل الوصول إلى المحل أصلاً.
      // حقولها محدودة بـ storeId و role — تفرضه قواعد الأمان بـ hasOnly.
      await userStoreMap(ref.read(firestoreProvider), uid).set({
        'storeId': storeId,
        'role': 'employee',
      });
      await refs.users.doc(uid).set(user.toMap());

      return user;
    } catch (e) {
      // تنظيف الحساب اليتيم — وإلا بقي البريد محجوزاً بلا مالك.
      try {
        await created?.delete();
      } catch (_) {
        // فشل التنظيف لا يُخفي الخطأ الأصلي: هو ما يحتاج المستخدم رؤيته.
      }
      rethrow;
    } finally {
      // إغلاق النسخة الثانوية دائماً — تركها مفتوحة يُراكم نسخاً في الذاكرة
      // مع كل عامل يُضاف.
      await secondary.delete();
    }
  }

  Future<void> updateEmployee(AppUser user) =>
      _refs.users.doc(user.uid).set(user.toMap());

  /// حذف العامل: **المستندان فقط**.
  ///
  /// حساب Auth نفسه لا يُحذف — يتطلّب Admin SDK وخادماً. لكن بلا خريطة دخول
  /// لا يستطيع العامل الوصول إلى أي بيانات: يسجّل الدخول ويجد نفسه بلا محل.
  ///
  /// 🔒 حذف `user_store_map` يحتاج **قاعدة حذف صريحة** في firestore.rules.
  /// نسيانها كان يجعل الحذف يفشل دائماً برسالة `permission-denied` مضلِّلة
  /// توحي بأن القواعد لم تُنشر أصلاً.
  Future<void> deleteEmployee(String uid) async {
    await _refs.users.doc(uid).delete();
    await userStoreMap(ref.read(firestoreProvider), uid).delete();
  }

  /// تعديل اسم المستخدم الحالي — حقل «اسمي في السجل».
  Future<void> renameSelf(String name) async {
    final uid = ref.read(actorProvider).uid;
    if (uid.isEmpty) return;
    await _refs.users.doc(uid).set({'name': name}, SetOptions(merge: true));
  }
}

final employeeServiceProvider =
    Provider<EmployeeService>(EmployeeService.new);
