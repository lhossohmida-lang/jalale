import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/widgets/glass.dart';
import '../../data/session.dart';
import '../../models/print_job.dart';
import '../../models/sale.dart';
import '../../models/store_settings.dart';
import '../printing/label_pdf.dart';
import '../printing/receipt_printer.dart';
import 'settings_service.dart';

/// إعداد محتوى مستند مطبوع.
///
/// 🔒 **صفحة واحدة للوصل ولملصق الشحن معاً** — يميّزها [isLabel] فقط.
/// نموذجان منفصلان كانا سيعنيان أن كل تحسين يُكتب مرّتين وأن أحدهما يتخلّف.
class DocConfigPage extends ConsumerWidget {
  const DocConfigPage({super.key, required this.isLabel});

  final bool isLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsValueProvider);
    final cfg = isLabel ? settings.label : settings.receipt;

    void save(DocConfig next) => ref
        .read(settingsServiceProvider)
        .patch({isLabel ? 'label' : 'receipt': next.toMap()});

    return Scaffold(
      appBar: AppBar(
        title: Text(tr(isLabel ? 'ملصق الشحن' : 'محتوى الوصل')),
        actions: [
          IconButton(
            tooltip: tr('معاينة'),
            icon: const Icon(Icons.visibility_outlined),
            onPressed: () => _preview(ref, settings),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          GlassCard(
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: cfg.showStoreName,
                  title: Text(tr('إظهار اسم المحل')),
                  onChanged: (v) => save(cfg.copyWith(showStoreName: v)),
                ),
                if (cfg.showStoreName)
                  _alignRow(
                    tr('محاذاة الاسم'),
                    cfg.nameAlign,
                    (a) => save(cfg.copyWith(nameAlign: a)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          _linesCard(context, cfg, save, footer: false),
          const SizedBox(height: 10),
          _linesCard(context, cfg, save, footer: true),
          const SizedBox(height: 10),

          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('الشعار'),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                // ترتيب السقوط: مخصَّص ← شعار المحل ← المضمَّن.
                DropdownButtonFormField<LogoSource>(
                  initialValue: cfg.logoSource,
                  decoration: InputDecoration(labelText: tr('المصدر'), isDense: true),
                  items: [
                    DropdownMenuItem(
                        value: LogoSource.store,
                        child: Text(tr('شعار المحل'))),
                    DropdownMenuItem(
                        value: LogoSource.bundled,
                        child: Text(tr('الشعار المضمَّن'))),
                    DropdownMenuItem(
                        value: LogoSource.none, child: Text(tr('بلا شعار'))),
                  ],
                  onChanged: (v) =>
                      save(cfg.copyWith(logoSource: v ?? cfg.logoSource)),
                ),
                if (cfg.logoSource != LogoSource.none) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${tr('العرض')} ${cfg.logoWidthMm.round()}مم',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Slider(
                          value: cfg.logoWidthMm.clamp(10, 70),
                          min: 10,
                          max: 70,
                          divisions: 60,
                          onChanged: (v) =>
                              save(cfg.copyWith(logoWidthMm: v)),
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: cfg.logoInFooter,
                    title: Text(tr('الشعار في الأسفل')),
                    onChanged: (v) => save(cfg.copyWith(logoInFooter: v)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),

          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('رموز QR'),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(
                  tr('تحت كل رمز أيقونته واسم الحساب من الإعدادات'),
                  style: const TextStyle(color: Sem.inkSoft, fontSize: 11),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: cfg.showFacebookQr,
                  title: const Text('Facebook'),
                  subtitle: settings.facebookUrl.isEmpty
                      ? Text(tr('لا رابط مضبوط — لن يظهر'),
                          style: const TextStyle(
                              color: Sem.warning, fontSize: 11))
                      : null,
                  onChanged: (v) => save(cfg.copyWith(showFacebookQr: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: cfg.showInstagramQr,
                  title: const Text('Instagram'),
                  subtitle: settings.instagramUrl.isEmpty
                      ? Text(tr('لا رابط مضبوط — لن يظهر'),
                          style: const TextStyle(
                              color: Sem.warning, fontSize: 11))
                      : null,
                  onChanged: (v) => save(cfg.copyWith(showInstagramQr: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: cfg.showStoreQr,
                  title: Text(tr('المتجر الإلكتروني')),
                  subtitle: settings.storeUrl.isEmpty
                      ? Text(tr('لا عنوان مضبوط — لن يظهر'),
                          style: const TextStyle(
                              color: Sem.warning, fontSize: 11))
                      : Text(
                          // النطاق فقط يُكتب تحت الرمز — العنوان الكامل
                          // لا يُقرأ على ورق حراري ضيّق.
                          settings.storeDomain,
                          style: const TextStyle(
                              color: Sem.inkSoft, fontSize: 11)),
                  onChanged: (v) => save(cfg.copyWith(showStoreQr: v)),
                ),
                if (cfg.hasAnyQr)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      tr('صفّ الرموز يضيف نحو 30مم إلى طول الوصل'),
                      style: const TextStyle(
                          color: Sem.inkSoft, fontSize: 11),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _alignRow(
    String label,
    DocAlign current,
    void Function(DocAlign) onChanged,
  ) =>
      Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
          SegmentedButton<DocAlign>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                  value: DocAlign.right,
                  icon: Icon(Icons.format_align_right, size: 16)),
              ButtonSegment(
                  value: DocAlign.center,
                  icon: Icon(Icons.format_align_center, size: 16)),
              ButtonSegment(
                  value: DocAlign.left,
                  icon: Icon(Icons.format_align_left, size: 16)),
            ],
            selected: {current},
            onSelectionChanged: (s) => onChanged(s.first),
          ),
        ],
      );

  Widget _linesCard(
    BuildContext context,
    DocConfig cfg,
    void Function(DocConfig) save, {
    required bool footer,
  }) {
    final lines = footer ? cfg.footerLines : cfg.headerLines;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(footer ? 'أسطر التذييل' : 'أسطر الترويسة'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add),
                onPressed: () async {
                  final line = await _editLine(context, null, footer);
                  if (line == null) return;
                  save(cfg.copyWith(lines: [...cfg.lines, line]));
                },
              ),
            ],
          ),
          if (lines.isEmpty)
            Text(tr('لا أسطر'),
                style: const TextStyle(color: Sem.inkSoft, fontSize: 12)),
          for (final l in lines)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                l.text,
                style: TextStyle(
                  fontSize: l.size,
                  fontWeight: l.bold ? FontWeight.bold : FontWeight.normal,
                ),
                textAlign: switch (l.align) {
                  DocAlign.right => TextAlign.right,
                  DocAlign.left => TextAlign.left,
                  DocAlign.center => TextAlign.center,
                },
              ),
              subtitle: Text(
                '${l.size.round()}pt • ${l.bold ? tr('غليظ') : tr('عادي')}',
                style: const TextStyle(color: Sem.inkSoft, fontSize: 11),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: () async {
                      final edited = await _editLine(context, l, footer);
                      if (edited == null) return;
                      final next = [...cfg.lines];
                      next[next.indexOf(l)] = edited;
                      save(cfg.copyWith(lines: next));
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline,
                        size: 18, color: Sem.danger),
                    onPressed: () =>
                        save(cfg.copyWith(lines: [...cfg.lines]..remove(l))),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<DocLine?> _editLine(
      BuildContext context, DocLine? line, bool footer) async {
    final text = TextEditingController(text: line?.text ?? '');
    var size = line?.size ?? 10;
    var bold = line?.bold ?? false;
    var align = line?.align ?? DocAlign.center;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(tr('سطر')),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: text,
                  autofocus: true,
                  decoration: InputDecoration(labelText: tr('النص')),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text('${tr('الحجم')} ${size.round()}'),
                    Expanded(
                      child: Slider(
                        value: size,
                        min: 6,
                        max: 20,
                        divisions: 14,
                        onChanged: (v) => setState(() => size = v),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: bold,
                  title: Text(tr('غليظ')),
                  onChanged: (v) => setState(() => bold = v),
                ),
                SegmentedButton<DocAlign>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                        value: DocAlign.right,
                        icon: Icon(Icons.format_align_right, size: 16)),
                    ButtonSegment(
                        value: DocAlign.center,
                        icon: Icon(Icons.format_align_center, size: 16)),
                    ButtonSegment(
                        value: DocAlign.left,
                        icon: Icon(Icons.format_align_left, size: 16)),
                  ],
                  selected: {align},
                  onSelectionChanged: (s) => setState(() => align = s.first),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(tr('إلغاء')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(tr('حفظ')),
            ),
          ],
        ),
      ),
    );

    final value = text.text.trim();
    text.dispose();
    if (ok != true || value.isEmpty) return null;
    return DocLine(
      text: value,
      size: size,
      bold: bold,
      align: align,
      inFooter: footer,
    );
  }

  /// معاينة بمستند تجريبي — على الشاشة لا على الطابعة.
  Future<void> _preview(WidgetRef ref, StoreSettings settings) async {
    final printer = ref.read(receiptPrinterProvider);
    if (isLabel) {
      final doc = await buildShippingLabel(
        data: ShippingLabelData.fromOrder(
          PublicOrder(
            id: 'x',
            number: 1,
            customerName: 'زبون تجريبي',
            phone: '0550000000',
            wilaya: 'الجزائر',
            items: const [
              PublicOrderItem(
                productId: 'p',
                name: 'منتج تجريبي',
                quantity: 2,
                unitPrice: 2500,
              ),
            ],
            total: 5000,
            createdAt: DateTime.now(),
          ),
        ),
        settings: settings,
        nameOverride: '',
      );
      await printer.preview(doc);
      return;
    }
    final doc = await printer.buildSaleReceipt(
      Sale(
        id: 'x',
        items: const [
          SaleItem(
            productId: 'p',
            name: 'منتج تجريبي',
            quantity: 2,
            unitPrice: 2500,
            unitCost: 1500,
          ),
        ],
        total: 5000,
        date: DateTime.now(),
        createdByName: 'معاينة',
      ),
    );
    await printer.preview(doc);
  }
}
