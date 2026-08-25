import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass.dart';
import '../../data/repos.dart';
import '../../models/supplier.dart';
import '../../routes.dart';
import '../shell/app_drawer.dart';
import 'supplier_service.dart';

class SuppliersScreen extends ConsumerStatefulWidget {
  const SuppliersScreen({super.key});

  @override
  ConsumerState<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends ConsumerState<SuppliersScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(suppliersProvider).value ?? const <Supplier>[];
    final q = _query.trim().toLowerCase();
    final visible = all
        .where((s) =>
            q.isEmpty ||
            s.name.toLowerCase().contains(q) ||
            s.phone.contains(q))
        .toList();

    final owed = all.fold<double>(0, (s, x) => s + x.balance);

    return SectionScaffold(
      title: tr('الموردون'),
      actions: [
        IconButton(
          tooltip: tr('استيراد موردين'),
          icon: const Icon(Icons.upload_file_outlined),
          // باب استيراد ظاهر في شاشته — لا مدخل وحيد مدفون في المخزون.
          onPressed: () => context.go('${Routes.import}?kind=suppliers'),
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add),
        label: Text(tr('مورّد جديد')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
            child: Row(
              children: [
                StatCard(
                  label: tr('ما ندين به'),
                  value: money(owed),
                  color: owed > 0 ? Sem.danger : Sem.success,
                  icon: Icons.local_shipping_outlined,
                ),
                const SizedBox(width: 8),
                StatCard(
                  label: tr('عدد الموردين'),
                  value: '${all.length}',
                  icon: Icons.people_outline,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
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
                ? EmptyState(tr('لا يوجد موردون'),
                    icon: Icons.local_shipping_outlined)
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 90),
                    itemCount: visible.length,
                    itemBuilder: (context, i) {
                      final s = visible[i];
                      return GlassCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        onTap: () => _detail(context, s.id),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    s.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.edit_outlined,
                                      size: 18),
                                  onPressed: () => _edit(context, s),
                                ),
                              ],
                            ),
                            if (s.phone.isNotEmpty)
                              Text(s.phone,
                                  style: const TextStyle(
                                      color: Sem.inkSoft, fontSize: 12)),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                _fig(tr('المشتريات'), money(s.purchased),
                                    Sem.ink),
                                _fig(tr('المدفوع'), money(s.paid), Sem.success),
                                _fig(
                                  tr('الباقي'),
                                  money(s.balance),
                                  s.balance > 0.01 ? Sem.danger : Sem.success,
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
      ),
    );
  }

  Widget _fig(String label, String value, Color color) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(color: Sem.inkSoft, fontSize: 11)),
            Text(value,
                style: TextStyle(
                    color: color, fontWeight: FontWeight.bold, fontSize: 15)),
          ],
        ),
      );

  void _edit(BuildContext context, Supplier? s) => showDialog<void>(
        context: context,
        builder: (_) => _SupplierEditor(supplier: s),
      );

  void _detail(BuildContext context, String id) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(12),
          child: GlassPanel(
            padding: const EdgeInsets.all(14),
            child: SizedBox(
              height: MediaQuery.sizeOf(ctx).height * 0.7,
              child: _SupplierDetail(supplierId: id),
            ),
          ),
        ),
      );
}

class _SupplierDetail extends ConsumerWidget {
  const _SupplierDetail({required this.supplierId});
  final String supplierId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(suppliersProvider).value ?? const <Supplier>[];
    final s = all.where((x) => x.id == supplierId).firstOrNull;
    if (s == null) return EmptyState(tr('المورّد غير موجود'));

    final entries = [...s.entries]..sort((a, b) => b.date.compareTo(a.date));

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.name,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.bold)),
                  Text(
                    '${tr('الباقي')} ${money2(s.balance)}',
                    style: TextStyle(
                      color: s.balance > 0.01 ? Sem.danger : Sem.success,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            ElevatedButton.icon(
              onPressed: s.balance <= 0.01 ? null : () => _pay(context, ref, s),
              icon: const Icon(Icons.payments_outlined, size: 18),
              label: Text(tr('دفعة')),
            ),
          ],
        ),
        const Divider(),
        Expanded(
          child: entries.isEmpty
              ? EmptyState(tr('لا توجد حركات'))
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, i) {
                    final e = entries[i];
                    return GlassCard(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          Icon(
                            e.isPayment
                                ? Icons.arrow_downward
                                : Icons.arrow_upward,
                            size: 18,
                            color: e.isPayment ? Sem.success : Sem.danger,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  e.isPayment ? tr('دفعة') : tr('مشترى'),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  e.note.isEmpty
                                      ? dateTimeShort(e.date)
                                      : '${dateTimeShort(e.date)} • ${e.note}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Sem.inkSoft, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          SellerBadge(e.createdByName, compact: true),
                          const SizedBox(width: 8),
                          Text(money(e.amount),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color:
                                    e.isPayment ? Sem.success : Sem.danger,
                              )),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _pay(
      BuildContext context, WidgetRef ref, Supplier s) async {
    final controller = TextEditingController(text: money(s.balance));
    final value = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('دفعة مورّد')),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: tr('المبلغ'),
            suffixText: 'دج',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(parseNum(controller.text)),
            child: Text(tr('تأكيد')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || value <= 0) return;
    await ref.read(supplierServiceProvider).paySupplier(s, value);
  }
}

class _SupplierEditor extends ConsumerStatefulWidget {
  const _SupplierEditor({this.supplier});
  final Supplier? supplier;

  @override
  ConsumerState<_SupplierEditor> createState() => _SupplierEditorState();
}

class _SupplierEditorState extends ConsumerState<_SupplierEditor> {
  late final _name = TextEditingController(text: widget.supplier?.name ?? '');
  late final _phone = TextEditingController(text: widget.supplier?.phone ?? '');
  late final _address =
      TextEditingController(text: widget.supplier?.address ?? '');
  late final _note = TextEditingController(text: widget.supplier?.note ?? '');
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _address, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr(widget.supplier == null ? 'مورّد جديد' : 'تعديل مورّد')),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                decoration: InputDecoration(labelText: tr('الاسم')),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: tr('الهاتف')),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _address,
                decoration: InputDecoration(labelText: tr('العنوان')),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _note,
                decoration: InputDecoration(labelText: tr('ملاحظة')),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: Sem.danger)),
              ],
            ],
          ),
        ),
        actions: [
          if (widget.supplier != null)
            TextButton.icon(
              onPressed: _busy ? null : _delete,
              icon: const Icon(Icons.delete_outline, color: Sem.danger),
              label: Text(tr('حذف'),
                  style: const TextStyle(color: Sem.danger)),
            ),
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

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = tr('اكتب اسم المورّد'));
      return;
    }
    setState(() => _busy = true);
    try {
      final base = widget.supplier ??
          Supplier(id: '', name: name, createdAt: DateTime.now());
      await ref.read(supplierServiceProvider).saveSupplier(
            base.copyWith(
              name: name,
              phone: _phone.text.trim(),
              address: _address.text.trim(),
              note: _note.text.trim(),
            ),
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

  Future<void> _delete() async {
    final s = widget.supplier;
    if (s == null) return;
    // مورّد عليه رصيد لا يُحذف: حذفه يُخفي ديناً حقيقياً من وعاء الزكاة.
    if (s.balance.abs() > 0.01) {
      setState(() => _error = tr('لا يُحذف مورّد له رصيد — سدّده أولاً'));
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(supplierServiceProvider).deleteSupplier(s.id);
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
