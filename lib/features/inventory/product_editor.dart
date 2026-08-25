import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/utils/platform.dart';
import '../../core/widgets/glass.dart';
import '../../data/session.dart';
import '../../models/product.dart';
import '../../models/store_settings.dart';
import '../pos/scan_button.dart';
import '../printing/barcode_math.dart';
import '../printing/receipt_printer.dart';
import 'product_service.dart';

Future<void> showProductEditor(
  BuildContext context,
  WidgetRef ref,
  Product? product,
) =>
    showDialog<void>(
      context: context,
      builder: (_) => _ProductEditor(product: product),
    );

class _ProductEditor extends ConsumerStatefulWidget {
  const _ProductEditor({this.product});
  final Product? product;

  @override
  ConsumerState<_ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends ConsumerState<_ProductEditor> {
  late final _name = TextEditingController(text: widget.product?.name ?? '');
  late final _desc =
      TextEditingController(text: widget.product?.description ?? '');
  late final _purchase = TextEditingController(
      text: widget.product == null ? '' : money(widget.product!.purchasePrice));
  late final _sale = TextEditingController(
      text: widget.product == null ? '' : money(widget.product!.salePrice));
  late final _qty = TextEditingController(
      text: '${widget.product?.quantity ?? 0}');
  late final _barcode =
      TextEditingController(text: widget.product?.barcode ?? '');

  late String _type = widget.product?.type ?? '';
  late String _department = widget.product?.department ?? '';
  late final Set<String> _sizes = {...?widget.product?.sizes};
  late final List<ProductColor> _colors = [...?widget.product?.colors];
  late List<String> _images = [...?widget.product?.images];
  late bool _published = widget.product?.publishedToStore ?? false;

  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _desc, _purchase, _sale, _qty, _barcode]) {
      c.dispose();
    }
    super.dispose();
  }

  double get _purchaseValue => parseNum(_purchase.text) ?? 0;
  double get _saleValue => parseNum(_sale.text) ?? 0;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsValueProvider);
    final margin = _saleValue - _purchaseValue;

    return AlertDialog(
      title: Text(tr(widget.product == null ? 'إضافة منتج' : 'تعديل منتج')),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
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
                controller: _desc,
                maxLines: 2,
                decoration: InputDecoration(labelText: tr('الوصف')),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _purchase,
                      keyboardType: TextInputType.number,
                      decoration:
                          InputDecoration(labelText: tr('سعر الشراء')),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _sale,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: tr('سعر البيع')),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 90,
                    child: TextField(
                      controller: _qty,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: tr('الكمية')),
                    ),
                  ),
                ],
              ),
              if (_saleValue > 0 || _purchaseValue > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '${tr('الربح')}: ${money(margin)}',
                    style: TextStyle(
                      color: margin < 0 ? Sem.danger : Sem.success,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),

              const SizedBox(height: 12),
              _barcodeRow(),

              const SizedBox(height: 12),
              _departmentPicker(settings),
              const SizedBox(height: 10),
              _typePicker(_categoriesFor(settings)),

              if (settings.sizes.isNotEmpty) ...[
                const SizedBox(height: 12),
                _label(tr('المقاسات')),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final s in settings.sizes)
                      FilterChip(
                        label: Text(s),
                        selected: _sizes.contains(s),
                        onSelected: (on) => setState(() {
                          on ? _sizes.add(s) : _sizes.remove(s);
                        }),
                      ),
                  ],
                ),
              ],

              if (settings.colors.isNotEmpty) ...[
                const SizedBox(height: 12),
                _label(tr('الألوان')),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final c in settings.colors)
                      _colorChip(c),
                  ],
                ),
              ],

              const SizedBox(height: 12),
              _imagesRow(),

              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _published,
                onChanged: (v) => setState(() => _published = v),
                title: Text(tr('نشر في المتجر')),
                subtitle: Text(
                  tr('يظهر في الموقع بالاسم والسعر والصور فقط'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),

              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: Sem.danger)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (widget.product != null)
          TextButton.icon(
            onPressed: _busy ? null : _confirmDelete,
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
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.bold)),
      );

  /// حقل الباركود.
  ///
  /// **يبقى فارغاً في المنتج الجديد عمداً** ليُمسح مباشرة بالقارئ السلكي:
  /// المستخدم يقف عند الحقل ويمرّر السلعة فيُكتب رقمها المصنعي. زرّ التوليد
  /// لمن لا ملصق على سلعته.
  Widget _barcodeRow() => Row(
        children: [
          Expanded(
            child: TextField(
              controller: _barcode,
              decoration: InputDecoration(
                labelText: tr('الباركود'),
                hintText: tr('امسحه بالقارئ أو ولّده'),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (isMobile)
            ScanButton(onCode: (c) => setState(() => _barcode.text = c)),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: () => setState(
              () => _barcode.text = generateBarcode8(math.Random()),
            ),
            icon: const Icon(Icons.auto_awesome, size: 18),
            // 8 خانات لا 13 — انظر barcode_math.dart للحساب الكامل.
            label: Text(tr('توليد')),
          ),
        ],
      );

  Widget _typePicker(List<String> types) {
    if (types.isEmpty) {
      return Text(
        tr('لا توجد أنواع — أضفها في الإعدادات'),
        style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: _type.isEmpty ? null : (types.contains(_type) ? _type : null),
      decoration: InputDecoration(labelText: tr('النوع')),
      items: [
        for (final t in types) DropdownMenuItem(value: t, child: Text(t)),
      ],
      onChanged: (v) => setState(() => _type = v ?? ''),
    );
  }

  /// أصناف القسم المختار — أو كل الأصناف حين لا قسم.
  ///
  /// ربط قائمة الأصناف بالقسم مقصود: عرضُ كل أصناف المحل في كل مرّة يجعل
  /// قائمة «الثلاجات» تظهر لمن يُدخل هاتفاً.
  List<String> _categoriesFor(StoreSettings settings) {
    final d = settings.departmentById(_department);
    if (d != null) return d.categories;
    return settings.allCategories;
  }

  Widget _departmentPicker(StoreSettings settings) {
    final departments = settings.departments;
    if (departments.isEmpty) {
      return Text(
        tr('لا أقسام — أضفها في الإعدادات'),
        style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: departments.any((d) => d.id == _department)
          ? _department
          : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: tr('القسم')),
      items: [
        for (final d in departments)
          DropdownMenuItem(value: d.id, child: Text(d.name)),
      ],
      onChanged: (v) => setState(() {
        _department = v ?? '';
        // تبديل القسم يمسح الصنف: صنفٌ من قسم آخر يبقى معلّقاً على المنتج
        // فيظهر «ثلاجات» تحت قسم الهواتف.
        _type = '';
      }),
    );
  }

  Widget _colorChip(ProductColor c) {
    final selected = _colors.any((x) => x.name == c.name);
    return FilterChip(
      avatar: CircleAvatar(backgroundColor: Color(c.argb), radius: 9),
      label: Text(c.name),
      selected: selected,
      onSelected: (on) => setState(() {
        if (on) {
          _colors.add(c);
        } else {
          _colors.removeWhere((x) => x.name == c.name);
        }
      }),
    );
  }

  Widget _imagesRow() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _label(tr('الصور')),
              const Spacer(),
              TextButton.icon(
                onPressed: _busy ? null : _pickImage,
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                label: Text(tr('إضافة صورة')),
              ),
            ],
          ),
          if (_images.isEmpty)
            Text(tr('لا صور'),
                style: const TextStyle(color: Sem.inkSoft, fontSize: 12))
          else
            SizedBox(
              height: 74,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _images.length,
                itemBuilder: (context, i) => Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(
                          _images[i],
                          width: 74,
                          height: 74,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox(
                            width: 74,
                            height: 74,
                            child: Icon(Icons.broken_image_outlined),
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        top: 0,
                        end: 0,
                        child: InkWell(
                          onTap: () => setState(() => _images.removeAt(i)),
                          child: const CircleAvatar(
                            radius: 11,
                            backgroundColor: Sem.danger,
                            child: Icon(Icons.close,
                                size: 14, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    // ⚠️ لا تُمرَّر maxWidth/imageQuality هنا: `image_picker` **يتجاهلهما على
    // ويندوز** تماماً. الضغط يتمّ يدوياً في `compressImage` داخل الخدمة.
    final file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await file.readAsBytes();
      final url = await ref
          .read(productServiceProvider)
          .uploadImage(bytes, filename: file.name);
      if (mounted) setState(() => _images = [..._images, url]);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = tr('اكتب اسم المنتج'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final base = widget.product ??
          Product(id: '', name: name, createdAt: DateTime.now());
      await ref.read(productServiceProvider).save(
            base.copyWith(
              name: name,
              description: _desc.text.trim(),
              purchasePrice: _purchaseValue,
              salePrice: _saleValue,
              quantity: parseInt(_qty.text) ?? 0,
              type: _type,
              department: _department,
              barcode: _barcode.text.trim(),
              sizes: _sizes.toList(),
              colors: _colors,
              images: _images,
              publishedToStore: _published,
            ),
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDelete() async {
    final product = widget.product;
    if (product == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('حذف المنتج')),
        content: Text(
          product.images.isEmpty
              ? trf('يُحذف «{0}» نهائياً.', [product.name])
              : trf(
                  'يُحذف «{0}» نهائياً. صوره تبقى على الخادم وتُسجَّل كصور يتيمة.',
                  [product.name],
                ),
        ),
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
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(productServiceProvider).delete(product);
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

/// حوار طباعة تيكت الباركود.
Future<void> showBarcodeTicketDialog(
  BuildContext context,
  WidgetRef ref,
  Product product,
) =>
    showDialog<void>(
      context: context,
      builder: (_) => _BarcodeTicketDialog(product: product),
    );

class _BarcodeTicketDialog extends ConsumerStatefulWidget {
  const _BarcodeTicketDialog({required this.product});
  final Product product;

  @override
  ConsumerState<_BarcodeTicketDialog> createState() =>
      _BarcodeTicketDialogState();
}

class _BarcodeTicketDialogState extends ConsumerState<_BarcodeTicketDialog> {
  final _copies = TextEditingController(text: '1');
  bool _busy = false;
  String _status = '';

  @override
  void dispose() {
    _copies.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsValueProvider);
    final digits = widget.product.barcode.length;
    const dpi = 203;
    final dots = dotsPerModuleFor(
      digits: digits,
      widthMm: settings.labelWidthMm,
      dpi: dpi,
    );
    final scannable = dots >= 2;
    final symbolMm =
        symbolWidthMm(digits: digits, dotsPerModule: dots, dpi: dpi);

    return AlertDialog(
      title: Text(tr('تيكت باركود')),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.product.name,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(widget.product.barcode,
                style: const TextStyle(color: Sem.inkSoft)),
            const SizedBox(height: 12),

            // القياس معروض للمستخدم لا مخفيّاً: من يرى «نقطتان لكل وحدة»
            // يفهم لماذا لا يُقرأ رمزه، ويقصّر عدد الخانات أو يوسّع الملصق.
            GlassCard(
              opacity: 0.5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${tr('عدد الخانات')}: $digits'),
                  Text('${tr('وحدات الرمز')}: ${code128ModuleCount(digits)}'),
                  Text('${tr('نقاط لكل وحدة')}: $dots'),
                  Text('${tr('عرض الرمز')}: ${symbolMm.toStringAsFixed(1)}مم '
                      '${tr('على ملصق')} ${money(settings.labelWidthMm)}مم'),
                  const SizedBox(height: 4),
                  Text(
                    scannable
                        ? tr('المقاس صالح للقراءة')
                        : tr('الرمز ضيّق جداً — قصّر الباركود أو وسّع الملصق'),
                    style: TextStyle(
                      color: scannable ? Sem.success : Sem.danger,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _copies,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: tr('عدد النسخ'),
                helperText: trf('الحدّ الأقصى {0}', [maxBarcodeCopiesLabel]),
              ),
            ),
            if (_status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_status,
                    style: const TextStyle(color: Sem.inkSoft, fontSize: 12)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(tr('إلغاء')),
        ),
        ElevatedButton.icon(
          onPressed: _busy ? null : _print,
          icon: const Icon(Icons.print, size: 18),
          label: Text(tr('طباعة')),
        ),
      ],
    );
  }

  Future<void> _print() async {
    setState(() => _busy = true);
    try {
      final out = await ref.read(receiptPrinterProvider).printBarcodeTicket(
            barcode: widget.product.barcode,
            productName: widget.product.name,
            price: widget.product.salePrice,
            copies: parseInt(_copies.text) ?? 1,
          );
      if (!mounted) return;
      if (out.ok) {
        Navigator.of(context).pop();
      } else {
        setState(() => _status = out.message);
      }
    } catch (e) {
      if (mounted) setState(() => _status = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

const maxBarcodeCopiesLabel = 200;
