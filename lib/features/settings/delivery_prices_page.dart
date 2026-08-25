import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass.dart';
import '../../data/session.dart';
import '../../models/store_settings.dart';
import 'settings_service.dart';

/// أسعار التوصيل للولايات الـ58: سعر موحّد + استثناءات لكل ولاية.
///
/// 🔒 **صفر = توصيل مجاني، لا «غير مضبوط».**
///
/// التمييز جوهري: لو عُومل الصفر كـ«غير مضبوط» لسقط على السعر الموحّد، فلا
/// يستطيع المحل أبداً أن يعلن توصيلاً مجانياً لولاية بعينها. ولذلك تُميَّز
/// الولاية المضبوطة بوجود مفتاحها في الخريطة لا بقيمته — يحرسه اختبار.
class DeliveryPricesPage extends ConsumerStatefulWidget {
  const DeliveryPricesPage({super.key});

  @override
  ConsumerState<DeliveryPricesPage> createState() =>
      _DeliveryPricesPageState();
}

class _DeliveryPricesPageState extends ConsumerState<DeliveryPricesPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsValueProvider);
    final q = _query.trim();
    final visible = q.isEmpty
        ? algerianWilayas
        : algerianWilayas.where((w) => w.contains(q)).toList();

    return Scaffold(
      appBar: AppBar(title: Text(tr('أسعار التوصيل'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: GlassCard(
              child: Row(
                children: [
                  const Icon(Icons.local_shipping_outlined),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('السعر الموحّد'),
                            style: const TextStyle(
                                fontWeight: FontWeight.bold)),
                        Text(
                          tr('يُطبَّق على كل ولاية بلا استثناء خاص'),
                          style: const TextStyle(
                              color: Sem.inkSoft, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => _editDefault(s),
                    child: Text(
                      money2(s.deliveryDefault),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(
              decoration: InputDecoration(
                hintText: tr('بحث عن ولاية'),
                prefixIcon: const Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
              itemCount: visible.length,
              itemBuilder: (context, i) {
                final w = visible[i];
                final number = algerianWilayas.indexOf(w) + 1;
                final hasOverride = s.deliveryByWilaya.containsKey(w);
                final price = s.deliveryFor(w);
                final free = hasOverride && price <= 0.001;

                return GlassCard(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 8),
                  borderColor: hasOverride
                      ? Sem.actor.withValues(alpha: 0.45)
                      : null,
                  onTap: () => _editWilaya(s, w),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 30,
                        child: Text('$number',
                            style: const TextStyle(
                                color: Sem.inkSoft, fontSize: 12)),
                      ),
                      Expanded(child: Text(w)),
                      if (free)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Sem.success.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            tr('توصيل مجاني'),
                            style: const TextStyle(
                                color: Sem.success,
                                fontSize: 12,
                                fontWeight: FontWeight.bold),
                          ),
                        )
                      else
                        Text(
                          money(price),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: hasOverride ? Sem.actor : Sem.inkSoft,
                          ),
                        ),
                      if (hasOverride)
                        IconButton(
                          tooltip: tr('عُد إلى الموحّد'),
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.undo, size: 16),
                          onPressed: () {
                            final next = {...s.deliveryByWilaya}..remove(w);
                            _save(next);
                          },
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _save(Map<String, double> map) =>
      ref.read(settingsServiceProvider).patch({'deliveryByWilaya': map});

  Future<void> _editDefault(StoreSettings s) async {
    final value = await _ask(tr('السعر الموحّد'), s.deliveryDefault);
    if (value == null) return;
    await ref
        .read(settingsServiceProvider)
        .patch({'deliveryDefault': value});
  }

  Future<void> _editWilaya(StoreSettings s, String wilaya) async {
    final value = await _ask(wilaya, s.deliveryFor(wilaya));
    if (value == null) return;
    // الضبط يضع المفتاح ولو كانت القيمة صفراً — وهذا بالضبط ما يجعل
    // «مجاني» ممكناً ومميَّزاً عن «غير مضبوط».
    _save({...s.deliveryByWilaya, wilaya: value});
  }

  Future<double?> _ask(String title, double current) async {
    final controller = TextEditingController(text: money(current));
    final value = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            suffixText: 'دج',
            helperText: tr('صفر = توصيل مجاني'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.of(ctx).pop(parseNum(controller.text) ?? 0),
            child: Text(tr('حفظ')),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }
}
