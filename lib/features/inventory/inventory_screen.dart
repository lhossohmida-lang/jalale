import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/utils/platform.dart';
import '../../core/widgets/glass.dart';
import '../../data/repos.dart';
import '../../data/session.dart';
import '../../models/department.dart';
import '../../models/product.dart';
import '../../routes.dart';
import '../pos/scan_button.dart';
import '../shell/app_drawer.dart';
import 'product_editor.dart';

/// فلتر البطاقات العلوية.
enum StockFilter { none, out, low }

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  final _search = TextEditingController();
  String _query = '';
  String _type = '';

  /// القسم المفتوح. فارغ = شاشة بطاقات الأقسام (لم يُختَر قسم بعد).
  String _department = '';
  StockFilter _filter = StockFilter.none;
  bool _hideOut = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(productsProvider).value ?? const <Product>[];
    final settings = ref.watch(settingsValueProvider);
    final threshold = settings.lowStockThreshold;

    // 🔒 «نفد» و«قارب النفاد» **مجموعتان منفصلتان لا متداخلتان.**
    //
    // لو عُدّ النافد ضمن المقارب لظهر «قارب النفاد: 12» ثم فتحه صاحب المحل
    // فوجد 9 منها نافدة تماماً — فلا يطابق الرقمُ ما تراه العين، ويفقد
    // الثقة في البطاقتين معاً.
    final out = all.where((p) => p.isOut).toList();
    final low = all.where((p) => p.isLow(threshold)).toList();

    final departments = settings.departments;
    final inDepartment = _department.isNotEmpty;
    final current = settings.departmentById(_department);

    // بلا أقسام مضبوطة تُعرض المنتجات مباشرةً: إجبار محلٍّ صغير على إنشاء
    // قسمٍ قبل أن يضيف أول منتج عائقٌ بلا مقابل.
    final showCards = departments.isNotEmpty && !inDepartment;

    final visible = _apply(all, threshold);

    return SectionScaffold(
      title: inDepartment
          ? '${tr('المخزون')} — ${current?.name ?? tr('الكل')}'
          : tr('المخزون'),
      actions: [
        IconButton(
          tooltip: tr('استيراد منتجات'),
          icon: const Icon(Icons.upload_file_outlined),
          onPressed: () => context.go('${Routes.import}?kind=products'),
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showProductEditor(context, ref, null),
        icon: const Icon(Icons.add),
        label: Text(tr('إضافة منتج')),
      ),
      body: showCards
          ? _departmentCards(departments, all, threshold)
          : Column(
        children: [
          if (departments.isNotEmpty)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                child: TextButton.icon(
                  onPressed: () => setState(() {
                    _department = '';
                    _type = '';
                  }),
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: Text(tr('كل الأقسام')),
                ),
              ),
            ),
          _statsRow(out.length, low.length, all),
          _filters(_categoriesFor(current, settings), all),
          Expanded(
            child: visible.isEmpty
                ? EmptyState(tr('لا توجد منتجات مطابقة'),
                    icon: Icons.inventory_2_outlined)
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 90),
                    itemCount: visible.length,
                    itemBuilder: (context, i) => _ProductRow(
                      product: visible[i],
                      threshold: threshold,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// أصناف القسم المفتوح — أو كل الأصناف في بطاقة «الكل».
  List<String> _categoriesFor(Department? current, dynamic settings) {
    if (current != null) return current.categories;
    return (settings.allCategories as List<String>);
  }

  /// شاشة بطاقات الأقسام: أول ما يُفتح المخزون.
  ///
  /// بطاقة «الكل» أوّلاً دائماً: هي المخرج لمن لا يعرف في أي قسم وضع منتجه،
  /// ولمنتجاتٍ استُوردت قبل إنشاء الأقسام فبقيت بلا قسم.
  Widget _departmentCards(
    List<Department> departments,
    List<Product> all,
    int threshold,
  ) {
    final cards = <({String id, String name, String image, int count})>[
      (
        id: allDepartmentsId,
        name: tr('الكل'),
        image: '',
        count: all.length,
      ),
      for (final d in departments)
        (
          id: d.id,
          name: d.name,
          image: d.imageUrl,
          count: all.where((p) => p.department == d.id).length,
        ),
    ];

    return LayoutBuilder(
      builder: (context, box) {
        // التخطيط بالعرض فقط — انظر قاعدة نقطة البيع.
        final columns = (box.maxWidth / 190).floor().clamp(2, 6);
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            childAspectRatio: 0.95,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: cards.length,
          itemBuilder: (context, i) {
            final c = cards[i];
            return GlassCard(
              onTap: () => setState(() {
                _department = c.id;
                _type = '';
              }),
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: c.image.isEmpty
                          ? Container(
                              color: Sem.inkSoft.withValues(alpha: 0.1),
                              child: Icon(
                                c.id == allDepartmentsId
                                    ? Icons.apps
                                    : Icons.category_outlined,
                                size: 34,
                                color: Sem.inkSoft,
                              ),
                            )
                          : Image.network(
                              c.image,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.broken_image_outlined),
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    c.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  Text(
                    '${c.count} ${tr('منتج')}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  List<Product> _apply(List<Product> all, int threshold) {
    final q = _query.trim().toLowerCase();
    return all.where((p) {
      if (_hideOut && p.isOut) return false;
      if (_filter == StockFilter.out && !p.isOut) return false;
      if (_filter == StockFilter.low && !p.isLow(threshold)) return false;
      // بطاقة «الكل» تعرض كل شيء بما فيه ما لا قسم له.
      if (_department.isNotEmpty &&
          _department != allDepartmentsId &&
          p.department != _department) {
        return false;
      }
      if (_type.isNotEmpty && p.type != _type) return false;
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.barcode.contains(q) ||
          p.description.toLowerCase().contains(q);
    }).toList();
  }

  Widget _statsRow(int out, int low, List<Product> all) {
    final capital = all.fold<double>(0, (s, p) => s + p.stockCost);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
      child: Row(
        children: [
          StatCard(
            label: tr('نفد'),
            value: '$out',
            color: Sem.danger,
            icon: Icons.remove_shopping_cart_outlined,
            selected: _filter == StockFilter.out,
            onTap: () => setState(() {
              _filter =
                  _filter == StockFilter.out ? StockFilter.none : StockFilter.out;
              // فلترة «نفد» مع إخفاء النافد تُظهر قائمة فارغة دائماً —
              // فيُلغى الإخفاء تلقائياً بدل أن يحتار المستخدم.
              if (_filter == StockFilter.out) _hideOut = false;
            }),
          ),
          const SizedBox(width: 8),
          StatCard(
            label: tr('قارب النفاد'),
            value: '$low',
            color: Sem.warning,
            icon: Icons.warning_amber_outlined,
            selected: _filter == StockFilter.low,
            onTap: () => setState(() {
              _filter =
                  _filter == StockFilter.low ? StockFilter.none : StockFilter.low;
            }),
          ),
          const SizedBox(width: 8),
          StatCard(
            label: tr('منتجات'),
            value: '${all.length}',
            icon: Icons.inventory_2_outlined,
          ),
          const SizedBox(width: 8),
          StatCard(
            label: tr('رأس المال'),
            value: money(capital),
            color: Sem.success,
            icon: Icons.account_balance_outlined,
          ),
        ],
      ),
    );
  }

  Widget _filters(List<String> types, List<Product> all) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      hintText: tr('بحث بالاسم أو الباركود'),
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                const SizedBox(width: 8),
                if (isMobile)
                  ScanButton(
                    onCode: (code) {
                      _search.text = code;
                      setState(() => _query = code);
                    },
                  ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(tr('إخفاء ما نفد')),
                  selected: _hideOut,
                  onSelected: (v) => setState(() {
                    _hideOut = v;
                    if (v && _filter == StockFilter.out) {
                      _filter = StockFilter.none;
                    }
                  }),
                ),
              ],
            ),
            if (types.isNotEmpty) ...[
              const SizedBox(height: 6),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: ChoiceChip(
                        label: Text(tr('الكل')),
                        selected: _type.isEmpty,
                        onSelected: (_) => setState(() => _type = ''),
                      ),
                    ),
                    for (final t in types)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: ChoiceChip(
                          label: Text('$t (${all.where((p) => p.type == t).length})'),
                          selected: _type == t,
                          onSelected: (_) => setState(() => _type = t),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
}

class _ProductRow extends ConsumerWidget {
  const _ProductRow({required this.product, required this.threshold});

  final Product product;
  final int threshold;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final out = product.isOut;
    final low = product.isLow(threshold);
    final margin = product.profitPerUnit;

    // GlassCard بلا ضباب — قائمة متمرّرة.
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 8),
      onTap: () => showProductEditor(context, ref, product),
      borderColor: out
          ? Sem.danger.withValues(alpha: 0.55)
          : low
              ? Sem.warning.withValues(alpha: 0.55)
              : null,
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 52,
              height: 52,
              child: product.images.isEmpty
                  ? Icon(Icons.image_outlined,
                      color: Sem.inkSoft.withValues(alpha: 0.4))
                  : Image.network(
                      product.images.first,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_outlined),
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                    if (product.publishedToStore)
                      const Icon(Icons.public, size: 15, color: Sem.success),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      money(product.salePrice),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      // الهامش بجانب السعر: هامش سالب يُرى في نصف ثانية
                      // بدل أن يُكتشف بعد أسبوع من البيع بالخسارة.
                      '${tr('الربح')} ${money(margin)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: margin < 0 ? Sem.danger : Sem.inkSoft,
                        fontWeight:
                            margin < 0 ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    if (product.type.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(product.type,
                          style: const TextStyle(
                              fontSize: 11, color: Sem.inkSoft)),
                    ],
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${product.quantity}',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: out ? Sem.danger : (low ? Sem.warning : Sem.ink),
                ),
              ),
              Text(
                out ? tr('نفد') : (low ? tr('قارب النفاد') : ''),
                style: TextStyle(
                  fontSize: 11,
                  color: out ? Sem.danger : Sem.warning,
                ),
              ),
            ],
          ),
          IconButton(
            tooltip: tr('طباعة تيكت باركود'),
            icon: const Icon(Icons.qr_code_2_outlined),
            onPressed: product.barcode.isEmpty
                ? null
                : () => showBarcodeTicketDialog(context, ref, product),
          ),
        ],
      ),
    );
  }
}
