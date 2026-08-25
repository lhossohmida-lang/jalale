import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass.dart';
import '../../data/repos.dart';
import '../../models/installment_account.dart';
import '../../routes.dart';

/// تنبيه واحد: شهر تقسيط حلّ أو مضى موعده وما فيه أقلّ من قسطه.
class DueAlert {
  const DueAlert({
    required this.account,
    required this.monthIndex,
    required this.due,
    required this.expected,
    required this.paid,
  });

  final InstallmentAccount account;
  final int monthIndex;
  final DateTime due;
  final double expected;
  final double paid;

  double get missing => expected - paid;
}

/// التنبيهات **محسوبة محلياً من البيانات الموجودة** — لا FCM ولا خادم.
///
/// لماذا؟ لأن FCM يحتاج خادماً يعمل ومفاتيح وصلاحيات وشبكة، مقابل معلومة
/// التطبيق يملكها أصلاً: حسابات التقسيط كلّها في الذاكرة من stream مفتوح.
/// يُعاد الحساب عند كل بناء، وهو رخيص لأن العدد بالعشرات لا بالآلاف.
final dueAlertsProvider = Provider<List<DueAlert>>((ref) {
  final accounts =
      ref.watch(installmentAccountsProvider).value ?? const <InstallmentAccount>[];
  final today = DateTime.now();
  final out = <DueAlert>[];

  for (final acc in accounts) {
    if (acc.isSettled) continue;
    final expected = acc.expectedPerMonth;
    final paid = acc.paidPerMonth;
    for (final i in acc.lateMonths(today)) {
      out.add(DueAlert(
        account: acc,
        monthIndex: i,
        due: acc.dueDates[i],
        expected: expected[i],
        paid: paid[i],
      ));
    }
  }

  // بالأقدم: أكثر شهر تأخّراً هو أوّل ما يجب أن يراه صاحب المحل.
  out.sort((a, b) => a.due.compareTo(b.due));
  return out;
});

class NotificationsButton extends ConsumerWidget {
  const NotificationsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(dueAlertsProvider);
    return IconButton(
      tooltip: tr('الإشعارات'),
      onPressed: () => _show(context, ref),
      icon: alerts.isEmpty
          ? const Icon(Icons.notifications_none)
          : Badge(
              label: Text('${alerts.length}'),
              backgroundColor: Sem.danger,
              child: const Icon(Icons.notifications_active_outlined),
            ),
    );
  }

  void _show(BuildContext context, WidgetRef ref) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(12),
          child: GlassPanel(
            padding: const EdgeInsets.all(14),
            child: SizedBox(
              height: MediaQuery.sizeOf(ctx).height * 0.65,
              child: const _AlertsList(),
            ),
          ),
        ),
      );
}

class _AlertsList extends ConsumerWidget {
  const _AlertsList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(dueAlertsProvider);
    final today = DateTime.now();

    return Column(
      children: [
        Row(
          children: [
            const Icon(Icons.notifications_active_outlined),
            const SizedBox(width: 8),
            Text(
              tr('الإشعارات'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            Text('${alerts.length}',
                style: const TextStyle(
                    color: Sem.danger, fontWeight: FontWeight.bold)),
          ],
        ),
        const Divider(),
        Expanded(
          child: alerts.isEmpty
              ? EmptyState(tr('لا توجد أقساط متأخّرة'),
                  icon: Icons.check_circle_outline)
              : ListView.builder(
                  itemCount: alerts.length,
                  itemBuilder: (context, i) {
                    final a = alerts[i];
                    return GlassCard(
                      margin: const EdgeInsets.only(bottom: 8),
                      borderColor: Sem.danger.withValues(alpha: 0.5),
                      // الضغط يفتح حساب الزبون مباشرة — لا قائمة وسيطة:
                      // من يرى تنبيهاً يريد التصرّف فيه لا تصفّح قائمة.
                      onTap: () {
                        Navigator.of(context).pop();
                        context.go(Routes.installmentAccount(a.account.id));
                      },
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.account.customerName,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15),
                                ),
                                Text(
                                  a.account.itemsLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Sem.inkSoft, fontSize: 12),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${tr('استحقاق')} ${dateShort(a.due)} • '
                                  '${relativeDays(a.due, today)}',
                                  style: const TextStyle(
                                      color: Sem.danger, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                money2(a.missing),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: Sem.danger,
                                ),
                              ),
                              Text(
                                '${tr('الشهر')} ${a.monthIndex + 1}',
                                style: const TextStyle(
                                    color: Sem.inkSoft, fontSize: 11),
                              ),
                            ],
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
