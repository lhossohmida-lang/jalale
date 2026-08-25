import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass.dart';
import '../../data/session.dart';
import '../../models/store_settings.dart';
import '../installments/installment_math.dart';
import 'settings_service.dart';

/// جدول نسب التقسيط: بطاقات `{عدد الأشهر ← نسبة٪}` يضيفها صاحب المحل ويحذفها
/// ويعدّلها بحرّية.
///
/// بلا بند واحد على الأقل **لا يمكن البيع بالتقسيط إطلاقاً** — ولذلك تعرض
/// الشاشة تحذيراً صريحاً حين تكون فارغة بدل أن يكتشف البائع ذلك أمام زبون.
class InstallmentRatesPage extends ConsumerWidget {
  const InstallmentRatesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rates = ref.watch(settingsValueProvider).installmentRates;
    final sorted = [...rates]..sort((a, b) => a.months.compareTo(b.months));

    return Scaffold(
      appBar: AppBar(title: Text(tr('جدول نسب التقسيط'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref, sorted, null),
        icon: const Icon(Icons.add),
        label: Text(tr('نسبة جديدة')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
        children: [
          if (sorted.isEmpty)
            GlassCard(
              borderColor: Sem.warning.withValues(alpha: 0.6),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: Sem.warning),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tr('الجدول فارغ — البيع بالتقسيط معطّل حتى تُضاف نسبة.'),
                      style: const TextStyle(color: Sem.warning),
                    ),
                  ),
                ],
              ),
            ),
          for (final r in sorted)
            GlassCard(
              margin: const EdgeInsets.only(bottom: 8),
              onTap: () => _edit(context, ref, sorted, r),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: Sem.actor.withValues(alpha: 0.15),
                    child: Text(
                      '${r.months}',
                      style: const TextStyle(
                          color: Sem.actor, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          trf('{0} أشهر', [r.months]),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Text(
                          // مثال ملموس: النسبة وحدها مجرّدة، والمثال يجعل
                          // صاحب المحل يرى أثرها فوراً.
                          trf('10000 كاش ← {0} بالتقسيط', [
                            money(installmentTotal(10000, r.percent)),
                          ]),
                          style: const TextStyle(
                              color: Sem.inkSoft, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${money(r.percent)}٪',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Sem.danger),
                    onPressed: () => _save(
                      ref,
                      sorted.where((x) => x.months != r.months).toList(),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _save(WidgetRef ref, List<InstallmentRate> rates) => ref
      .read(settingsServiceProvider)
      .patch({'installmentRates': rates.map((r) => r.toMap()).toList()});

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    List<InstallmentRate> current,
    InstallmentRate? editing,
  ) async {
    final months =
        TextEditingController(text: editing == null ? '' : '${editing.months}');
    final percent = TextEditingController(
        text: editing == null ? '' : money(editing.percent));

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(editing == null ? 'نسبة جديدة' : 'تعديل النسبة')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: months,
              autofocus: true,
              keyboardType: TextInputType.number,
              enabled: editing == null,
              decoration: InputDecoration(labelText: tr('عدد الأشهر')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: percent,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: tr('النسبة'),
                suffixText: '٪',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('حفظ')),
          ),
        ],
      ),
    );

    final m = parseInt(months.text) ?? 0;
    final p = parseNum(percent.text) ?? 0;
    months.dispose();
    percent.dispose();
    if (ok != true || m <= 0 || p < 0) return;

    // عدد الأشهر مفتاح فريد: بندان بنفس المدّة يجعلان `rateFor` تُرجع أوّلهما
    // بلا تفسير، فيبيع البائع بنسبة لا يعرف من أين جاءت.
    final next = [
      ...current.where((x) => x.months != m),
      InstallmentRate(m, p),
    ]..sort((a, b) => a.months.compareTo(b.months));
    _save(ref, next);
  }
}
