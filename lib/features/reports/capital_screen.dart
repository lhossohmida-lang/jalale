import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass.dart';
import '../../data/repos.dart';
import '../shell/app_drawer.dart';
import 'finance.dart';

class CapitalScreen extends ConsumerWidget {
  const CapitalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = buildCapitalReport(
      products: ref.watch(productsProvider).value ?? const [],
      installments: ref.watch(installmentAccountsProvider).value ?? const [],
      suppliers: ref.watch(suppliersProvider).value ?? const [],
      transactions: ref.watch(cashboxProvider).value ?? const [],
    );

    return SectionScaffold(
      title: tr('رأس المال'),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('رأس المال'),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 8),
                _row(
                  tr('المخزون بسعر الشراء'),
                  money2(report.stockCost),
                  bold: true,
                  size: 19,
                ),
                _row(tr('القيمة المنتظرة بسعر البيع'),
                    money2(report.stockValue)),
                _row(
                  tr('الربح المنتظر'),
                  money2(report.expectedProfit),
                  color: report.expectedProfit >= 0 ? Sem.success : Sem.danger,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('الديون'),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 8),
                _row(
                  tr('ما يدين به الناس لنا'),
                  money2(report.owedToUs),
                  color: Sem.success,
                ),
                Text(
                  tr('المتبقّي من حسابات التقسيط'),
                  style: const TextStyle(color: Sem.inkSoft, fontSize: 11),
                ),
                const SizedBox(height: 6),
                _row(
                  tr('ما ندين به للموردين'),
                  money2(report.owedByUs),
                  color: Sem.danger,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          GlassCard(
            borderColor: Sem.actor.withValues(alpha: 0.45),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.volunteer_activism_outlined,
                        color: Sem.actor),
                    const SizedBox(width: 8),
                    Text(tr('الزكاة'),
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15)),
                  ],
                ),
                const SizedBox(height: 10),
                _row(tr('المخزون بسعر البيع'), money2(report.stockValue)),
                _row('+ ${tr('ما يدين به الناس لنا')}',
                    money2(report.owedToUs)),
                _row('− ${tr('ما ندين به للموردين')}',
                    money2(report.owedByUs)),
                const Divider(),
                _row(tr('وعاء الزكاة'), money2(report.zakatBase), bold: true),
                _row(
                  '${tr('الزكاة المستحقّة')} (2.5٪)',
                  money2(report.zakatDue),
                  bold: true,
                  size: 20,
                  color: Sem.actor,
                ),
                const SizedBox(height: 12),

                // 🔒 نقد الصندوق **خارج الوعاء** — قرار صاحب المحل صراحةً.
                // يُعرض هنا مع ملاحظته حتى لا يظنّ أحدٌ أنه نُسي سهواً
                // فـ«يُصلحه» فيغيّر مبلغ الزكاة الذي يُخرجه المحل.
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Sem.inkSoft.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline,
                          size: 18, color: Sem.inkSoft),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr('نقد الصندوق خارج وعاء الزكاة'),
                          style: const TextStyle(
                              color: Sem.inkSoft, fontSize: 12),
                        ),
                      ),
                      Text(
                        money2(report.cash),
                        style: const TextStyle(
                            color: Sem.inkSoft, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    String label,
    String value, {
    Color? color,
    bool bold = false,
    double size = 15,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(label,
                  style: const TextStyle(color: Sem.inkSoft)),
            ),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: size,
                fontWeight: bold ? FontWeight.bold : FontWeight.w600,
              ),
            ),
          ],
        ),
      );
}
