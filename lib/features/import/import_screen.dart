import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/widgets/glass.dart';
import '../../data/repos.dart';
import '../../data/session.dart';
import '../../models/product.dart';
import '../../models/supplier.dart';
import '../shell/app_drawer.dart';
import 'xlsx_reader.dart';

/// أنواع الاستيراد الثلاثة.
///
/// 🔒 **لكل نوع بابٌ ظاهر في شاشته** (زرّ في المخزون، وآخر في الموردين،
/// وثالث في الكريديات) يفتح هذه الشاشة على نوعه.
///
/// العطب الذي يعالجه ذلك: الشاشة كانت تدعم الأنواع الثلاثة من البداية، لكن
/// مدخلها الوحيد كان في المخزون باسم «استيراد منتجات» — فبدا للمستخدم أن
/// استيراد الموردين والكريديات **غير موجود أصلاً**. ميزةٌ مكتملة لا يعرف
/// أحدٌ بوجودها هي ميزةٌ غير موجودة.
enum ImportKind {
  products('products', 'منتجات'),
  suppliers('suppliers', 'موردون');

  const ImportKind(this.id, this.arabicName);
  final String id;
  final String arabicName;

  static ImportKind byId(String? id) {
    for (final k in ImportKind.values) {
      if (k.id == id) return k;
    }
    return ImportKind.products;
  }
}

/// سياسة التكرار حين يوجد سجلّ بنفس المفتاح.
enum DuplicatePolicy { skip, update }

/// صفّ قُرئ من الملف مع نتيجة تحليله.
class ParsedRow {
  ParsedRow(this.rowNumber, this.values, {this.error});

  /// رقم الصفّ **كما يراه المستخدم في Excel** (يبدأ من 1 ويشمل الرأس).
  final int rowNumber;
  final Map<String, String> values;

  /// رسالة عربية تذكر رقم الصفّ والقيمة — أو null إن كان الصفّ سليماً.
  final String? error;

  bool get ok => error == null;
}

const _productSynonyms = <String, List<String>>{
  'name': ['الاسم', 'اسم المنتج', 'المنتج', 'name', 'product', 'designation'],
  'description': ['الوصف', 'description'],
  'purchasePrice': [
    'سعر الشراء', 'الشراء', 'التكلفة', 'purchase price', 'cost', 'achat',
  ],
  'salePrice': [
    'سعر البيع', 'البيع', 'السعر', 'sale price', 'price', 'prix', 'vente',
  ],
  'quantity': ['الكمية', 'الكميه', 'quantity', 'qty', 'stock'],
  'type': ['النوع', 'الصنف', 'type', 'category'],
  'barcode': ['الباركود', 'باركود', 'barcode', 'code'],
};

const _supplierSynonyms = <String, List<String>>{
  'name': ['الاسم', 'اسم المورد', 'المورد', 'name', 'supplier', 'fournisseur'],
  'phone': ['الهاتف', 'الرقم', 'phone', 'tel', 'telephone'],
  'address': ['العنوان', 'address', 'adresse'],
  'balance': ['الرصيد', 'الدين', 'الباقي', 'balance', 'solde'],
  'note': ['ملاحظة', 'ملاحظات', 'note', 'remarque'],
};


Map<String, List<String>> synonymsFor(ImportKind kind) => switch (kind) {
      ImportKind.products => _productSynonyms,
      ImportKind.suppliers => _supplierSynonyms,
    };

/// يحلّل جدولاً إلى صفوف مفهرسة بأسماء الحقول.
///
/// 🔒 **صفّ خاطئ لا يُفشل الملف كلّه** — يُسجَّل خطؤه ويستمرّ الباقي.
/// ملف فيه 300 صفّ وواحدٌ معطوب يجب أن يستورد 299 لا صفراً.
List<ParsedRow> parseTable(SheetTable table, ImportKind kind) {
  if (table.isEmpty) return const [];

  final synonyms = synonymsFor(kind);
  final header = table.rows.first;
  final columns = <int, String>{};
  for (var i = 0; i < header.length; i++) {
    final field = matchHeader(header[i], synonyms);
    if (field != null) columns[i] = field;
  }

  if (!columns.values.contains('name')) {
    return [
      ParsedRow(1, const {},
          error: 'لم يُعثَر على عمود الاسم في رأس الملف'),
    ];
  }

  final out = <ParsedRow>[];
  for (var r = 1; r < table.rows.length; r++) {
    final row = table.rows[r];
    if (row.every((c) => c.trim().isEmpty)) continue;

    final values = <String, String>{};
    for (final entry in columns.entries) {
      if (entry.key < row.length) {
        values[entry.value] = row[entry.key].trim();
      }
    }

    final rowNumber = r + 1;
    final name = values['name'] ?? '';
    if (name.isEmpty) {
      out.add(ParsedRow(rowNumber, values,
          error: 'الصف $rowNumber: الاسم فارغ'));
      continue;
    }

    // التحقّق من الأرقام يذكر **رقم الصفّ والقيمة** معاً — رسالة «قيمة غير
    // صالحة» بلا موقعها تجعل المستخدم يفتّش 300 صفّ بيده.
    String? numberError;
    for (final field in const ['purchasePrice', 'salePrice', 'quantity',
      'balance', 'amount']) {
      final raw = values[field];
      if (raw == null || raw.isEmpty) continue;
      if (cellNumber(raw) == null) {
        numberError = 'الصف $rowNumber: «$raw» ليس رقماً صالحاً';
        break;
      }
    }

    out.add(ParsedRow(rowNumber, values, error: numberError));
  }
  return out;
}

class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key, this.initialKind = ImportKind.products});

  final ImportKind initialKind;

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  late ImportKind _kind = widget.initialKind;
  DuplicatePolicy _policy = DuplicatePolicy.skip;
  List<ParsedRow> _rows = const [];
  String _fileName = '';
  bool _busy = false;
  String _status = '';

  Future<void> _pick() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'csv'],
    );
    final file = picked?.files.firstOrNull;
    if (file == null) return;

    setState(() {
      _busy = true;
      _status = '';
    });
    try {
      final bytes = file.bytes ?? Uint8List(0);
      final table = file.name.toLowerCase().endsWith('.csv')
          // utf8 مع allowMalformed: ملفات CSV من Excel عربي قد تحمل بايتات
          // غير صالحة، وإسقاط الملف كلّه بسببها مبالغة.
          ? readCsv(utf8.decode(bytes, allowMalformed: true))
          : readXlsx(bytes);
      setState(() {
        _rows = parseTable(table, _kind);
        _fileName = file.name;
      });
    } catch (e) {
      setState(() => _status = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final good = _rows.where((r) => r.ok).length;
    final bad = _rows.length - good;

    return SectionScaffold(
      title: tr('الاستيراد'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<ImportKind>(
                    segments: [
                      for (final k in ImportKind.values)
                        ButtonSegment(
                            value: k, label: Text(tr(k.arabicName))),
                    ],
                    selected: {_kind},
                    onSelectionChanged: (s) => setState(() {
                      _kind = s.first;
                      _rows = const [];
                      _fileName = '';
                    }),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${tr('الأعمدة المقبولة')}: '
                    '${synonymsFor(_kind).values.map((v) => v.first).join('، ')}',
                    style: const TextStyle(color: Sem.inkSoft, fontSize: 11),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : _pick,
                          icon: const Icon(Icons.folder_open_outlined),
                          label: Text(
                            _fileName.isEmpty
                                ? tr('اختر ملف xlsx أو csv')
                                : _fileName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(tr('عند التكرار'),
                            style: const TextStyle(fontSize: 13)),
                      ),
                      SegmentedButton<DuplicatePolicy>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(
                              value: DuplicatePolicy.skip,
                              label: Text(tr('تخطٍّ'))),
                          ButtonSegment(
                              value: DuplicatePolicy.update,
                              label: Text(tr('تحديث'))),
                        ],
                        selected: {_policy},
                        onSelectionChanged: (s) =>
                            setState(() => _policy = s.first),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_rows.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  StatCard(
                    label: tr('صفوف سليمة'),
                    value: '$good',
                    color: Sem.success,
                    icon: Icons.check_circle_outline,
                  ),
                  const SizedBox(width: 8),
                  if (bad > 0)
                    StatCard(
                      label: tr('صفوف بها خطأ'),
                      value: '$bad',
                      color: Sem.danger,
                      icon: Icons.error_outline,
                    ),
                ],
              ),
            ),
          if (_status.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_status,
                  style: const TextStyle(color: Sem.danger)),
            ),
          Expanded(
            child: _rows.isEmpty
                ? EmptyState(tr('اختر ملفاً لعرض محتواه قبل الاستيراد'),
                    icon: Icons.upload_file_outlined)
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
                    itemCount: _rows.length,
                    itemBuilder: (context, i) {
                      final r = _rows[i];
                      return GlassCard(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        borderColor: r.ok
                            ? null
                            : Sem.danger.withValues(alpha: 0.6),
                        child: Row(
                          children: [
                            Icon(
                              r.ok
                                  ? Icons.check_circle_outline
                                  : Icons.error_outline,
                              size: 18,
                              color: r.ok ? Sem.success : Sem.danger,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                r.ok
                                    ? r.values.entries
                                        .map((e) => e.value)
                                        .where((v) => v.isNotEmpty)
                                        .join(' • ')
                                    : r.error!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: r.ok ? null : Sem.danger,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: (_rows.isEmpty || good == 0)
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _import,
              icon: const Icon(Icons.download_done),
              label: Text(trf('استيراد {0} صفّاً', [good])),
            ),
    );
  }

  Future<void> _import() async {
    final refs = ref.read(refsProvider);
    if (refs == null) return;
    final actor = ref.read(actorProvider);

    setState(() {
      _busy = true;
      _status = '';
    });

    var added = 0;
    var updated = 0;
    var skipped = 0;

    try {
      final good = _rows.where((r) => r.ok).toList();

      // الكتابة على دفعات: حدّ Firestore 500 عملية لكل دفعة.
      for (var start = 0; start < good.length; start += 300) {
        final batch = FirebaseFirestore.instance.batch();
        for (final row in good.skip(start).take(300)) {
          final name = row.values['name']!;
          switch (_kind) {
            case ImportKind.products:
              final existing = (ref.read(productsProvider).value ?? const [])
                  .where((p) => p.name == name)
                  .firstOrNull;
              if (existing != null && _policy == DuplicatePolicy.skip) {
                skipped++;
                continue;
              }
              final doc = existing == null
                  ? refs.products.doc()
                  : refs.products.doc(existing.id);
              batch.set(
                doc,
                Product(
                  id: doc.id,
                  name: name,
                  description: row.values['description'] ?? '',
                  purchasePrice:
                      cellNumber(row.values['purchasePrice'] ?? '') ?? 0,
                  salePrice: cellNumber(row.values['salePrice'] ?? '') ?? 0,
                  quantity:
                      (cellNumber(row.values['quantity'] ?? '') ?? 0).round(),
                  type: row.values['type'] ?? '',
                  barcode: row.values['barcode'] ?? '',
                  createdAt: existing?.createdAt ?? DateTime.now(),
                ).toMap(),
                SetOptions(merge: true),
              );
              existing == null ? added++ : updated++;

            case ImportKind.suppliers:
              final existing = (ref.read(suppliersProvider).value ?? const [])
                  .where((s) => s.name == name)
                  .firstOrNull;
              if (existing != null && _policy == DuplicatePolicy.skip) {
                skipped++;
                continue;
              }
              final doc = existing == null
                  ? refs.suppliers.doc()
                  : refs.suppliers.doc(existing.id);
              final balance = cellNumber(row.values['balance'] ?? '') ?? 0;
              batch.set(
                doc,
                Supplier(
                  id: doc.id,
                  name: name,
                  phone: row.values['phone'] ?? '',
                  address: row.values['address'] ?? '',
                  note: row.values['note'] ?? '',
                  createdAt: existing?.createdAt ?? DateTime.now(),
                  entries: [
                    if (balance > 0)
                      SupplierEntry(
                        id: doc.id,
                        amount: balance,
                        date: DateTime.now(),
                        isPayment: false,
                        // الملاحظة تبقى عربية دائماً — بيانات مخزَّنة لا تُترجم.
                        note: 'رصيد افتتاحي من الاستيراد',
                        createdBy: actor.uid,
                        createdByName: actor.name,
                      ),
                  ],
                ).toMap(),
                SetOptions(merge: true),
              );
              existing == null ? added++ : updated++;

          }
        }
        await batch.commit();
      }

      if (mounted) {
        setState(() {
          _status = trf('أُضيف {0} • حُدِّث {1} • تُخطّي {2}',
              [added, updated, skipped]);
          _rows = const [];
          _fileName = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _status = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
