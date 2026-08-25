import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/widgets/glass.dart';
import '../../data/session.dart';
import '../../models/department.dart';
import '../inventory/product_service.dart';
import 'settings_service.dart';

/// إدارة **الأقسام والأصناف**.
///
/// القسم هو المستوى الأعلى (الأدوات المنزلية، الهواتف)، وتحته أصناف
/// (ثلاجات، غسّالات). التطبيق يخدم محلات مختلفة، والمحل الواحد قد يجمع
/// تجارتين تحت سقف واحد.
class DepartmentsPage extends ConsumerWidget {
  const DepartmentsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsValueProvider);
    final departments = settings.departments;

    Future<void> save(List<Department> next) =>
        ref.read(settingsServiceProvider).save(
              settings.copyWith(departments: next),
            );

    return Scaffold(
      appBar: AppBar(title: Text(tr('الأقسام والأصناف'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editDepartment(context, ref, departments, null, save),
        icon: const Icon(Icons.add),
        label: Text(tr('قسم جديد')),
      ),
      body: departments.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: EmptyState(
                tr('لا أقسام بعد.\nأضف قسماً مثل «الأدوات المنزلية» أو '
                    '«الهواتف»، ثم ضع أصنافه داخله.'),
                icon: Icons.category_outlined,
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              children: [
                for (final d in departments)
                  GlassCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _thumb(d.imageUrl),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(d.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16)),
                                  Text(
                                    '${d.categories.length} ${tr('صنف')}',
                                    style: const TextStyle(
                                        color: Sem.inkSoft, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () => _editDepartment(
                                  context, ref, departments, d, save),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline,
                                  color: Sem.danger, size: 18),
                              onPressed: () => _confirmDelete(
                                  context, d, departments, save),
                            ),
                          ],
                        ),
                        const Divider(),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final c in d.categories)
                              Chip(
                                label: Text(c),
                                onDeleted: () => save([
                                  for (final x in departments)
                                    if (x.id == d.id)
                                      x.copyWith(
                                        categories: [...x.categories]
                                          ..remove(c),
                                      )
                                    else
                                      x,
                                ]),
                              ),
                            ActionChip(
                              avatar: const Icon(Icons.add, size: 16),
                              label: Text(tr('صنف')),
                              onPressed: () async {
                                final name =
                                    await _askText(context, tr('صنف جديد'));
                                if (name == null || name.isEmpty) return;
                                if (d.categories.contains(name)) return;
                                await save([
                                  for (final x in departments)
                                    if (x.id == d.id)
                                      x.copyWith(
                                          categories: [...x.categories, name])
                                    else
                                      x,
                                ]);
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _thumb(String url) => ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 52,
          height: 52,
          child: url.isEmpty
              ? Container(
                  color: Sem.inkSoft.withValues(alpha: 0.12),
                  child: const Icon(Icons.category_outlined,
                      color: Sem.inkSoft),
                )
              : Image.network(
                  url,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      const Icon(Icons.broken_image_outlined),
                ),
        ),
      );

  Future<void> _confirmDelete(
    BuildContext context,
    Department d,
    List<Department> all,
    Future<void> Function(List<Department>) save,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('حذف القسم')),
        content: Text(
          // المنتجات لا تُحذف: حذف قسم يجب ألّا يمحو بضاعة موجودة في الرفّ.
          tr('يُحذف القسم وأصنافه من القائمة. منتجاته **لا تُحذف** — تظهر '
              'في بطاقة «الكل» حتى تنقلها إلى قسم آخر.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('تراجع')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Sem.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('حذف')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await save(all.where((x) => x.id != d.id).toList());
  }

  Future<void> _editDepartment(
    BuildContext context,
    WidgetRef ref,
    List<Department> all,
    Department? editing,
    Future<void> Function(List<Department>) save,
  ) async {
    final result = await showDialog<Department>(
      context: context,
      builder: (_) => _DepartmentDialog(department: editing),
    );
    if (result == null) return;

    if (editing == null) {
      await save([...all, result]);
    } else {
      await save([
        for (final x in all)
          if (x.id == result.id) result else x,
      ]);
    }
  }

  Future<String?> _askText(BuildContext context, String title) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(c.text.trim()),
            child: Text(tr('إضافة')),
          ),
        ],
      ),
    ).whenComplete(c.dispose);
  }
}

class _DepartmentDialog extends ConsumerStatefulWidget {
  const _DepartmentDialog({this.department});
  final Department? department;

  @override
  ConsumerState<_DepartmentDialog> createState() => _DepartmentDialogState();
}

class _DepartmentDialogState extends ConsumerState<_DepartmentDialog> {
  late final _name =
      TextEditingController(text: widget.department?.name ?? '');
  late String _imageUrl = widget.department?.imageUrl ?? '';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    setState(() => _busy = true);
    try {
      // صورة القسم تُرفع إلى Cloudinary كصور المنتجات: بطاقات الأقسام تُعرض
      // في المتجر العام، ورابطٌ أخفّ بكثير من ترميز base64 داخل المستند.
      final url = await ref
          .read(productServiceProvider)
          .uploadImage(await picked.readAsBytes(), filename: picked.name);
      if (mounted) setState(() => _imageUrl = url);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr(widget.department == null ? 'قسم جديد' : 'تعديل قسم')),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: tr('اسم القسم'),
                  hintText: tr('مثال: الأدوات المنزلية'),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 64,
                      height: 64,
                      child: _imageUrl.isEmpty
                          ? Container(
                              color: Sem.inkSoft.withValues(alpha: 0.12),
                              child: const Icon(Icons.image_outlined,
                                  color: Sem.inkSoft),
                            )
                          : Image.network(_imageUrl, fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _pickImage,
                      icon: _busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.upload_outlined, size: 18),
                      label: Text(tr('صورة البطاقة')),
                    ),
                  ),
                  if (_imageUrl.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(() => _imageUrl = ''),
                    ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(color: Sem.danger)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: _busy
                ? null
                : () {
                    final name = _name.text.trim();
                    if (name.isEmpty) {
                      setState(() => _error = tr('اكتب اسم القسم'));
                      return;
                    }
                    Navigator.of(context).pop(
                      Department(
                        // معرّف ثابت لا يتغيّر بتغيّر الاسم — الربط به لا
                        // بالاسم، وإلا انفصلت المنتجات عند أول تصحيح إملائي.
                        id: widget.department?.id ??
                            'dep_${DateTime.now().microsecondsSinceEpoch}',
                        name: name,
                        imageUrl: _imageUrl,
                        categories: widget.department?.categories ?? const [],
                      ),
                    );
                  },
            child: Text(tr('حفظ')),
          ),
        ],
      );
}
