import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/widgets/glass.dart';
import '../../data/session.dart';
import '../../models/app_user.dart';

/// تجزئة الرقم السرّي. **الرقم نفسه لا يُخزَّن أبداً** — لا في Firestore ولا
/// في الجهاز: من يقرأ مستند الإعدادات لا يستطيع استنتاج الرقم منه.
String hashPin(String pin) =>
    sha256.convert(utf8.encode('taqsit:${pin.trim()}')).toString();

bool verifyPin(String pin, String hash) =>
    hash.isNotEmpty && hashPin(pin) == hash;

/// الأقسام المفتوحة في هذه الجلسة.
///
/// الفتح **لكل قسم على حدة ويدوم للجلسة**: صاحب المحل يفتح «الصندوق» مرّة
/// ويعمل فيه ساعة بلا أن يعيد كتابة الرقم عند كل رجوع — لكن فتح الصندوق
/// لا يفتح «العمال».
class PinUnlock extends Notifier<Set<AppSection>> {
  @override
  Set<AppSection> build() => {};

  void unlock(AppSection s) => state = {...state, s};

  /// عند تسجيل الخروج أو تبديل المستخدم يجب أن يُقفل كل شيء من جديد.
  void lockAll() => state = {};

  bool isUnlocked(AppSection s) => state.contains(s);
}

final pinUnlockProvider =
    NotifierProvider<PinUnlock, Set<AppSection>>(PinUnlock.new);

/// بوابة القفل حول قسم محمي.
///
/// 🔒 **موضعها في الراوتر نفسه لا داخل الشاشة.** لو كان القفل داخل الشاشة
/// لبقيت الشاشة تُبنى وتقرأ بياناتها ثم تُغطّى بحوار — أي أن الأرقام تُحمَّل
/// وتُعرض للحظة قبل القفل. هنا لا يُبنى شيء قبل الفتح.
///
/// **نقطة البيع وحدها خارج البوابة**: العامل يبيع بلا رقم، وكل ما عداه محمي.
class PinGate extends ConsumerStatefulWidget {
  const PinGate({super.key, required this.section, required this.child});

  final AppSection section;
  final Widget child;

  @override
  ConsumerState<PinGate> createState() => _PinGateState();
}

class _PinGateState extends ConsumerState<PinGate> {
  final _controller = TextEditingController();
  String? _error;
  bool _passedWithoutPin = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String hash) {
    if (verifyPin(_controller.text, hash)) {
      ref.read(pinUnlockProvider.notifier).unlock(widget.section);
    } else {
      setState(() => _error = tr('الرقم السرّي غير صحيح'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsValueProvider);
    final unlocked = ref.watch(pinUnlockProvider).contains(widget.section);

    if (unlocked) return widget.child;

    // بلا رقم مضبوط **تمرّ البوابة** — لكن بتنبيه ظاهر. الحجب هنا كان سيقفل
    // التطبيق كلّه على صاحب محل جديد لم يضبط رقماً بعد.
    if (!settings.hasPin) {
      if (!_passedWithoutPin) {
        _passedWithoutPin = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(tr('لا يوجد رقم سرّي مضبوط — الأقسام كلّها مفتوحة')),
              backgroundColor: Sem.warning,
            ),
          );
        });
      }
      return widget.child;
    }

    return Scaffold(
      appBar: AppBar(title: Text(tr(widget.section.arabicName))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: GlassPanel(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 42, color: Sem.inkSoft),
                const SizedBox(height: 12),
                Text(
                  trf('قسم {0} مقفل', [tr(widget.section.arabicName)]),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _controller,
                  autofocus: true,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    labelText: tr('الرقم السرّي'),
                    errorText: _error,
                  ),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => _submit(settings.pinHash),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _submit(settings.pinHash),
                    icon: const Icon(Icons.lock_open),
                    label: Text(tr('فتح')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
