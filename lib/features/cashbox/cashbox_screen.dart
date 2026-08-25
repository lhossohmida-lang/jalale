import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass.dart';
import '../../data/repos.dart';
import '../../data/session.dart';
import '../../models/app_user.dart';
import '../../models/cashbox.dart';
import '../../models/customer.dart';
import '../reports/finance.dart';
import '../shell/app_drawer.dart';
import 'cashbox_service.dart';
import 'day_close_dialog.dart';

class CashboxScreen extends ConsumerStatefulWidget {
  const CashboxScreen({super.key});

  @override
  ConsumerState<CashboxScreen> createState() => _CashboxScreenState();
}

class _CashboxScreenState extends ConsumerState<CashboxScreen> {
  CashTxType? _typeFilter;

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(cashboxProvider).value ?? const <CashTx>[];
    final settings = ref.watch(settingsValueProvider);
    final balance = cashBalance(all);

    // اليوم المحاسبي يبدأ من آخر إغلاق لا من منتصف الليل.
    final dayStart = accountingDayStart(settings.lastDayClose, DateTime.now());
    final todayTx = all.where((t) => !t.date.isBefore(dayStart)).toList();
    final todayBalance = cashBalance(todayTx);

    final visible = _typeFilter == null
        ? all
        : all.where((t) => t.type == _typeFilter).toList();

    return SectionScaffold(
      title: tr('الصندوق'),
      actions: [
        IconButton(
          tooltip: tr('إغلاق اليوم'),
          icon: const Icon(Icons.nightlight_outlined),
          onPressed: () => showDayCloseDialog(context, ref, todayBalance),
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddDialog(context),
        icon: const Icon(Icons.add),
        label: Text(tr('حركة')),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
            child: Row(
              children: [
                StatCard(
                  label: tr('رصيد الصندوق'),
                  value: money(balance),
                  color: balance < 0 ? Sem.danger : Sem.success,
                  icon: Icons.savings_outlined,
                ),
                const SizedBox(width: 8),
                StatCard(
                  label: tr('اليوم المحاسبي'),
                  value: money(todayBalance),
                  color: Sem.actor,
                  icon: Icons.today_outlined,
                ),
                const SizedBox(width: 8),
                StatCard(
                  label: tr('بدأ في'),
                  value: dateTimeShort(dayStart),
                  icon: Icons.schedule,
                ),
              ],
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text(tr('الكل')),
                    selected: _typeFilter == null,
                    onSelected: (_) => setState(() => _typeFilter = null),
                  ),
                ),
                for (final t in CashTxType.values)
                  if (all.any((x) => x.type == t))
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: ChoiceChip(
                        label: Text(tr(t.arabicName)),
                        selected: _typeFilter == t,
                        onSelected: (_) => setState(() => _typeFilter = t),
                      ),
                    ),
              ],
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? EmptyState(tr('لا توجد حركات'), icon: Icons.savings_outlined)
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 90),
                    itemCount: visible.length,
                    itemBuilder: (context, i) => _TxRow(tx: visible[i]),
                  ),
          ),
        ],
      ),
    );
  }

  void _showAddDialog(BuildContext context) => showDialog<void>(
        context: context,
        builder: (_) => const _AddTxDialog(),
      );
}

class _TxRow extends StatelessWidget {
  const _TxRow({required this.tx});
  final CashTx tx;

  @override
  Widget build(BuildContext context) {
    final incoming = tx.type.isIncoming;
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Icon(
            incoming ? Icons.south_west : Icons.north_east,
            color: incoming ? Sem.success : Sem.danger,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(tr(tx.type.arabicName),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    if (tx.accountName.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '— ${tx.accountName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Sem.inkSoft),
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  // الملاحظة تبقى عربية دائماً — بيانات مخزَّنة لا تُترجم.
                  tx.note.isEmpty
                      ? dateTimeShort(tx.date)
                      : '${dateTimeShort(tx.date)} • ${tx.note}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
                ),
              ],
            ),
          ),
          SellerBadge(tx.createdByName, compact: true),
          const SizedBox(width: 8),
          Text(
            '${incoming ? '+' : '−'} ${money(tx.amount)}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: incoming ? Sem.success : Sem.danger,
            ),
          ),
        ],
      ),
    );
  }
}

/// يفتح حوار حركة الصندوق (مصروف، سحب أرباح، سحب عامل أو زبون، إيداع يدوي). [incoming] يختار النوع الابتدائي.
///
/// يُصدَّر ليستعمله زرّا «إيداع» و«سحب/مصروف» في شاشة التقارير: حوار واحد
/// في مكان واحد — نسخة ثانية فيه كانت ستفترق قواعدها عن هذه بعد أول تعديل.
Future<void> showCashTxDialog(
  BuildContext context, {
  required bool incoming,
}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _AddTxDialog(incoming: incoming),
    );

class _AddTxDialog extends ConsumerStatefulWidget {
  const _AddTxDialog({this.incoming});
  final bool? incoming;

  @override
  ConsumerState<_AddTxDialog> createState() => _AddTxDialogState();
}

class _AddTxDialogState extends ConsumerState<_AddTxDialog> {
  late CashTxType _type = widget.incoming == null
      ? CashTxType.expense
      : (widget.incoming! ? CashTxType.manualIn : CashTxType.expense);
  final _amount = TextEditingController();
  final _note = TextEditingController();

  ExpenseAccount? _expenseAccount;
  AppUser? _employee;
  Customer? _customer;
  String? _error;
  bool _busy = false;

  /// الأنواع التي تُدخَل يدوياً. البيع ودفعات التقسيط لا تُكتب هنا: تُنشئها
  /// عملياتُها بنفسها، وإدخالها يدوياً يُنشئ حركة بلا فاتورة تقابلها.
  /// الأنواع المعروضة تبعاً للاتّجاه المطلوب — إيداعٌ لا يعرض «مصروف».
  List<CashTxType> get _types => widget.incoming == null
      ? _manualTypes
      : _manualTypes.where((t) => t.isIncoming == widget.incoming).toList();

  static const _manualTypes = [
    CashTxType.expense,
    CashTxType.profitWithdrawal,
    CashTxType.employeeWithdrawal,
    CashTxType.customerWithdrawal,
    CashTxType.supplierPayment,
    CashTxType.manualIn,
    CashTxType.manualOut,
  ];

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('حركة صندوق')),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<CashTxType>(
                initialValue: _type,
                decoration: InputDecoration(labelText: tr('النوع')),
                items: [
                  for (final t in _types)
                    DropdownMenuItem(
                      value: t,
                      child: Row(
                        children: [
                          Icon(
                            t.isIncoming
                                ? Icons.south_west
                                : Icons.north_east,
                            size: 16,
                            color: t.isIncoming ? Sem.success : Sem.danger,
                          ),
                          const SizedBox(width: 6),
                          Text(tr(t.arabicName)),
                        ],
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _type = v ?? _type),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _amount,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: tr('المبلغ'),
                  suffixText: 'دج',
                ),
              ),
              const SizedBox(height: 10),
              _destination(),
              const SizedBox(height: 10),
              TextField(
                controller: _note,
                decoration: InputDecoration(labelText: tr('ملاحظة')),
              ),
              if (_type == CashTxType.profitWithdrawal)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    tr('سحب الأرباح ليس مصروفاً — لا يُنقص فائدة التقارير'),
                    style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(color: Sem.danger)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(tr('إلغاء')),
        ),
        ElevatedButton(
          onPressed: _busy ? null : _save,
          child: Text(tr('حفظ')),
        ),
      ],
    );
  }

  /// 🔒 **وجهة السحب قائمة صريحة لا Autocomplete.**
  ///
  /// النسخة السابقة بـ Autocomplete كانت تُنشئ مستمعاً جديداً عند كل إعادة
  /// بناء، والمستمع الجديد يمسح الاختيار — فتُحفظ سحوبات **بلا حساب مرتبط**
  /// ولا يُعرف لمن ذهبت النقود. القائمة المنسدلة لا يمكن أن تنسى اختيارها.
  Widget _destination() {
    switch (_type) {
      case CashTxType.expense:
        final accounts =
            ref.watch(expenseAccountsProvider).value ?? const <ExpenseAccount>[];
        if (accounts.isEmpty) {
          return Text(
            tr('لا توجد حسابات مصاريف — أضفها في الإعدادات'),
            style: const TextStyle(color: Sem.warning, fontSize: 12),
          );
        }
        return DropdownButtonFormField<ExpenseAccount>(
          initialValue: _expenseAccount,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('حساب المصروف')),
          items: [
            for (final a in accounts)
              DropdownMenuItem(value: a, child: Text(a.name)),
          ],
          onChanged: (v) => setState(() => _expenseAccount = v),
        );

      case CashTxType.employeeWithdrawal:
        final users = ref.watch(storeUsersProvider).value ?? const <AppUser>[];
        return DropdownButtonFormField<AppUser>(
          initialValue: _employee,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('العامل')),
          items: [
            for (final u in users)
              DropdownMenuItem(value: u, child: Text(u.name)),
          ],
          onChanged: (v) => setState(() => _employee = v),
        );

      case CashTxType.customerWithdrawal:
        final customers =
            ref.watch(customersProvider).value ?? const <Customer>[];
        return DropdownButtonFormField<Customer>(
          initialValue: _customer,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('الزبون')),
          items: [
            for (final c in customers)
              DropdownMenuItem(
                value: c,
                child: Text(c.phone.isEmpty ? c.name : '${c.name} — ${c.phone}'),
              ),
          ],
          onChanged: (v) => setState(() => _customer = v),
        );

      default:
        return const SizedBox.shrink();
    }
  }

  Future<void> _save() async {
    final amount = parseNum(_amount.text) ?? 0;
    if (amount <= 0) {
      setState(() => _error = tr('اكتب مبلغاً أكبر من صفر'));
      return;
    }

    String accountId = '';
    String accountName = '';
    switch (_type) {
      case CashTxType.expense:
        if (_expenseAccount == null) {
          setState(() => _error = tr('اختر حساب المصروف'));
          return;
        }
        accountId = _expenseAccount!.id;
        accountName = _expenseAccount!.name;
      case CashTxType.employeeWithdrawal:
        if (_employee == null) {
          setState(() => _error = tr('اختر العامل'));
          return;
        }
        accountId = _employee!.uid;
        accountName = _employee!.name;
      case CashTxType.customerWithdrawal:
        if (_customer == null) {
          setState(() => _error = tr('اختر الزبون'));
          return;
        }
        accountId = _customer!.id;
        accountName = _customer!.name;
      default:
        break;
    }

    setState(() => _busy = true);
    try {
      await ref.read(cashboxServiceProvider).add(
            type: _type,
            amount: amount,
            note: _note.text.trim(),
            accountId: accountId,
            accountName: accountName,
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _busy = false;
        });
      }
    }
  }
}
