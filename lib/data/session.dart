import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_user.dart';
import '../models/store_settings.dart';
import 'firestore_refs.dart';

final firebaseAuthProvider = Provider<FirebaseAuth>((_) => FirebaseAuth.instance);
final firestoreProvider =
    Provider<FirebaseFirestore>((_) => FirebaseFirestore.instance);

final authStateProvider = StreamProvider<User?>(
  (ref) => ref.watch(firebaseAuthProvider).authStateChanges(),
);

/// خريطة الدخول: `user_store_map/{uid}` → المحل والدور.
class StoreMapping {
  const StoreMapping({required this.storeId, required this.role});
  final String storeId;
  final String role;
  bool get isOwner => role == 'owner';
}

final storeMappingProvider = StreamProvider<StoreMapping?>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value(null);
  final db = ref.watch(firestoreProvider);
  return userStoreMap(db, user.uid).snapshots().map((d) {
    final m = d.data();
    if (m == null) return null;
    final sid = '${m['storeId'] ?? ''}';
    if (sid.isEmpty) return null;
    return StoreMapping(storeId: sid, role: '${m['role'] ?? 'employee'}');
  });
});

final storeIdProvider = Provider<String?>(
  (ref) => ref.watch(storeMappingProvider).value?.storeId,
);

/// مراجع المسارات للمحل الحالي. null قبل تمام الدخول.
final refsProvider = Provider<StoreRefs?>((ref) {
  final sid = ref.watch(storeIdProvider);
  if (sid == null) return null;
  return StoreRefs(ref.watch(firestoreProvider), sid);
});

/// المستخدم الحالي بصلاحياته.
///
/// صاحب المحل قد لا يملك مستنداً في `users` (uid == storeId) — فيُبنى له
/// مستخدم مالك افتراضي حتى لا يجد نفسه بلا صلاحيات في محلّه.
final currentUserProvider = StreamProvider<AppUser?>((ref) {
  final auth = ref.watch(authStateProvider).value;
  final mapping = ref.watch(storeMappingProvider).value;
  final refs = ref.watch(refsProvider);
  if (auth == null || mapping == null || refs == null) {
    return Stream.value(null);
  }
  return refs.users.doc(auth.uid).snapshots().map((d) {
    final m = d.data();
    if (m == null) {
      return AppUser(
        uid: auth.uid,
        email: auth.email ?? '',
        name: nameFromEmail(auth.email ?? ''),
        isOwner: mapping.isOwner || auth.uid == mapping.storeId,
      );
    }
    return AppUser.fromMap(auth.uid, m);
  });
});

/// الفاعل الذي يُكتب في كل معاملة: uid واسمه المعروض (§9).
class Actor {
  const Actor(this.uid, this.name);
  final String uid;
  final String name;
  static const empty = Actor('', '');
}

final actorProvider = Provider<Actor>((ref) {
  final u = ref.watch(currentUserProvider).value;
  if (u == null) return Actor.empty;
  return Actor(u.uid, u.name);
});

/// إعدادات المحل المشتركة.
final settingsProvider = StreamProvider<StoreSettings>((ref) {
  final refs = ref.watch(refsProvider);
  if (refs == null) return Stream.value(const StoreSettings());
  return refs.settings.snapshots().map(
        (d) => StoreSettings.fromMap(d.data() ?? const {}),
      );
});

/// نسخة متزامنة من الإعدادات للقراءة السريعة داخل الدوال.
/// ترجع إعدادات فارغة أثناء التحميل بدل أن ترمي — شاشة بإعدادات افتراضية
/// أفضل من شاشة بيضاء.
final settingsValueProvider = Provider<StoreSettings>(
  (ref) => ref.watch(settingsProvider).value ?? const StoreSettings(),
);
