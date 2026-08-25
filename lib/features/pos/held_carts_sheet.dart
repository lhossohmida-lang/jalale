import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass.dart';
import '../../data/repos.dart';
import 'cart.dart';
import 'sale_service.dart';

/// السلال المعلّقة: تعليق السلّة الحالية، أو استئناف واحدة محفوظة.
Future<void> showHeldCartsSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(12),
      child: GlassPanel(
        padding: const EdgeInsets.all(14),
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.6,
          child: const _HeldCartsBody(),
        ),
      ),
    ),
  );
}

class _HeldCartsBody extends ConsumerWidget {
  const _HeldCartsBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final held = ref.watch(heldCartsProvider).value ?? const [];
    final cart = ref.watch(cartProvider);
    final products = ref.watch(productsProvider).value ?? const [];
    final service = ref.read(saleServiceProvider);

    return Column(
      children: [
        Row(
          children: [
            Text(
              tr('سلة معلّقة'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            if (!cart.isEmpty)
              ElevatedButton.icon(
                icon: const Icon(Icons.pause, size: 18),
                label: Text(tr('تعليق السلة')),
                onPressed: () {
                  service.holdCart(cart, timeShort(DateTime.now()));
                  ref.read(cartProvider.notifier).clear();
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
        const Divider(),
        Expanded(
          child: held.isEmpty
              ? EmptyState(tr('لا توجد سلال معلّقة'),
                  icon: Icons.pause_circle_outline)
              : ListView.builder(
                  itemCount: held.length,
                  itemBuilder: (context, i) {
                    final h = held[i];
                    return GlassCard(
                      margin: const EdgeInsets.only(bottom: 8),
                      onTap: () {
                        // الاستئناف يُبدّل السلّة الحالية — لذلك يُحذّر
                        // المستخدم إن كانت غير فارغة بدل ابتلاعها بصمت.
                        if (!cart.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content:
                                  Text(tr('فرّغ السلة الحالية أو علّقها أولاً')),
                              backgroundColor: Sem.warning,
                            ),
                          );
                          return;
                        }
                        ref.read(cartProvider.notifier).loadFrom(h, products);
                        service.deleteHeldCart(h.id);
                        Navigator.of(context).pop();
                      },
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  h.items.map((e) => e.name).take(2).join(' + '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  '${dateTimeShort(h.date)} • '
                                  '${h.items.length} ${tr('منتج')}',
                                  style: const TextStyle(
                                      color: Sem.inkSoft, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          Text(money2(h.total),
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold)),
                          IconButton(
                            icon: const Icon(Icons.delete_outline,
                                color: Sem.danger),
                            onPressed: () => service.deleteHeldCart(h.id),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
