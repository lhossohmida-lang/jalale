import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass.dart';
import '../../data/repos.dart';
import '../../models/installment_account.dart';
import '../shell/app_drawer.dart';
import 'installment_math.dart';
import 'installment_service.dart';
import 'installments_screen.dart' show statusColorOf, statusLabelOf;

/// شاشة حساب تقسيط واحد: **جدول الأشهر كبطاقات** + سجل الدفعات.
class InstallmentAccountScreen extends ConsumerWidget {
  const InstallmentAccountScreen({super.key, required this.accountId});

  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts =
        ref.watch(installmentAccountsProvider).value ?? const <InstallmentAccount>[];
    final account = accounts.where((a) => a.id == accountId).firstOrNull;

    if (account == null) {
      return SectionScaffold(
        title: tr('حساب تقسيط'),
        body: EmptyState(tr('الحساب غير موجود أو حُذف')),
      );
    }

    final today = DateTime.now();

    return SectionScaffold(
      title: account.customerName,
      actions: [
        IconButton(
          tooltip: tr('إضافة شهر'),
          icon: const Icon(Icons.event_repeat),
          onPressed: () => _addMonths(context, ref, account),
        ),
        IconButton(
          tooltip: tr('سحب زبون'),
          icon: const Icon(Icons.output),
          onPressed: () => _withdraw(context, ref, account),
        ),
      ],
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          _summary(context, ref, account),
          const SizedBox(height: 14),
          _sectionTitle(tr('جدول الأشهر')),
          const SizedBox(height: 6),
          _monthsGrid(context, ref, account, today),
          const SizedBox(height: 18),
          _sectionTitle(tr('سجل الدفعات')),
          const SizedBox(height: 6),
          _entriesList(account),
        ],
      ),
    );
  }

  Widget _sectionTitle(String t) =>
      Text(t, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold));

  Widget _summary(
    BuildContext context,
    WidgetRef ref,
    InstallmentAccount account,
  ) =>
      GlassCard(
        opacity: 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(account.customerName,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      if (account.customerPhone.isNotEmpty)
                        Text(account.customerPhone,
                            style: const TextStyle(color: Sem.inkSoft)),
                      if (account.itemsLabel.isNotEmpty)
                        Text(account.itemsLabel,
                            style: const TextStyle(
                                color: Sem.inkSoft, fontSize: 12)),
                    ],
                  ),
                ),
                SellerBadge(account.createdByName),
              ],
            ),
            const Divider(height: 20),
            _kv(tr('السعر كاش'), money2(account.cashTotal)),
            _kv('${tr('النسبة')} (${account.monthCount} ${tr('شهر')})',
                '${money(account.ratePercent)}٪'),
            // 🔒 المجموع مثبَّت لحظة البيع ولا يتغيّر بأي عملية لاحقة.
            _kv(tr('المجموع'), money2(account.total), bold: true),
            _kv(tr('المدفوع مبدئياً'), money2(account.downPayment)),
            if (account.withdrawalsTotal > 0)
              _kv(tr('السحوبات'), money2(account.withdrawalsTotal),
                  color: Sem.danger),
            _kv(tr('المدفوع'), money2(account.paidTotal), color: Sem.success),
            _kv(tr('الباقي'), money2(account.remaining),
                bold: true,
                color: account.isSettled ? Sem.success : Sem.warning),
            _kv(tr('القسط الشهري'), money2(account.monthly), color: Sem.actor),
            const SizedBox(height: 10),
            if (account.isSettled)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Sem.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle, color: Sem.success),
                    const SizedBox(width: 8),
                    Text(tr('اكتمل الحساب'),
                        style: const TextStyle(
                            color: Sem.success, fontWeight: FontWeight.bold)),
                  ],
                ),
              )
            else
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _pay(context, ref, account),
                  icon: const Icon(Icons.payments_outlined),
                  // زرّ الدفع العام: يضع المبلغ في **أقدم شهر غير مكتمل**
                  // والفائض يفيض تلقائياً لما بعده.
                  label: Text(tr('تسجيل دفعة')),
                ),
              ),
          ],
        ),
      );

  Widget _kv(String k, String v, {bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: const TextStyle(color: Sem.inkSoft)),
            Text(
              v,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.w600,
                fontSize: bold ? 17 : 14,
                color: color,
              ),
            ),
          ],
        ),
      );

  Widget _monthsGrid(
    BuildContext context,
    WidgetRef ref,
    InstallmentAccount account,
    DateTime today,
  ) {
    final expected = account.expectedPerMonth;
    final paid = account.paidPerMonth;
    final statuses = account.statuses(today);

    return LayoutBuilder(
      builder: (context, box) {
        final columns = (box.maxWidth / 190).floor().clamp(1, 6);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            childAspectRatio: 1.55,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemCount: account.monthCount,
          itemBuilder: (context, i) {
            final color = statusColorOf(statuses[i]);
            return GlassCard(
              padding: const EdgeInsets.all(10),
              borderColor: color.withValues(alpha: 0.6),
              // الضغط على بطاقة شهر بعينه يدفع فيه مباشرة.
              onTap: statuses[i] == MonthStatus.paid
                  ? null
                  : () => _pay(context, ref, account, startMonth: i),
              onLongPress: () => _removeMonth(context, ref, account, i),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('${tr('الشهر')} ${i + 1}',
                          style:
                              const TextStyle(fontWeight: FontWeight.bold)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          statusLabelOf(statuses[i]),
                          style: TextStyle(
                              color: color,
                              fontSize: 11,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  Text(dateShort(account.dueDates[i]),
                      style:
                          const TextStyle(color: Sem.inkSoft, fontSize: 12)),
                  const Spacer(),
                  // مجموع ما دُفع في هذا الشهر — دفعات الشهر تتجمّع في مربّعه.
                  Text(
                    '${money(paid[i])} / ${money(expected[i])}',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, color: color),
                  ),
                  const SizedBox(height: 3),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: expected[i] <= 0
                          ? 1
                          : (paid[i] / expected[i]).clamp(0.0, 1.0),
                      minHeight: 4,
                      backgroundColor: Sem.ink.withValues(alpha: 0.08),
                      valueColor: AlwaysStoppedAnimation(color),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _entriesList(InstallmentAccount account) {
    if (account.entries.isEmpty) {
      return EmptyState(tr('لا توجد دفعات بعد'),
          icon: Icons.receipt_long_outlined);
    }
    final entries = [...account.entries]
      ..sort((a, b) => b.date.compareTo(a.date));

    return Column(
      children: [
        for (final e in entries)
          GlassCard(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  e.kind == EntryKind.payment
                      ? Icons.arrow_downward
                      : Icons.arrow_upward,
                  color:
                      e.kind == EntryKind.payment ? Sem.success : Sem.danger,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.kind == EntryKind.payment
                            ? tr('دفعة')
                            : tr('سحب زبون'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        // الشهر الذي ذهبت إليه الدفعة — دفعة واحدة قد تمسّ
                        // عدّة أشهر فتُعرض كلّها.
                        e.allocations.isEmpty
                            ? dateTimeShort(e.date)
                            : '${dateTimeShort(e.date)} • '
                                '${tr('الشهر')} '
                                '${e.allocations.map((a) => a.month + 1).join('، ')}',
                        style: const TextStyle(
                            color: Sem.inkSoft, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                SellerBadge(e.createdByName, compact: true),
                const SizedBox(width: 8),
                Text(
                  money(e.amount),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: e.kind == EntryKind.payment
                        ? Sem.success
                        : Sem.danger,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ————— الحوارات —————

  Future<void> _pay(
    BuildContext context,
    WidgetRef ref,
    InstallmentAccount account, {
    int startMonth = 0,
  }) async {
    final suggested = startMonth == 0
        ? account.monthly
        : (account.expectedPerMonth[startMonth] -
            account.paidPerMonth[startMonth]);

    final amount = await _askAmount(
      context,
      title: startMonth == 0
          ? tr('تسجيل دفعة')
          : trf('دفعة في الشهر {0}', [startMonth + 1]),
      // المبلغ المقترح **قابل للتعديل تماماً**: الدفع حرّ، وليس شرطاً أن
      // يدفع الزبون القسط المحدَّد.
      initial: suggested <= 0 ? '' : money(suggested),
      helper: trf('الباقي على الحساب {0}', [money2(account.remaining)]),
    );
    if (amount == null) return;

    final result = await ref.read(installmentServiceProvider).pay(
          account,
          amount: amount,
          startMonth: startMonth,
        );
    if (!context.mounted) return;
    _report(context, result.error,
        okMessage: result.unallocated > 0
            ? trf('سُجّل المبلغ، و{0} فاض عن الباقي فلم يُسجَّل',
                [money2(result.unallocated)])
            : tr('سُجّلت الدفعة'));
  }

  Future<void> _withdraw(
    BuildContext context,
    WidgetRef ref,
    InstallmentAccount account,
  ) async {
    final amount = await _askAmount(
      context,
      title: tr('سحب زبون'),
      initial: '',
      helper: tr('يزيد ما على الزبون ويخرج من الصندوق'),
    );
    if (amount == null) return;
    final result =
        await ref.read(installmentServiceProvider).withdraw(account, amount: amount);
    if (!context.mounted) return;
    _report(context, result.error, okMessage: tr('سُجّل السحب'));
  }

  Future<void> _addMonths(
    BuildContext context,
    WidgetRef ref,
    InstallmentAccount account,
  ) async {
    final count = await _askAmount(
      context,
      title: tr('إضافة شهر'),
      initial: '1',
      helper: tr('لا تتغيّر النسبة ولا المجموع — يُعاد حساب القسط الشهري فقط'),
    );
    if (count == null) return;
    final result = await ref
        .read(installmentServiceProvider)
        .addMonthsTo(account, count.round());
    if (!context.mounted) return;
    _report(context, result.error, okMessage: tr('أُضيفت الأشهر'));
  }

  Future<void> _removeMonth(
    BuildContext context,
    WidgetRef ref,
    InstallmentAccount account,
    int index,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('حذف شهر')),
        content: Text(trf('حذف الشهر {0} من الجدول؟', [index + 1])),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Sem.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('حذف')),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final result = await ref
        .read(installmentServiceProvider)
        .removeMonthFrom(account, index);
    if (!context.mounted) return;
    _report(context, result.error, okMessage: tr('حُذف الشهر'));
  }

  void _report(BuildContext context, String? error,
      {required String okMessage}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error ?? okMessage),
        backgroundColor: error == null ? Sem.success : Sem.danger,
      ),
    );
  }

  Future<double?> _askAmount(
    BuildContext context, {
    required String title,
    required String initial,
    String helper = '',
  }) =>
      showDialog<double>(
        context: context,
        builder: (ctx) => _AmountDialog(
          title: title,
          initial: initial,
          helper: helper,
        ),
      );
}

class _AmountDialog extends StatefulWidget {
  const _AmountDialog({
    required this.title,
    required this.initial,
    required this.helper,
  });

  final String title;
  final String initial;
  final String helper;

  @override
  State<_AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<_AmountDialog> {
  late final _c = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() {
    final v = parseNum(_c.text);
    if (v == null || v <= 0) {
      setState(() => _error = tr('اكتب مبلغاً أكبر من صفر'));
      return;
    }
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: tr('المبلغ'),
            helperText: widget.helper,
            helperMaxLines: 2,
            errorText: _error,
          ),
          onSubmitted: (_) => _submit(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(onPressed: _submit, child: Text(tr('تأكيد'))),
        ],
      );
}
