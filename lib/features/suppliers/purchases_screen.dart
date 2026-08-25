import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass.dart';
import '../../data/repos.dart';
import '../../models/product.dart';
import '../../models/supplier.dart';
import '../shell/app_drawer.dart';
import 'supplier_service.dart';

/// هامش الربح المقترح على التكلفة الجديدة.
///
/// اقتراحٌ لا إلزام: صاحب المحل يعدّله بيده. وجوده يمنع أشيع خطأ في استلام
/// البضاعة — تحديث التكلفة ونسيان سعر البيع، فيبقى المحل يبيع بهامش سالب.
const suggestedMarginPercent = 30.0;

double suggestSalePrice(double cost) => cost * (1 + suggestedMarginPercent / 100);

class PurchasesScreen extends ConsumerWidget {
  const PurchasesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final purchases = ref.watch(purchasesProvider).value ?? const <Purchase>[];
    final total = purchases.fold<double>(0, (s, p) => s + p.total);

    return SectionScaffold(
      title: tr('المشتريات'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => const _NewPurchaseDialog(),
        ),
        icon: const Icon(Icons.add),
        label: Text(tr('مشترى جديد')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
            child: Row(
              children: [
                StatCard(
                  label: tr('مجموع المشتريات'),
                  value: money(total),
                  icon: Icons.add_shopping_cart_outlined,
                ),
                const SizedBox(width: 8),
                StatCard(
                  label: tr('عدد الفواتير'),
                  value: '${purchases.length}',
                  icon: Icons.receipt_outlined,
                ),
              ],
            ),
          ),
          Expanded(
            child: purchases.isEmpty
                ? EmptyState(tr('لا توجد مشتريات'),
                    icon: Icons.add_shopping_cart_outlined)
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 90),
                    itemCount: purchases.length,
                    itemBuilder: (context, i) {
                      final p = purchases[i];
                      return GlassCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    p.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15),
                                  ),
                                ),
                                Text(money2(p.total),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15)),
                              ],
                            ),
                            Text(
                              '${p.supplierName} • ${dateTimeShort(p.date)}',
                              style: const TextStyle(
                                  color: Sem.inkSoft, fontSize: 12),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Text(
                                  '${tr('المدفوع')} ${money(p.paidNow)}',
                                  style: const TextStyle(
                                      color: Sem.success, fontSize: 12),
                                ),
                                const SizedBox(width: 12),
                                if (p.total - p.paidNow > 0.01)
                                  Text(
                                    '${tr('الباقي')} '
                                    '${money(p.total - p.paidNow)}',
                                    style: const TextStyle(
                                        color: Sem.danger, fontSize: 12),
                                  ),
                                const Spacer(),
                                SellerBadge(p.createdByName, compact: true),
                              ],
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
}

/// سطر قيد التحرير في فاتورة الشراء.
class _Line {
  _Line(this.product)
      : qty = TextEditingController(text: '1'),
        cost = TextEditingController(text: money(product.purchasePrice)),
        sale = TextEditingController(text: money(product.salePrice));

  final Product product;
  final TextEditingController qty;
  final TextEditingController cost;
  final TextEditingController sale;

  double get costValue => parseNum(cost.text) ?? 0;
  double get saleValue => parseNum(sale.text) ?? 0;
  int get qtyValue => parseInt(qty.text) ?? 0;
  double get lineTotal => costValue * qtyValue;

  /// الهامش بالتكلفة الجديدة وسعر البيع المكتوب.
  double get margin => saleValue - costValue;

  void dispose() {
    qty.dispose();
    cost.dispose();
    sale.dispose();
  }
}

class _NewPurchaseDialog extends ConsumerStatefulWidget {
  const _NewPurchaseDialog();

  @override
  ConsumerState<_NewPurchaseDialog> createState() =>
      _NewPurchaseDialogState();
}

class _NewPurchaseDialogState extends ConsumerState<_NewPurchaseDialog> {
  Supplier? _supplier;
  final _lines = <_Line>[];
  final _paid = TextEditingController(text: '0');
  final _note = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
    _paid.dispose();
    _note.dispose();
    super.dispose();
  }

  double get _total => _lines.fold<double>(0, (s, l) => s + l.lineTotal);

  @override
  Widget build(BuildContext context) {
    final suppliers = ref.watch(suppliersProvider).value ?? const <Supplier>[];
    final products = ref.watch(productsProvider).value ?? const <Product>[];

    return AlertDialog(
      title: Text(tr('مشترى جديد')),
      content: SizedBox(
        width: 720,
        height: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<Supplier>(
                    initialValue: _supplier,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: tr('المورّد')),
                    items: [
                      for (final s in suppliers)
                        DropdownMenuItem(
                            value: s,
                            child: Text(s.name,
                                overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (s) => setState(() => _supplier = s),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<Product>(
                    initialValue: null,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: tr('أضف منتجاً')),
                    items: [
                      for (final p in products)
                        DropdownMenuItem(
                            value: p,
                            child: Text(p.name,
                                overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (p) {
                      if (p == null) return;
                      if (_lines.any((l) => l.product.id == p.id)) return;
                      setState(() => _lines.add(_Line(p)));
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _lines.isEmpty
                  ? EmptyState(tr('أضف منتجاً إلى الفاتورة'),
                      icon: Icons.add_shopping_cart_outlined)
                  : ListView.builder(
                      itemCount: _lines.length,
                      itemBuilder: (context, i) => _lineTile(_lines[i], i),
                    ),
            ),
            const Divider(),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _paid,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: tr('المدفوع الآن'),
                      isDense: true,
                      suffixText: 'دج',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _note,
                    decoration: InputDecoration(
                      labelText: tr('ملاحظة'),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(tr('المجموع'),
                        style: const TextStyle(
                            color: Sem.inkSoft, fontSize: 12)),
                    Text(money2(_total),
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 18)),
                  ],
                ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child:
                    Text(_error!, style: const TextStyle(color: Sem.danger)),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                tr('شراء البضاعة ليس مصروفاً — يُسجَّل بنوع مستقلّ ولا '
                    'يُنقص فائدة التقارير.'),
                style: const TextStyle(color: Sem.inkSoft, fontSize: 11),
              ),
            ),
          ],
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

  Widget _lineTile(_Line line, int index) {
    final previous = line.product.purchasePrice;
    final changed = (line.costValue - previous).abs() > 0.01;
    final negative = line.margin < 0;

    return GlassCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      borderColor: negative ? Sem.danger.withValues(alpha: 0.6) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(line.product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => setState(() {
                  _lines.removeAt(index).dispose();
                }),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: line.qty,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: tr('الكمية'), isDense: true),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: line.cost,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: tr('التكلفة الجديدة'),
                    isDense: true,
                    // التكلفة السابقة بجانب الجديدة — الاكتشاف المتأخّر
                    // للهامش السالب هو ما تمنعه هذه المقارنة.
                    helperText: '${tr('السابقة')} ${money(previous)}',
                    helperStyle: TextStyle(
                      color: changed ? Sem.warning : Sem.inkSoft,
                      fontSize: 11,
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: line.sale,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: tr('سعر البيع'),
                    isDense: true,
                    helperText: negative
                        ? tr('هامش سالب!')
                        : '${tr('مقترح')} '
                            '${money(suggestSalePrice(line.costValue))}',
                    helperStyle: TextStyle(
                      color: negative ? Sem.danger : Sem.inkSoft,
                      fontSize: 11,
                    ),
                    suffixIcon: IconButton(
                      tooltip: tr('استعمل المقترح'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.auto_fix_high, size: 16),
                      onPressed: () => setState(() {
                        line.sale.text =
                            money(suggestSalePrice(line.costValue));
                      }),
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final supplier = _supplier;
    if (supplier == null) {
      setState(() => _error = tr('اختر المورّد'));
      return;
    }
    if (_lines.isEmpty) {
      setState(() => _error = tr('أضف منتجاً واحداً على الأقل'));
      return;
    }
    if (_lines.any((l) => l.qtyValue <= 0)) {
      setState(() => _error = tr('كل سطر يحتاج كمية أكبر من صفر'));
      return;
    }
    final paid = parseNum(_paid.text) ?? 0;
    if (paid > _total + 0.01) {
      setState(() => _error = tr('المدفوع أكبر من مجموع الفاتورة'));
      return;
    }

    setState(() => _busy = true);
    try {
      await ref.read(supplierServiceProvider).recordPurchase(
            supplier: supplier,
            paidNow: paid,
            note: _note.text.trim(),
            items: [
              for (final l in _lines)
                PurchaseItem(
                  productId: l.product.id,
                  name: l.product.name,
                  quantity: l.qtyValue,
                  unitCost: l.costValue,
                  previousCost: l.product.purchasePrice,
                  newSalePrice: l.saleValue,
                ),
            ],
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
