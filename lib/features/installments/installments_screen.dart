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
import '../shell/app_drawer.dart';
import 'installment_math.dart';

enum AccountFilter { active, late, settled, all }

/// قائمة حسابات التقسيط.
class InstallmentsScreen extends ConsumerStatefulWidget {
  const InstallmentsScreen({super.key});

  @override
  ConsumerState<InstallmentsScreen> createState() =>
      _InstallmentsScreenState();
}

class _InstallmentsScreenState extends ConsumerState<InstallmentsScreen> {
  final _search = TextEditingController();
  String _query = '';
  AccountFilter _filter = AccountFilter.active;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all =
        ref.watch(installmentAccountsProvider).value ?? const <InstallmentAccount>[];
    final today = DateTime.now();

    final lateCount =
        all.where((a) => !a.isSettled && a.lateMonths(today).isNotEmpty).length;
    final activeCount = all.where((a) => !a.isSettled).length;
    final owed = all
        .where((a) => !a.isSettled)
        .fold<double>(0, (s, a) => s + a.remaining);

    final visible = _apply(all, today);

    return SectionScaffold(
      title: tr('حسابات الزبائن'),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
            child: Row(
              children: [
                StatCard(
                  label: tr('متأخّر'),
                  value: '$lateCount',
                  color: Sem.danger,
                  icon: Icons.event_busy_outlined,
                  selected: _filter == AccountFilter.late,
                  onTap: () => setState(() => _filter = AccountFilter.late),
                ),
                const SizedBox(width: 8),
                StatCard(
                  label: tr('حسابات قائمة'),
                  value: '$activeCount',
                  icon: Icons.calendar_month_outlined,
                  selected: _filter == AccountFilter.active,
                  onTap: () => setState(() => _filter = AccountFilter.active),
                ),
                const SizedBox(width: 8),
                StatCard(
                  label: tr('مجموع الباقي'),
                  value: money(owed),
                  color: Sem.warning,
                  icon: Icons.account_balance_wallet_outlined,
                ),
                const SizedBox(width: 8),
                StatCard(
                  label: tr('مسدَّد'),
                  value: '${all.length - activeCount}',
                  color: Sem.success,
                  icon: Icons.check_circle_outline,
                  selected: _filter == AccountFilter.settled,
                  onTap: () => setState(() => _filter = AccountFilter.settled),
                ),
                const SizedBox(width: 8),
                StatCard(
                  label: tr('الكل'),
                  value: '${all.length}',
                  icon: Icons.list_alt,
                  selected: _filter == AccountFilter.all,
                  onTap: () => setState(() => _filter = AccountFilter.all),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                hintText: tr('بحث بالاسم أو الهاتف'),
                prefixIcon: const Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? EmptyState(tr('لا توجد حسابات مطابقة'),
                    icon: Icons.calendar_month_outlined)
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 20),
                    itemCount: visible.length,
                    itemBuilder: (context, i) =>
                        _AccountCard(account: visible[i], today: today),
                  ),
          ),
        ],
      ),
    );
  }

  List<InstallmentAccount> _apply(
      List<InstallmentAccount> all, DateTime today) {
    final q = _query.trim().toLowerCase();
    return all.where((a) {
      switch (_filter) {
        case AccountFilter.active:
          if (a.isSettled) return false;
        case AccountFilter.late:
          if (a.isSettled || a.lateMonths(today).isEmpty) return false;
        case AccountFilter.settled:
          if (!a.isSettled) return false;
        case AccountFilter.all:
          break;
      }
      if (q.isEmpty) return true;
      return a.customerName.toLowerCase().contains(q) ||
          a.customerPhone.contains(q) ||
          a.itemsLabel.toLowerCase().contains(q);
    }).toList();
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.account, required this.today});

  final InstallmentAccount account;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final lateMonths = account.lateMonths(today);
    final isLate = lateMonths.isNotEmpty;
    final settled = account.isSettled;

    // حالة الشهر الحالي في بطاقة الحساب: صاحب المحل يريد أن يعرف من قائمة
    // واحدة من عليه شيء الآن، بلا فتح كل حساب.
    final statusColor = settled
        ? Sem.success
        : isLate
            ? Sem.danger
            : Sem.neutral;
    final statusText = settled
        ? tr('اكتمل الحساب')
        : isLate
            ? trf('متأخّر {0} شهر', [lateMonths.length])
            : tr('منتظم');

    return GlassCard(
      margin: const EdgeInsets.only(bottom: 8),
      borderColor: isLate ? Sem.danger.withValues(alpha: 0.55) : null,
      onTap: () => context.go(Routes.installmentAccount(account.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  account.customerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                      color: statusColor,
                      fontSize: 12,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          if (account.itemsLabel.isNotEmpty)
            Text(
              account.itemsLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              _fig(tr('المجموع'), money(account.total), Sem.ink),
              _fig(tr('المدفوع'), money(account.paidTotal), Sem.success),
              _fig(
                tr('الباقي'),
                money(account.remaining),
                account.remaining > 0 ? Sem.warning : Sem.success,
              ),
              _fig(tr('القسط الشهري'), money(account.monthly), Sem.actor),
            ],
          ),
          const SizedBox(height: 8),
          // شريط تقدّم: نسبة المدفوع من المجموع + السحوبات.
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: account.total + account.withdrawalsTotal <= 0
                  ? 0
                  : (account.paidTotal /
                          (account.total + account.withdrawalsTotal))
                      .clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: Sem.ink.withValues(alpha: 0.08),
              valueColor: AlwaysStoppedAnimation(
                settled ? Sem.success : Sem.actor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fig(String label, String value, Color color) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(color: Sem.inkSoft, fontSize: 11)),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: color, fontWeight: FontWeight.bold, fontSize: 14),
            ),
          ],
        ),
      );
}

/// لون حالة الشهر — مشترك بين بطاقات الجدول والأسطورة.
Color statusColorOf(MonthStatus s) => switch (s) {
      MonthStatus.paid => Sem.success,
      MonthStatus.partial => Sem.warning,
      MonthStatus.late => Sem.danger,
      MonthStatus.upcoming => Sem.neutral,
    };

String statusLabelOf(MonthStatus s) => switch (s) {
      MonthStatus.paid => tr('مسدَّد'),
      MonthStatus.partial => tr('جزئي'),
      MonthStatus.late => tr('متأخّر'),
      MonthStatus.upcoming => tr('قادم'),
    };
