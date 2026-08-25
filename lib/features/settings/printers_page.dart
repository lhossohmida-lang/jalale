import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../core/i18n/i18n.dart';
import '../../core/prefs.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/utils/platform.dart';
import '../../core/widgets/glass.dart';
import '../../data/session.dart';
import '../../models/store_settings.dart';
import '../printing/receipt_printer.dart';
import '../printing/win_printer_form.dart';
import 'settings_service.dart';

/// اختيار الطابعة لكل غرض ومعايرة مقاس الورق.
///
/// **الاختيار محلّي لكل جهاز**: لكل حاسوب طابعته، وحفظه في إعدادات المحل
/// المشتركة كان سيجعل هاتف عاملٍ يغيّر طابعة الصندوق.
class PrintersPage extends ConsumerStatefulWidget {
  const PrintersPage({super.key});

  @override
  ConsumerState<PrintersPage> createState() => _PrintersPageState();
}

class _PrintersPageState extends ConsumerState<PrintersPage> {
  String _status = '';

  static const _purposes = <({String id, String label, IconData icon})>[
    (id: PrintPurpose.receipt, label: 'الوصل', icon: Icons.receipt_long_outlined),
    (id: PrintPurpose.label, label: 'ملصق الشحن', icon: Icons.local_shipping_outlined),
    (id: PrintPurpose.barcode, label: 'تيكت الباركود', icon: Icons.qr_code_2),
    (id: PrintPurpose.files, label: 'ملفات الطباعة', icon: Icons.folder_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final printers = ref.watch(availablePrintersProvider);
    final settings = ref.watch(settingsValueProvider);

    return Scaffold(
      appBar: AppBar(title: Text(tr('الطابعات والمعايرة'))),
      body: printers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('${tr('تعذّر قراءة الطابعات')}\n$e',
                textAlign: TextAlign.center),
          ),
        ),
        data: (list) => ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final p in _purposes)
              _purposeCard(p.id, tr(p.label), p.icon, list),
            const SizedBox(height: 12),
            if (isWindows) _calibrationCard(settings),
            if (_status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: GlassCard(
                  child: Text(_status,
                      style: const TextStyle(fontSize: 13)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _purposeCard(
      String purpose, String label, IconData icon, List<Printer> list) {
    final current = AppPrefs.instance.printerFor(purpose);
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue:
                  list.any((p) => p.name == current) ? current : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: label, isDense: true),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(tr('نافذة الطباعة (اختيار عند كل مرّة)')),
                ),
                for (final p in list)
                  DropdownMenuItem(
                      value: p.name,
                      child: Text(p.name, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) async {
                await AppPrefs.instance.setPrinterFor(purpose, v ?? '');
                if (mounted) setState(() {});
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _calibrationCard(StoreSettings settings) => GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('معايرة مقاس الورق'),
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(
              // شرح صريح لأن الفشل هنا صامت لولا القياس.
              tr('الطابعة تتقدّم بمقدار الفورم المضبوط في درايفرها لا بمقدار '
                  'الصفحة المرسلة. الزرّ يضبط الفورم ثم **يقيسه** — نجاح '
                  'النداء وحده لا يُصدَّق.'),
              style: const TextStyle(color: Sem.inkSoft, fontSize: 11),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final w in receiptWidthsMm)
                  OutlinedButton(
                    onPressed: () => _calibrate(
                      PrintPurpose.receipt,
                      w,
                      // ارتفاع مرجعي للقياس؛ الوصل الحقيقي يُعاير بطوله
                      // المحسوب عند كل طباعة.
                      200,
                    ),
                    child: Text('${tr('وصل')} ${w.round()}مم'),
                  ),
                OutlinedButton(
                  onPressed: () => _calibrate(
                    PrintPurpose.barcode,
                    settings.labelWidthMm,
                    // 🔒 **الخطوة بين ملصقين** لا ارتفاع الملصق.
                    settings.labelPitchMm,
                  ),
                  child: Text(
                    '${tr('ملصق')} ${settings.labelWidthMm.round()}×'
                    '${settings.labelPitchMm.round()}مم',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(),
            _mmField(
              tr('عرض الملصق'),
              settings.labelWidthMm,
              (v) => {'labelWidthMm': v},
            ),
            _mmField(
              tr('ارتفاع الملصق'),
              settings.labelHeightMm,
              (v) => {'labelHeightMm': v},
            ),
            _mmField(
              tr('الخطوة بين ملصقين'),
              settings.labelPitchMm,
              (v) => {'labelPitchMm': v},
              helper: tr('المسافة من بداية ملصق إلى بداية الذي يليه'),
            ),
          ],
        ),
      );

  Widget _mmField(
    String label,
    double value,
    Map<String, dynamic> Function(double) build, {
    String? helper,
  }) =>
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 13)),
                  if (helper != null)
                    Text(helper,
                        style: const TextStyle(
                            color: Sem.inkSoft, fontSize: 11)),
                ],
              ),
            ),
            SizedBox(
              width: 100,
              child: TextFormField(
                initialValue: money(value),
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(
                    isDense: true, suffixText: 'مم'),
                onFieldSubmitted: (v) {
                  final parsed = parseNum(v);
                  if (parsed == null || parsed <= 0) return;
                  ref.read(settingsServiceProvider).patch(build(parsed));
                },
              ),
            ),
          ],
        ),
      );

  void _calibrate(String purpose, double widthMm, double heightMm) {
    final name = AppPrefs.instance.printerFor(purpose);
    if (name == null || name.isEmpty) {
      setState(() => _status = tr('اختر الطابعة أولاً'));
      return;
    }
    final result = setPrinterPaperSize(
      printerName: name,
      widthMm: widthMm,
      heightMm: heightMm,
    );
    setState(() {
      _status = result.ok
          // القياس هو الدليل — لا نجاح النداء.
          ? '${tr('مضبوط ومقيس')}: '
              '${result.measuredWidthMm.toStringAsFixed(1)}×'
              '${result.measuredHeightMm.toStringAsFixed(1)}مم'
          : result.message;
    });
  }
}
