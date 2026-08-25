import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import 'cashbox_service.dart';

Future<void> showDayCloseDialog(
  BuildContext context,
  WidgetRef ref,
  double todayBalance,
) =>
    showDialog<void>(
      context: context,
      builder: (_) => _DayCloseDialog(todayBalance: todayBalance),
    );

/// حوار إغلاق اليوم بحقلين **مترابطين**: «كم سحبت» ⇄ «كم تركت».
///
/// كلٌّ يحسب الآخر تلقائياً لأن صاحب المحل يفكّر بالطريقتين حسب اليوم: مرّة
/// «آخذ 20 ألفاً» ومرّة «أترك 5 آلاف صرفاً للغد». إجباره على حساب الطرح ذهنياً
/// كل ليلة مصدرُ أخطاء ليس لها داعٍ.
class _DayCloseDialog extends ConsumerStatefulWidget {
  const _DayCloseDialog({required this.todayBalance});
  final double todayBalance;

  @override
  ConsumerState<_DayCloseDialog> createState() => _DayCloseDialogState();
}

class _DayCloseDialogState extends ConsumerState<_DayCloseDialog> {
  late final _withdrawn = TextEditingController(text: money(_clamped));
  late final _left = TextEditingController(text: '0');
  final _note = TextEditingController();

  /// حارس ضدّ الحلقة اللانهائية: تعديل حقل يكتب في الآخر، والكتابة تُطلق
  /// `onChanged` الآخر فيكتب في الأول… بلا هذا العلم يتجمّد الحوار.
  bool _syncing = false;
  bool _busy = false;

  double get _clamped => widget.todayBalance < 0 ? 0 : widget.todayBalance;

  @override
  void dispose() {
    _withdrawn.dispose();
    _left.dispose();
    _note.dispose();
    super.dispose();
  }

  void _onWithdrawnChanged(String v) {
    if (_syncing) return;
    _syncing = true;
    final w = (parseNum(v) ?? 0).clamp(0.0, _clamped);
    _left.text = money(_clamped - w);
    _syncing = false;
    setState(() {});
  }

  void _onLeftChanged(String v) {
    if (_syncing) return;
    _syncing = true;
    final l = (parseNum(v) ?? 0).clamp(0.0, _clamped);
    _withdrawn.text = money(_clamped - l);
    _syncing = false;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final withdrawn = (parseNum(_withdrawn.text) ?? 0).clamp(0.0, _clamped);

    return AlertDialog(
      title: Text(tr('إغلاق اليوم')),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Sem.actor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(tr('رصيد اليوم المحاسبي')),
                  Text(
                    money2(widget.todayBalance),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 17),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _withdrawn,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: tr('كم سحبت'),
                suffixText: 'دج',
              ),
              onChanged: _onWithdrawnChanged,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _left,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: tr('كم تركت'),
                suffixText: 'دج',
              ),
              onChanged: _onLeftChanged,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _note,
              decoration: InputDecoration(labelText: tr('ملاحظة')),
            ),
            const SizedBox(height: 12),
            Text(
              // شرح صريح لأن المبلغ يظهر في الصندوق بنوع «سحب أرباح».
              withdrawn > 0
                  ? trf(
                      'يُسجَّل {0} سحبَ أرباحٍ — لا يُنقص فائدة التقارير، '
                      'ويبدأ يوم محاسبي جديد الآن.',
                      [money2(withdrawn)],
                    )
                  : tr('لن يُسحب شيء — يبدأ يوم محاسبي جديد الآن فقط.'),
              style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(tr('إلغاء')),
        ),
        ElevatedButton.icon(
          onPressed: _busy ? null : () => _close(withdrawn),
          icon: const Icon(Icons.nightlight_round, size: 18),
          label: Text(tr('إغلاق اليوم')),
        ),
      ],
    );
  }

  Future<void> _close(double withdrawn) async {
    setState(() => _busy = true);
    try {
      await ref.read(cashboxServiceProvider).closeDay(
            withdrawn: withdrawn,
            note: _note.text.trim(),
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Sem.danger),
      );
    }
  }
}
