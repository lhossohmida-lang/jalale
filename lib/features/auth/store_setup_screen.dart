import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/widgets/glass.dart';
import '../../data/session.dart';
import 'login_screen.dart' show firebaseErrorAr;
import 'pin_gate.dart';
import 'store_bootstrap.dart';

/// شاشة «داخل لكن بلا محل».
///
/// 🔒 تحلّ محلّ **دائرة تحميل لا تتوقّف**.
///
/// الحالة تحدث كلّما وُجد حساب Auth بلا مستند `user_store_map` — وأشيع سببها
/// إنشاء الحساب من وحدة تحكّم Firebase بدل التطبيق. قبل هذه الشاشة كان
/// المستخدم يرى دائرة تدور إلى الأبد: لا رسالة، ولا زرّ، ولا حتى وسيلة
/// للخروج من الحساب وتجربة غيره.
///
/// القاعدة المستفادة: **الدوران اللانهائي ليس حالة تحميل، بل عطب.** كل
/// انتظار يجب أن ينتهي إلى نتيجة أو إلى تفسير وخيار.
class StoreSetupScreen extends ConsumerStatefulWidget {
  const StoreSetupScreen({super.key, this.error});

  /// خطأ قراءة خريطة الربط إن وُجد (قواعد غير منشورة، انقطاع…).
  final Object? error;

  @override
  ConsumerState<StoreSetupScreen> createState() => _StoreSetupScreenState();
}

class _StoreSetupScreenState extends ConsumerState<StoreSetupScreen> {
  final _storeName = TextEditingController();
  final _storeId = TextEditingController();
  bool _joinMode = false;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _storeName.dispose();
    _storeId.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() body) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await body();
      // لا تنقّل يدوي: الراوتر يستمع إلى خريطة الربط ويعيد التوجيه وحده
      // بمجرّد وصول المستند.
    } catch (e) {
      if (mounted) setState(() => _message = tr(firebaseErrorAr(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authStateProvider).value;
    final email = auth?.email ?? '';
    final uid = auth?.uid ?? '';

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: GlassPanel(
              padding: const EdgeInsets.all(26),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.storefront_outlined,
                      size: 48, color: Sem.warning),
                  const SizedBox(height: 12),
                  Text(
                    tr('حسابك ليس مرتبطاً بأي محل'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('الدخول نجح. لكن الحساب المُنشأ من وحدة تحكّم Firebase '
                        'يُنشئ مستخدماً فقط — لا يُنشئ المحل. أنشئ محلك الآن '
                        'بهذا الحساب نفسه.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Sem.inkSoft, fontSize: 13),
                  ),

                  if (email.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Sem.ink.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.alternate_email,
                                  size: 16, color: Sem.inkSoft),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(email,
                                    style: const TextStyle(fontSize: 13)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.key_outlined,
                                  size: 16, color: Sem.inkSoft),
                              const SizedBox(width: 6),
                              Expanded(
                                child: SelectableText(
                                  uid,
                                  style: const TextStyle(
                                      fontSize: 11, color: Sem.inkSoft),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],

                  // خطأ القراءة يُعرض صراحةً: أشيع أسبابه أن القواعد لم
                  // تُنشر بعد، وبلا هذه الرسالة يبدو الأمر عطلاً غامضاً.
                  if (widget.error != null) ...[
                    const SizedBox(height: 14),
                    _box(
                      Sem.danger,
                      Icons.gpp_bad_outlined,
                      '${tr(firebaseErrorAr(widget.error!))}\n\n'
                      '${tr('تحقّق بالترتيب:')}\n'
                      '${tr('1) أنشئ قاعدة Firestore في وحدة تحكّم Firebase')}'
                      '\n'
                      '${tr('2) انشر القواعد:')} '
                      'firebase deploy --only firestore:rules',
                    ),
                  ],

                  const SizedBox(height: 18),
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                          value: false, label: Text(tr('إنشاء محل جديد'))),
                      ButtonSegment(
                          value: true, label: Text(tr('الانضمام لمحل'))),
                    ],
                    selected: {_joinMode},
                    onSelectionChanged: _busy
                        ? null
                        : (s) => setState(() {
                              _joinMode = s.first;
                              _message = null;
                            }),
                  ),
                  const SizedBox(height: 14),

                  if (_joinMode) ...[
                    TextField(
                      controller: _storeId,
                      decoration: InputDecoration(
                        labelText: tr('معرّف المحل'),
                        helperText:
                            tr('يأخذه صاحب المحل من إعداداته ويعطيك إياه'),
                        prefixIcon: const Icon(Icons.link),
                      ),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _run(() => ref
                              .read(storeBootstrapProvider)
                              .linkToExistingStore(_storeId.text)),
                      icon: const Icon(Icons.link),
                      label: Text(tr('ربط الحساب بالمحل')),
                    ),
                  ] else ...[
                    TextField(
                      controller: _storeName,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: tr('اسم المحل'),
                        prefixIcon: const Icon(Icons.storefront_outlined),
                      ),
                      onSubmitted: (_) => _busy ? null : _create(),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: _busy ? null : _create,
                      icon: _busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.add_business_outlined),
                      label: Text(tr('إنشاء المحل بهذا الحساب')),
                    ),
                  ],

                  if (_message != null) ...[
                    const SizedBox(height: 12),
                    _box(Sem.danger, Icons.error_outline, _message!),
                  ],

                  const SizedBox(height: 10),
                  TextButton.icon(
                    // مخرجٌ دائماً: بلا زرّ خروج يبقى المستخدم حبيس حسابٍ
                    // لا يعمل ولا يستطيع تجربة غيره.
                    onPressed: _busy
                        ? null
                        : () async {
                            ref.read(pinUnlockProvider.notifier).lockAll();
                            await ref.read(firebaseAuthProvider).signOut();
                          },
                    icon: const Icon(Icons.logout, size: 18),
                    label: Text(tr('الخروج وتجربة حساب آخر')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _create() => _run(() => ref
      .read(storeBootstrapProvider)
      .createStoreForCurrentUser(storeName: _storeName.text));

  Widget _box(Color color, IconData icon, String text) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: SelectableText(
                text,
                style: TextStyle(color: color, fontSize: 12.5),
              ),
            ),
          ],
        ),
      );
}

/// شاشة انتظار **محدودة**: تشرح ما يجري وتعطي مخرجاً بعد تأخّر غير طبيعي.
///
/// دائرةٌ تدور بلا نصّ ولا زرّ لا تُميّز «بطء شبكة» عن «عُلِّق التطبيق»،
/// فيبقى المستخدم ينتظر شيئاً لن يأتي.
class SessionLoadingScreen extends ConsumerStatefulWidget {
  const SessionLoadingScreen({super.key, this.label});

  final String? label;

  @override
  ConsumerState<SessionLoadingScreen> createState() =>
      _SessionLoadingScreenState();
}

class _SessionLoadingScreenState extends ConsumerState<SessionLoadingScreen> {
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    // ثماني ثوانٍ: أطول بكثير من أي قراءة طبيعية، وأقصر من صبر أي مستخدم.
    Future<void>.delayed(const Duration(seconds: 8), () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  widget.label ?? tr('جارٍ تحميل بيانات المحل…'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Sem.inkSoft),
                ),
                if (_slow) ...[
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      tr('التحميل يطول أكثر من المعتاد. تحقّق من الاتصال، '
                          'أو أن قواعد Firestore منشورة.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Sem.warning, fontSize: 12.5),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: () async {
                      ref.read(pinUnlockProvider.notifier).lockAll();
                      await ref.read(firebaseAuthProvider).signOut();
                    },
                    icon: const Icon(Icons.logout, size: 18),
                    label: Text(tr('خروج')),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
}
