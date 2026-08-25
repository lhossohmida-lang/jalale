import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass.dart';
import '../../data/repos.dart';
import '../../data/session.dart';
import '../../models/print_job.dart';
import '../../routes.dart';
import '../printing/label_pdf.dart';
import '../printing/receipt_printer.dart';
import '../shell/app_drawer.dart';

/// طلبات المتجر الإلكتروني — **كاش/COD دائماً**.
/// التقسيط حضوري في المحل فقط: يقتضي معرفة الزبون وتوقيعه على جدول.
class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  String _filter = 'new';

  static const _statuses = <String, String>{
    'new': 'جديد',
    'confirmed': 'مؤكَّد',
    'shipped': 'مُرسَل',
    'done': 'مُسلَّم',
    'cancelled': 'ملغى',
  };

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(publicOrdersProvider).value ?? const <PublicOrder>[];
    final settings = ref.watch(settingsValueProvider);
    final visible =
        _filter.isEmpty ? all : all.where((o) => o.status == _filter).toList();

    return SectionScaffold(
      title: tr('الطلبات'),
      actions: [
        if (settings.storeUrl.isNotEmpty)
          IconButton(
            tooltip: tr('فتح المتجر'),
            icon: const Icon(Icons.open_in_new),
            // `storeUrlFull` يُكمل https تلقائياً — بدونه يُفسَّر العنوان
            // مساراً نسبياً فلا يفتح المتصفّح شيئاً بصمت.
            onPressed: () => launchUrl(
              Uri.parse(settings.storeUrlFull),
              mode: LaunchMode.externalApplication,
            ),
          ),
      ],
      body: Column(
        children: [
          // 🔒 الزرّ **ظاهر دائماً**، حتى بلا عنوان مضبوط.
          //
          // العطب: كان مشروطاً بـ`storeUrl.isNotEmpty` فاختفى تماماً عند من
          // لم يضبط عنوانه بعد — فبدا أن الميزة غير موجودة، ولا شيء يدلّه
          // على أن عليه ضبط العنوان. زرٌّ يشرح ما ينقص أنفع من لا شيء.
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
            child: SizedBox(
              width: double.infinity,
              child: settings.storeUrl.isEmpty
                  ? OutlinedButton.icon(
                      onPressed: () => context.go(Routes.settings),
                      icon: const Icon(Icons.settings_outlined),
                      label: Text(tr('اضبط عنوان المتجر في الإعدادات')),
                    )
                  : ElevatedButton.icon(
                      // `storeUrlFull` يُكمل https تلقائياً — بدونه يُفسَّر
                      // العنوان مساراً نسبياً فلا يفتح المتصفّح شيئاً بصمت.
                      onPressed: () => launchUrl(
                        Uri.parse(settings.storeUrlFull),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.storefront_outlined),
                      label: Text(
                        '${tr('فتح المتجر')} — ${settings.storeDomain}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text(tr('الكل')),
                    selected: _filter.isEmpty,
                    onSelected: (_) => setState(() => _filter = ''),
                  ),
                ),
                for (final e in _statuses.entries)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      label: Text(
                        '${tr(e.value)} '
                        '(${all.where((o) => o.status == e.key).length})',
                      ),
                      selected: _filter == e.key,
                      onSelected: (_) => setState(() => _filter = e.key),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? EmptyState(tr('لا توجد طلبات'),
                    icon: Icons.shopping_bag_outlined)
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 20),
                    itemCount: visible.length,
                    itemBuilder: (context, i) =>
                        _OrderCard(order: visible[i], statuses: _statuses),
                  ),
          ),
        ],
      ),
    );
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.order, required this.statuses});

  final PublicOrder order;
  final Map<String, String> statuses;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final refs = ref.watch(refsProvider);
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: Sem.actor.withValues(alpha: 0.15),
                child: Text('${order.number}',
                    style: const TextStyle(
                        color: Sem.actor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(order.customerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15)),
                    Text(
                      [order.phone, order.wilaya]
                          .where((s) => s.isNotEmpty)
                          .join(' • '),
                      style: const TextStyle(
                          color: Sem.inkSoft, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Text(money2(order.grandTotal),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            order.items.map((i) => '${i.name} × ${i.quantity}').join('، '),
            style: const TextStyle(fontSize: 13),
          ),
          if (order.deliveryFee > 0)
            Text(
              '${tr('التوصيل')} ${money(order.deliveryFee)}',
              style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
            ),
          Text(dateTimeShort(order.createdAt),
              style: const TextStyle(color: Sem.inkSoft, fontSize: 11)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: order.status,
                  isDense: true,
                  decoration: InputDecoration(
                      labelText: tr('الحالة'), isDense: true),
                  items: [
                    for (final e in statuses.entries)
                      DropdownMenuItem(value: e.key, child: Text(tr(e.value))),
                  ],
                  onChanged: refs == null
                      ? null
                      : (v) {
                          if (v == null) return;
                          refs.publicOrders.doc(order.id).set(
                            {'status': v},
                            SetOptions(merge: true),
                          );
                        },
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: tr('طباعة ملصق الشحن'),
                icon: const Icon(Icons.local_printshop_outlined),
                onPressed: () async {
                  final out = await ref
                      .read(receiptPrinterProvider)
                      .printShippingLabel(
                          ShippingLabelData.fromOrder(order));
                  if (!context.mounted || out.ok) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(out.message),
                      backgroundColor: Sem.warning,
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
