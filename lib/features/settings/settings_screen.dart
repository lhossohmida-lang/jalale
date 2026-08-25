import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/branding/logo.dart';
import '../../core/i18n/i18n.dart';
import '../../core/prefs.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass.dart';
import '../../data/session.dart';
import '../../models/product.dart';
import '../../models/store_settings.dart';
import '../auth/pin_gate.dart';
import '../employees/employee_service.dart';
import '../shell/app_drawer.dart';
import 'delivery_prices_page.dart';
import 'departments_page.dart';
import 'doc_config_page.dart';
import 'installment_rates_page.dart';
import 'printers_page.dart';
import 'settings_service.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsValueProvider);

    return SectionScaffold(
      title: tr('الإعدادات'),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _group(tr('المحل'), [
            _tile(
              context,
              Icons.storefront_outlined,
              tr('اسم المحل'),
              s.storeName.isEmpty ? tr('غير مضبوط') : s.storeName,
              () => _editText(context, ref, tr('اسم المحل'), s.storeName,
                  (v) => {'storeName': v}),
            ),
            _tile(
              context,
              Icons.short_text,
              tr('الجملة التعريفية'),
              s.tagline.isEmpty ? tr('غير مضبوطة') : s.tagline,
              () => _editText(context, ref, tr('الجملة التعريفية'), s.tagline,
                  (v) => {'tagline': v}),
            ),
            _tile(
              context,
              Icons.phone_outlined,
              tr('الهاتف'),
              s.phone.isEmpty ? tr('غير مضبوط') : s.phone,
              () => _editText(
                  context, ref, tr('الهاتف'), s.phone, (v) => {'phone': v}),
            ),
            _LogoTile(settings: s),
          ]),

          _group(tr('المظهر'), [
            const _PaletteTile(),
            const _LanguageTile(),
            _WatermarkTile(settings: s),
          ]),

          _group(tr('البيع'), [
            _tile(
              context,
              Icons.calendar_month_outlined,
              tr('جدول نسب التقسيط'),
              s.installmentRates.isEmpty
                  ? tr('فارغ — لا يمكن البيع بالتقسيط')
                  : s.installmentRates
                      .map((r) => '${r.months}←${money(r.percent)}٪')
                      .join('  '),
              () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const InstallmentRatesPage())),
              warn: s.installmentRates.isEmpty,
            ),
            _tile(
              context,
              Icons.warning_amber_outlined,
              tr('عتبة قرب النفاد'),
              '${s.lowStockThreshold}',
              () => _editNumber(
                context,
                ref,
                tr('عتبة قرب النفاد'),
                s.lowStockThreshold.toDouble(),
                (v) => {'lowStockThreshold': v.round()},
              ),
            ),
          ]),

          _group(tr('المخزون'), [
            _tile(
              context,
              Icons.category_outlined,
              tr('الأقسام والأصناف'),
              s.departments.isEmpty
                  ? tr('لا أقسام — أضف قسماً ليظهر في المخزون والمتجر')
                  : s.departments.map((d) => d.name).join('، '),
              () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const DepartmentsPage())),
              warn: s.departments.isEmpty,
            ),
            _ListTile(
              icon: Icons.straighten,
              title: tr('المقاسات'),
              values: s.sizes,
              onChanged: (v) =>
                  ref.read(settingsServiceProvider).patch({'sizes': v}),
            ),
            _ColorsTile(settings: s),
          ]),

          _group(tr('الطباعة'), [
            _tile(
              context,
              Icons.receipt_long_outlined,
              tr('محتوى الوصل'),
              tr('اسم المحل، أسطر حرّة، شعار، رموز QR'),
              () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const DocConfigPage(isLabel: false),
              )),
            ),
            _tile(
              context,
              Icons.local_shipping_outlined,
              tr('ملصق الشحن'),
              tr('نفس أصناف محتوى الوصل'),
              () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const DocConfigPage(isLabel: true),
              )),
            ),
            _tile(
              context,
              Icons.print_outlined,
              tr('الطابعات والمعايرة'),
              tr('لكل غرض طابعته — محلّي لهذا الجهاز'),
              () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const PrintersPage())),
            ),
            _ReceiptNameTile(),
          ]),

          _group(tr('التواصل والمتجر'), [
            _tile(
              context,
              Icons.facebook,
              'Facebook',
              s.facebookUrl.isEmpty ? tr('غير مضبوط') : s.facebookUrl,
              () => _editSocial(context, ref, isFacebook: true, settings: s),
            ),
            _tile(
              context,
              Icons.camera_alt_outlined,
              'Instagram',
              s.instagramUrl.isEmpty ? tr('غير مضبوط') : s.instagramUrl,
              () => _editSocial(context, ref, isFacebook: false, settings: s),
            ),
            _tile(
              context,
              Icons.language,
              tr('المتجر الإلكتروني'),
              s.storeUrl.isEmpty ? tr('غير مضبوط') : s.storeDomain,
              () => _editText(context, ref, tr('عنوان المتجر'), s.storeUrl,
                  (v) => {'storeUrl': v}),
              trailing: s.storeUrl.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.open_in_new, size: 18),
                      // `storeUrlFull` يُكمل https تلقائياً — بدونه يُفسَّر
                      // العنوان مساراً نسبياً فلا يفتح المتصفّح شيئاً بصمت.
                      onPressed: () =>
                          launchUrl(Uri.parse(s.storeUrlFull)),
                    ),
            ),
            _tile(
              context,
              Icons.local_shipping_outlined,
              tr('أسعار التوصيل'),
              trf('موحّد {0} + {1} استثناء', [
                money(s.deliveryDefault),
                s.deliveryByWilaya.length,
              ]),
              () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const DeliveryPricesPage())),
            ),
          ]),

          _group(tr('الحماية'), [
            _PinTile(settings: s),
            _MyNameTile(),
          ]),

          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _group(String title, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: Sem.inkSoft,
                ),
              ),
            ),
            GlassCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: children),
            ),
          ],
        ),
      );

  Widget _tile(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap, {
    Widget? trailing,
    bool warn = false,
  }) =>
      ListTile(
        dense: true,
        leading: Icon(icon, color: warn ? Sem.warning : null),
        title: Text(title),
        subtitle: Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: warn ? Sem.warning : Sem.inkSoft,
            fontSize: 12,
          ),
        ),
        trailing: trailing ?? const Icon(Icons.chevron_left, size: 20),
        onTap: onTap,
      );

  Future<void> _editText(
    BuildContext context,
    WidgetRef ref,
    String title,
    String current,
    Map<String, dynamic> Function(String) build,
  ) async {
    final controller = TextEditingController(text: current);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: Text(tr('حفظ')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    // الحفظ عبر الخدمة لا مباشرة: هي التي تنشر المرآة العامة في نفس الدفعة.
    final settings = ref.read(settingsValueProvider);
    final patch = build(value);
    await ref
        .read(settingsServiceProvider)
        .save(_applyPatch(settings, patch));
  }

  Future<void> _editNumber(
    BuildContext context,
    WidgetRef ref,
    String title,
    double current,
    Map<String, dynamic> Function(double) build,
  ) async {
    final controller = TextEditingController(text: money(current));
    final value = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(parseNum(controller.text)),
            child: Text(tr('حفظ')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    await ref.read(settingsServiceProvider).patch(build(value));
  }

  Future<void> _editSocial(
    BuildContext context,
    WidgetRef ref, {
    required bool isFacebook,
    required StoreSettings settings,
  }) async {
    final url = TextEditingController(
        text: isFacebook ? settings.facebookUrl : settings.instagramUrl);
    final name = TextEditingController(
        text: isFacebook ? settings.facebookName : settings.instagramName);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isFacebook ? 'Facebook' : 'Instagram'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: url,
              autofocus: true,
              decoration: InputDecoration(labelText: tr('الرابط')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: name,
              decoration: InputDecoration(
                labelText: tr('اسم الحساب'),
                // يُكتب تحت رمز QR على الوصل والملصق.
                helperText: tr('يظهر تحت رمز QR — فارغ يعني الاسم الافتراضي'),
              ),
            ),
          ],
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
    );

    final u = url.text.trim();
    final n = name.text.trim();
    url.dispose();
    name.dispose();
    if (ok != true) return;

    final next = isFacebook
        ? settings.copyWith(facebookUrl: u, facebookName: n)
        : settings.copyWith(instagramUrl: u, instagramName: n);
    await ref.read(settingsServiceProvider).save(next);
  }

  /// يطبّق تعديلاً بسيطاً على النموذج قبل الحفظ الكامل (لينشر المرآة معه).
  StoreSettings _applyPatch(StoreSettings s, Map<String, dynamic> patch) =>
      StoreSettings.fromMap({...s.toMap(), ...patch});
}

// ————— بطاقات مركّبة —————

class _PaletteTile extends ConsumerWidget {
  const _PaletteTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(paletteProvider);
    return ListTile(
      dense: true,
      leading: const Icon(Icons.palette_outlined),
      title: Text(tr('الثيم')),
      subtitle: Text(
        tr('محلّي لهذا الجهاز'),
        style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final p in GlassPalette.all)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 6),
              child: InkWell(
                onTap: () => ref.read(paletteProvider.notifier).set(p.id),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    gradient: p.backgroundGradient,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: current.id == p.id ? Sem.ink : p.border,
                      width: current.id == p.id ? 2.4 : 1,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LanguageTile extends ConsumerWidget {
  const _LanguageTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(languageProvider);
    return ListTile(
      dense: true,
      leading: const Icon(Icons.translate),
      title: Text(tr('اللغة')),
      subtitle: Text(
        tr('محلّية لهذا الجهاز'),
        style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
      ),
      trailing: SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'ar', label: Text('العربية')),
          ButtonSegment(value: 'fr', label: Text('Français')),
        ],
        selected: {lang},
        onSelectionChanged: (s) =>
            ref.read(languageProvider.notifier).set(s.first),
      ),
    );
  }
}

class _WatermarkTile extends ConsumerWidget {
  const _WatermarkTile({required this.settings});
  final StoreSettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTile(
        dense: true,
        leading: const Icon(Icons.opacity),
        title: Text(tr('شفافية العلامة المائية')),
        subtitle: Slider(
          value: settings.watermarkOpacity.clamp(0, 0.4),
          max: 0.4,
          divisions: 20,
          label: '${(settings.watermarkOpacity * 100).round()}٪',
          onChanged: (v) => ref
              .read(settingsServiceProvider)
              .patch({'watermarkOpacity': v}),
        ),
      );
}

class _LogoTile extends ConsumerStatefulWidget {
  const _LogoTile({required this.settings});
  final StoreSettings settings;

  @override
  ConsumerState<_LogoTile> createState() => _LogoTileState();
}

class _LogoTileState extends ConsumerState<_LogoTile> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        leading: SizedBox(
          width: 34,
          height: 34,
          child: Image(
            image: ref.watch(logoImageProvider),
            errorBuilder: (_, _, _) => const Icon(Icons.image_outlined),
          ),
        ),
        title: Text(tr('شعار المحل')),
        subtitle: Text(
          // مشترك عمداً: الشعار هوية المحل فيتغيّر على هاتف العامل أيضاً.
          tr('مشترك بين كل أجهزة المحل'),
          style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
        ),
        trailing: _busy
            ? const SizedBox(
                width: 18, height: 18,
                child: CircularProgressIndicator(strokeWidth: 2))
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.settings.logoBase64.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () => ref
                          .read(settingsServiceProvider)
                          .patch({'logoBase64': ''}),
                    ),
                  IconButton(
                    icon: const Icon(Icons.upload_outlined, size: 18),
                    onPressed: _pick,
                  ),
                ],
              ),
      );

  Future<void> _pick() async {
    final picked =
        await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await picked.readAsBytes();
      // الضغط يدوي — image_picker يتجاهل maxWidth/imageQuality على ويندوز.
      final b64 = SettingsService.encodeLogo(bytes);
      await ref.read(settingsServiceProvider).patch({'logoBase64': b64});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: Sem.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

/// قائمة نصوص قابلة للإضافة والحذف (أنواع المنتجات، المقاسات).
class _ListTile extends StatelessWidget {
  const _ListTile({
    required this.icon,
    required this.title,
    required this.values,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final List<String> values;
  final void Function(List<String>) onChanged;

  @override
  Widget build(BuildContext context) => ExpansionTile(
        dense: true,
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(
          values.isEmpty ? tr('فارغة') : values.join('، '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final v in values)
                  Chip(
                    label: Text(v),
                    onDeleted: () =>
                        onChanged([...values]..remove(v)),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: Text(tr('إضافة')),
                  onPressed: () async {
                    final value = await _ask(context, title);
                    if (value == null || value.isEmpty) return;
                    if (values.contains(value)) return;
                    onChanged([...values, value]);
                  },
                ),
              ],
            ),
          ),
        ],
      );

  Future<String?> _ask(BuildContext context, String title) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: Text(tr('إضافة')),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }
}

/// الألوان بدائرة HSV — تُحفظ بالاسم العربي وقيمة ARGB معاً.
class _ColorsTile extends ConsumerStatefulWidget {
  const _ColorsTile({required this.settings});
  final StoreSettings settings;

  @override
  ConsumerState<_ColorsTile> createState() => _ColorsTileState();
}

class _ColorsTileState extends ConsumerState<_ColorsTile> {
  @override
  Widget build(BuildContext context) {
    final colors = widget.settings.colors;
    return ExpansionTile(
      dense: true,
      leading: const Icon(Icons.color_lens_outlined),
      title: Text(tr('الألوان')),
      subtitle: Text(
        colors.isEmpty ? tr('فارغة') : colors.map((c) => c.name).join('، '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in colors)
                Chip(
                  avatar: CircleAvatar(backgroundColor: Color(c.argb)),
                  label: Text(c.name),
                  onDeleted: () => _save([...colors]..remove(c)),
                ),
              ActionChip(
                avatar: const Icon(Icons.add, size: 16),
                label: Text(tr('إضافة')),
                onPressed: _add,
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _save(List<ProductColor> colors) => ref
      .read(settingsServiceProvider)
      .patch({'colors': colors.map((c) => c.toMap()).toList()});

  Future<void> _add() async {
    final result = await showDialog<ProductColor>(
      context: context,
      builder: (_) => const _ColorPickerDialog(),
    );
    if (result == null) return;
    _save([...widget.settings.colors, result]);
  }
}

class _ColorPickerDialog extends StatefulWidget {
  const _ColorPickerDialog();

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  final _name = TextEditingController();
  double _hue = 0;
  double _saturation = 0.8;
  double _value = 0.9;

  Color get _color =>
      HSVColor.fromAHSV(1, _hue, _saturation, _value).toColor();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('لون جديد')),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 60,
                decoration: BoxDecoration(
                  color: _color,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Sem.inkSoft),
                ),
              ),
              const SizedBox(height: 12),
              _slider(tr('الدرجة'), _hue, 360,
                  (v) => setState(() => _hue = v)),
              _slider(tr('التشبّع'), _saturation, 1,
                  (v) => setState(() => _saturation = v)),
              _slider(tr('الإضاءة'), _value, 1,
                  (v) => setState(() => _value = v)),
              const SizedBox(height: 8),
              TextField(
                controller: _name,
                decoration: InputDecoration(
                  labelText: tr('اسم اللون بالعربية'),
                  // الاسم العربي هو ما يُقرأ على الوصل: «أحمر خمري» أوضح
                  // للزبون من رمز ست عشري.
                  helperText: tr('يظهر على الوصل وفي المتجر'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () {
              final name = _name.text.trim();
              if (name.isEmpty) return;
              Navigator.of(context).pop(
                ProductColor(name, _color.toARGB32()),
              );
            },
            child: Text(tr('إضافة')),
          ),
        ],
      );

  Widget _slider(
          String label, double value, double max, ValueChanged<double> onCh) =>
      Row(
        children: [
          SizedBox(width: 60, child: Text(label, style: const TextStyle(fontSize: 12))),
          Expanded(
            child: Slider(value: value, max: max, onChanged: onCh),
          ),
        ],
      );
}

class _ReceiptNameTile extends ConsumerStatefulWidget {
  @override
  ConsumerState<_ReceiptNameTile> createState() => _ReceiptNameTileState();
}

class _ReceiptNameTileState extends ConsumerState<_ReceiptNameTile> {
  @override
  Widget build(BuildContext context) {
    final current = AppPrefs.instance.receiptNameOverride;
    return ListTile(
      dense: true,
      leading: const Icon(Icons.badge_outlined),
      title: Text(tr('الاسم على الوصل')),
      subtitle: Text(
        current.isEmpty ? tr('الافتراضي — اسم المحل') : current,
        style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
      ),
      trailing: const Icon(Icons.chevron_left, size: 20),
      onTap: () async {
        final controller = TextEditingController(text: current);
        final value = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(tr('الاسم على الوصل')),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(
                helperText:
                    tr('فارغ = اسم المحل. محلّي لهذا الجهاز وحده.'),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(tr('إلغاء')),
              ),
              ElevatedButton(
                onPressed: () =>
                    Navigator.of(ctx).pop(controller.text.trim()),
                child: Text(tr('حفظ')),
              ),
            ],
          ),
        );
        controller.dispose();
        if (value == null) return;
        await AppPrefs.instance.setReceiptNameOverride(value);
        if (mounted) setState(() {});
      },
    );
  }
}

class _MyNameTile extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider).value;
    return ListTile(
      dense: true,
      leading: const Icon(Icons.person_outline),
      title: Text(tr('اسمي في السجل')),
      subtitle: Text(
        // الاسم يُشتقّ مبدئياً من مقطع البريد وهو قبيح في السجل —
        // ولذلك هذا الحقل موجود.
        me?.name ?? '—',
        style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
      ),
      trailing: const Icon(Icons.chevron_left, size: 20),
      onTap: () async {
        final controller = TextEditingController(text: me?.name ?? '');
        final value = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(tr('اسمي في السجل')),
            content: TextField(controller: controller, autofocus: true),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(tr('إلغاء')),
              ),
              ElevatedButton(
                onPressed: () =>
                    Navigator.of(ctx).pop(controller.text.trim()),
                child: Text(tr('حفظ')),
              ),
            ],
          ),
        );
        controller.dispose();
        if (value == null || value.isEmpty) return;
        await ref.read(employeeServiceProvider).renameSelf(value);
      },
    );
  }
}

class _PinTile extends ConsumerWidget {
  const _PinTile({required this.settings});
  final StoreSettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTile(
        dense: true,
        leading: Icon(
          settings.hasPin ? Icons.lock_outline : Icons.lock_open_outlined,
          color: settings.hasPin ? null : Sem.warning,
        ),
        title: Text(tr('الرقم السرّي')),
        subtitle: Text(
          settings.hasPin
              ? tr('مضبوط — يقفل كل الأقسام إلا نقطة البيع')
              : tr('غير مضبوط — الأقسام كلّها مفتوحة'),
          style: TextStyle(
            color: settings.hasPin ? Sem.inkSoft : Sem.warning,
            fontSize: 12,
          ),
        ),
        trailing: const Icon(Icons.chevron_left, size: 20),
        onTap: () => _change(context, ref),
      );

  Future<void> _change(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('الرقم السرّي')),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            helperText: tr('اتركه فارغاً لإلغاء القفل'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: Text(tr('حفظ')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    // 🔒 التجزئة وحدها تُحفظ — الرقم نفسه لا يُخزَّن أبداً.
    await ref
        .read(settingsServiceProvider)
        .patch({'pinHash': value.isEmpty ? '' : hashPin(value)});
    // تغيير الرقم يُقفل كل شيء من جديد: من غيّره قد يكون غيّره لأن أحداً
    // عرفه.
    ref.read(pinUnlockProvider.notifier).lockAll();
  }
}
