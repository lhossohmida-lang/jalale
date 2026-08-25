import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../data/repos.dart';
import '../../data/session.dart';
import '../../models/customer.dart';
import '../../models/sale.dart';
import '../installments/installment_math.dart';
import '../printing/receipt_printer.dart';
import 'cart.dart';
import 'sale_service.dart';

/// حوار الدفع: **كاش** كما هو، أو **تقسيط** — وهو الفرق الجوهري في التطبيق.
Future<void> showPaymentDialog(BuildContext context, WidgetRef ref) =>
    showDialog<void>(
      context: context,
      builder: (_) => const _PaymentDialog(),
    );

class _PaymentDialog extends ConsumerStatefulWidget {
  const _PaymentDialog();

  @override
  ConsumerState<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends ConsumerState<_PaymentDialog> {
  PaymentMode _mode = PaymentMode.cash;

  // — حقول التقسيط —
  int? _months;
  final _down = TextEditingController(text: '0');
  DateTime _firstDue = DateTime.now().add(const Duration(days: 30));
  Customer? _customer;
  final _newName = TextEditingController();
  final _newPhone = TextEditingController();
  bool _newCustomer = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _down.dispose();
    _newName.dispose();
    _newPhone.dispose();
    super.dispose();
  }

  double get _downValue => (parseNum(_down.text) ?? 0).clamp(0, double.infinity);

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final settings = ref.watch(settingsValueProvider);
    final rates = settings.installmentRates;

    final cashTotal = cart.total;
    final rate = _months == null ? null : settings.rateFor(_months!);
    final total =
        rate == null ? cashTotal : installmentTotal(cashTotal, rate);
    final monthly = (_months == null || _months == 0)
        ? 0.0
        : (total - _downValue) / _months!;

    return AlertDialog(
      title: Text(tr('الدفع')),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<PaymentMode>(
                segments: [
                  ButtonSegment(
                    value: PaymentMode.cash,
                    label: Text(tr('كاش')),
                    icon: const Icon(Icons.payments_outlined),
                  ),
                  ButtonSegment(
                    value: PaymentMode.installment,
                    label: Text(tr('بالتقسيط')),
                    icon: const Icon(Icons.calendar_month_outlined),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
              const SizedBox(height: 16),
              _row(tr('السعر كاش'), money2(cashTotal), bold: true),

              if (_mode == PaymentMode.installment) ...[
                const Divider(height: 24),
                if (rates.isEmpty)
                  _warning(tr(
                      'جدول نسب التقسيط فارغ — أضف نسبة في الإعدادات أولاً'))
                else ...[
                  Text(tr('عدد الأشهر'),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final r in rates)
                        ChoiceChip(
                          label: Text('${r.months} ← ${money(r.percent)}٪'),
                          selected: _months == r.months,
                          onSelected: (_) =>
                              setState(() => _months = r.months),
                        ),
                    ],
                  ),
                  if (_months != null) ...[
                    const SizedBox(height: 12),
                    // يظهر فوراً بعد اختيار المدّة: كاش، نسبة، سعر بالتقسيط.
                    _row(tr('النسبة'), '${money(rate ?? 0)}٪'),
                    _row(tr('السعر بالتقسيط'), money2(total),
                        bold: true, color: Sem.success),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _down,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: tr('كم دفع مبدئياً'),
                        helperText: tr('يجوز صفر'),
                        suffixText: 'دج',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 10),
                    // 🔒 يخبره التطبيق **كم القسط الشهري** قبل التأكيد.
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Sem.actor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: Sem.actor.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.event_repeat, color: Sem.actor),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              tr('القسط الشهري'),
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold),
                            ),
                          ),
                          Text(
                            money2(monthly < 0 ? 0 : monthly),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Sem.actor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event),
                      title: Text(tr('تاريخ أول تسديد')),
                      subtitle: Text(dateShort(_firstDue)),
                      trailing: const Icon(Icons.edit_calendar_outlined),
                      onTap: _pickDate,
                    ),
                    const Divider(height: 20),
                    _customerPicker(),
                  ],
                ],
              ],

              if (_error != null) ...[
                const SizedBox(height: 12),
                _warning(_error!),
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
        if (_mode == PaymentMode.cash) ...[
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _confirmCash(print: true),
            icon: const Icon(Icons.print_outlined, size: 18),
            label: Text(tr('بيع وطباعة')),
          ),
          ElevatedButton(
            onPressed: _busy ? null : () => _confirmCash(print: false),
            child: Text(tr('بيع')),
          ),
        ] else
          ElevatedButton.icon(
            onPressed: _busy ? null : _confirmInstallment,
            icon: const Icon(Icons.check),
            label: Text(tr('تأكيد التقسيط')),
          ),
      ],
    );
  }

  Widget _row(String label, String value,
          {bool bold = false, Color? color}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(color: Sem.inkSoft)),
            Text(
              value,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                fontSize: bold ? 16 : 14,
                color: color,
              ),
            ),
          ],
        ),
      );

  Widget _warning(String text) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Sem.warning.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Sem.warning.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Icon(Icons.warning_amber_rounded,
                color: Sem.warning, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ],
        ),
      );

  /// اختيار الزبون — **إلزامي في التقسيط**: دين بلا صاحب لا يُحصَّل.
  Widget _customerPicker() {
    final customers = ref.watch(customersProvider).value ?? const <Customer>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(tr('الزبون'),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            TextButton.icon(
              onPressed: () => setState(() => _newCustomer = !_newCustomer),
              icon: Icon(_newCustomer ? Icons.list : Icons.person_add_alt,
                  size: 18),
              label: Text(tr(_newCustomer ? 'اختيار موجود' : 'زبون جديد')),
            ),
          ],
        ),
        if (_newCustomer) ...[
          TextField(
            controller: _newName,
            decoration: InputDecoration(labelText: tr('الاسم')),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _newPhone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: tr('الهاتف')),
          ),
        ] else
          // 🔒 **قائمة صريحة لا Autocomplete.** نسخة Autocomplete كانت تُنشئ
          // مستمعاً جديداً عند كل إعادة بناء يمسح الاختيار — فتُحفظ عمليات
          // بلا حساب مرتبط. القائمة المنسدلة لا يمكن أن تنسى اختيارها.
          DropdownButtonFormField<Customer>(
            initialValue: _customer,
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('اختر الزبون')),
            items: [
              for (final c in customers)
                DropdownMenuItem(
                  value: c,
                  child: Text(
                    c.phone.isEmpty ? c.name : '${c.name} — ${c.phone}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (c) => setState(() => _customer = c),
          ),
      ],
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _firstDue,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
    );
    if (picked != null) setState(() => _firstDue = picked);
  }

  Future<void> _confirmCash({required bool print}) async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;
    setState(() => _busy = true);
    final result = ref.read(saleServiceProvider).sellCash(cart: cart);
    ref.read(cartProvider.notifier).clear();
    if (!mounted) return;
    Navigator.of(context).pop();
    if (print) {
      await ref.read(receiptPrinterProvider).printReceipt(result.sale);
    }
  }

  Future<void> _confirmInstallment() async {
    final cart = ref.read(cartProvider);
    final settings = ref.read(settingsValueProvider);
    if (cart.isEmpty) return;

    final months = _months;
    if (months == null) {
      setState(() => _error = tr('اختر عدد الأشهر'));
      return;
    }
    final rate = settings.rateFor(months);
    if (rate == null) {
      setState(() => _error = tr('هذه المدّة غير موجودة في جدول النسب'));
      return;
    }

    final total = installmentTotal(cart.total, rate);
    if (_downValue > total) {
      setState(() => _error = tr('المدفوع مبدئياً أكبر من السعر بالتقسيط'));
      return;
    }

    String customerId;
    String customerName;
    String customerPhone;
    final service = ref.read(saleServiceProvider);

    if (_newCustomer) {
      final name = _newName.text.trim();
      if (name.isEmpty) {
        setState(() => _error = tr('اكتب اسم الزبون'));
        return;
      }
      customerName = name;
      customerPhone = _newPhone.text.trim();
      customerId = service.createCustomer(name, customerPhone);
    } else {
      final c = _customer;
      if (c == null) {
        setState(() => _error = tr('اختر الزبون — التقسيط يحتاج صاحب حساب'));
        return;
      }
      customerId = c.id;
      customerName = c.name;
      customerPhone = c.phone;
    }

    setState(() => _busy = true);
    final result = service.sellInstallment(
      cart: cart,
      cashTotal: cart.total,
      months: months,
      ratePercent: rate,
      downPayment: _downValue,
      firstDueDate: _firstDue,
      customerId: customerId,
      customerName: customerName,
      customerPhone: customerPhone,
    );
    ref.read(cartProvider.notifier).clear();
    if (!mounted) return;
    Navigator.of(context).pop();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${tr('تم البيع بالتقسيط')} — ${money2(total)}',
        ),
        backgroundColor: Sem.success,
      ),
    );

    // الوصل يطبع: السعر بالتقسيط، المدفوع، القسط الشهري، وأول استحقاق.
    await ref.read(receiptPrinterProvider).printReceipt(
          result.sale,
          installment: InstallmentReceiptInfo(
            total: total,
            downPayment: _downValue,
            monthly: (total - _downValue) / months,
            months: months,
            firstDue: _firstDue,
          ),
        );
  }
}
