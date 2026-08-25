import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/branding/logo.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/widgets/glass.dart';
import '../../data/firestore_refs.dart';
import '../../data/session.dart';
import '../../models/app_user.dart';
import '../../models/store_settings.dart';

/// يحوّل خطأ Firebase إلى رسالة عربية مفهومة.
///
/// 🔒 **رسالة `permission-denied` بالذات لا تقول «انشر القواعد».**
/// العطب الحقيقي كان قاعدة حذف ناقصة في `user_store_map`: الحذف يفشل دائماً
/// برسالة صلاحيات، فيقضي المطوّر ساعة يعيد نشر قواعد منشورة أصلاً. الرسالة
/// الصادقة هي أن القواعد **لا تسمح بهذه العملية لهذا الحساب** — فيبحث القارئ
/// في القاعدة المعنيّة لا في عملية النشر.
String firebaseErrorAr(Object e) {
  if (e is FirebaseAuthException) {
    return switch (e.code) {
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' =>
        'بيانات الدخول غير صحيحة',
      'invalid-email' => 'البريد الإلكتروني غير صالح',
      'email-already-in-use' => 'هذا البريد مستعمل في حساب آخر',
      'weak-password' => 'كلمة المرور قصيرة — 6 أحرف على الأقل',
      'network-request-failed' => 'لا يوجد اتصال بالإنترنت',
      'too-many-requests' => 'محاولات كثيرة — انتظر قليلاً',
      _ => 'خطأ في الحساب: ${e.code}',
    };
  }
  if (e is FirebaseException) {
    final msg = e.message ?? '';

    // 🔒 حالة تُشبه رفض القواعد وليست منه إطلاقاً: **قاعدة Firestore غير
    // مُنشأة أو الـAPI غير مفعَّل** في المشروع. رمز الخطأ نفسه
    // (`permission-denied`) فيظنّ القارئ أن قواعده خاطئة ويقضي وقته يعدّلها،
    // بينما لا توجد قاعدة بيانات أصلاً تُطبَّق عليها القواعد.
    // التمييز من نصّ الرسالة وحده — ولا سبيل غيره.
    if (msg.contains('has not been used') ||
        msg.contains('is disabled') ||
        msg.contains('firestore.googleapis.com')) {
      return 'قاعدة بيانات Firestore غير مفعَّلة في المشروع. '
          'افتح وحدة تحكّم Firebase ← Firestore Database ← أنشئ قاعدة '
          'البيانات، ثم أعد تشغيل التطبيق.';
    }
    if (e.code == 'permission-denied') {
      return 'القواعد لا تسمح بهذه العملية لهذا الحساب';
    }
    if (e.code == 'unavailable') {
      return 'لا يوجد اتصال — العملية ستُرسَل عند عودة الشبكة';
    }
    return 'خطأ في قاعدة البيانات: ${e.code}';
  }
  return '$e';
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _storeName = TextEditingController();
  bool _creating = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _storeName.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() body) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await body();
    } catch (e) {
      if (mounted) setState(() => _error = tr(firebaseErrorAr(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signIn() => _run(() async {
        await ref.read(firebaseAuthProvider).signInWithEmailAndPassword(
              email: _email.text.trim(),
              password: _password.text,
            );
      });

  /// إنشاء محل جديد: حساب صاحبه، خريطة دخوله، ومستند إعداداته.
  ///
  /// `storeId == uid` لصاحب المحل — فيصير `belongsToStore` صحيحاً له بلا
  /// مستند مستخدم، وهو ما يجعل أول دخول يعمل قبل كتابة أي شيء آخر.
  Future<void> _createStore() => _run(() async {
        final name = _storeName.text.trim();
        if (name.isEmpty) throw 'اكتب اسم المحل';

        final auth = ref.read(firebaseAuthProvider);
        final cred = await auth.createUserWithEmailAndPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
        final uid = cred.user!.uid;
        final db = ref.read(firestoreProvider);
        final refs = StoreRefs(db, uid);

        final batch = db.batch();
        batch.set(userStoreMap(db, uid), {'storeId': uid, 'role': 'owner'});
        batch.set(refs.users.doc(uid), {
          ...AppUser(
            uid: uid,
            email: cred.user!.email ?? '',
            name: nameFromEmail(cred.user!.email ?? ''),
            isOwner: true,
            createdAt: DateTime.now(),
          ).toMap(),
        });
        batch.set(refs.settings, StoreSettings(storeName: name).toMap());
        await batch.commit();
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: GlassPanel(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 84,
                    child: Image(
                      image: ref.watch(logoImageProvider),
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.storefront, size: 64),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    tr(_creating ? 'إنشاء محل جديد' : 'تسجيل الدخول'),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (_creating) ...[
                    TextField(
                      controller: _storeName,
                      decoration:
                          InputDecoration(labelText: tr('اسم المحل')),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.username],
                    decoration: InputDecoration(
                      labelText: tr('البريد الإلكتروني'),
                      prefixIcon: const Icon(Icons.alternate_email),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: tr('كلمة المرور'),
                      prefixIcon: const Icon(Icons.lock_outline),
                    ),
                    onSubmitted: (_) =>
                        _busy ? null : (_creating ? _createStore() : _signIn()),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Sem.danger.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Sem.danger.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Sem.danger),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _busy
                          ? null
                          : (_creating ? _createStore : _signIn),
                      child: _busy
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(tr(_creating ? 'إنشاء' : 'دخول')),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                              _creating = !_creating;
                              _error = null;
                            }),
                    child: Text(
                      tr(_creating ? 'لديّ حساب — دخول' : 'إنشاء محل جديد'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// شاشة تظهر حين لم تصل بيانات Firebase بعد.
///
/// وجودها ليس ترفاً: بلا تهيئة ينهار التطبيق عند الإقلاع برسالة إنجليزية عن
/// `[core/not-initialized]` لا تدلّ على شيء. هذه تقول بالضبط ما ينقص.
class NotConfiguredScreen extends StatelessWidget {
  const NotConfiguredScreen({super.key, required this.details});
  final String details;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: GlassPanel(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.settings_suggest_outlined,
                      size: 54, color: Sem.warning),
                  const SizedBox(height: 14),
                  const Text(
                    'التطبيق غير مهيّأ بعد',
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'ضع بيانات مشروع Firebase في lib/firebase_options.dart '
                    'وملف google-services.json في android/app، ثم أعد التشغيل.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Sem.inkSoft),
                  ),
                  const SizedBox(height: 12),
                  SelectableText(
                    details,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Sem.inkSoft, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
