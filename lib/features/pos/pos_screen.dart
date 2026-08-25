import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/utils/platform.dart';
import '../../core/widgets/glass.dart';
import '../../data/repos.dart';
import '../../data/session.dart';
import '../../models/product.dart';
import '../printing/print_files_button.dart';
import '../printing/receipt_printer.dart';
import 'cart.dart';
import 'held_carts_sheet.dart';
import 'notifications_button.dart';
import 'payment_dialog.dart';
import 'sale_service.dart';
import '../shell/app_drawer.dart';
import 'scan_button.dart';

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';
  String _typeFilter = '';

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  List<Product> _filtered(List<Product> all) {
    final q = _query.trim().toLowerCase();
    return all.where((p) {
      if (_typeFilter.isNotEmpty && p.type != _typeFilter) return false;
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.barcode.toLowerCase() == q ||
          p.barcode.toLowerCase().contains(q);
    }).toList();
  }

  /// بحث الباركود: تطابق تامّ يضيف المنتج فوراً ويُفرِّغ الحقل.
  /// هذا هو سلوك القارئ السلكي — يكتب الرقم ثم Enter.
  void _submitSearch(List<Product> all) {
    final q = _search.text.trim();
    if (q.isEmpty) return;
    final exact = all.where((p) => p.barcode == q).firstOrNull;
    if (exact != null) {
      ref.read(cartProvider.notifier).add(exact);
      _search.clear();
      setState(() => _query = '');
      return;
    }
    // لا تطابق تامّ: يبقى النصّ فيتصفّح البائع النتائج.
    setState(() => _query = q);
  }

  Future<void> _checkout({required bool print}) async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;
    final result = ref.read(saleServiceProvider).sellCash(cart: cart);
    ref.read(cartProvider.notifier).clear();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${tr('تم البيع')} — ${money2(result.sale.total)}'),
        backgroundColor: Sem.success,
      ),
    );
    if (print) {
      await ref.read(receiptPrinterProvider).printReceipt(result.sale);
    }
  }

  /// معالج الاختصارات على الحاسوب.
  ///
  /// موضعه في **Focus جدّ يلفّ الشاشة كلّها بـ `canRequestFocus: false`**:
  /// العقدة لا تأخذ التركيز أبداً (فلا تسرقه من حقل البحث) لكن أحداث المفاتيح
  /// تصعد إليها من أيّ عنصر مركَّز عليه — فتعمل الاختصارات أينما كان التركيز.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!isDesktop || event is! KeyDownEvent) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _search.clear();
      setState(() => _query = '');
      return KeyEventResult.handled;
    }

    final cart = ref.read(cartProvider);

    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      // **الاستثناء**: إن كان في حقل البحث نصّ فـ Enter للبحث لا للبيع —
      // القارئ السلكي يُنهي كل مسحة بـ Enter، ولو باع لكانت كل مسحة بيعة.
      if (_search.text.trim().isNotEmpty) {
        _submitSearch(ref.read(productsProvider).value ?? const []);
        return KeyEventResult.handled;
      }
      if (cart.isEmpty) return KeyEventResult.ignored;
      _checkout(print: false);
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.space) {
      // المسافة داخل حقل نصّي تعني مسافة لا بيعاً.
      if (_searchFocus.hasFocus) return KeyEventResult.ignored;
      if (cart.isEmpty) return KeyEventResult.ignored;
      _checkout(print: true);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final settings = ref.watch(settingsValueProvider);
    final filtered = _filtered(products);

    // ⚠️ **التخطيط بالعرض فقط.**
    //
    // العطب الذي يمنعه هذا: فتح لوحة المفاتيح على الهاتف يُنقص **الارتفاع**
    // لا العرض. قرار تخطيط مبني على الارتفاع كان يقلب الشاشة من عمودين إلى
    // عمود مع كل ضغطة على حقل البحث — فترتجف الواجهة ويختفي زرّ الدفع
    // تحت لوحة المفاتيح.
    final wide = MediaQuery.sizeOf(context).width >= 900;

    return Focus(
      autofocus: true,
      canRequestFocus: false,
      onKeyEvent: _onKey,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('نقطة البيع')),
          actions: const [
            NotificationsButton(),
            PrintFilesButton(),
            SizedBox(width: 6),
          ],
        ),
        drawer: const AppDrawer(),
        body: Column(
          children: [
            _searchBar(products, settings.allCategories),
            Expanded(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 3, child: _productGrid(filtered)),
                        SizedBox(
                          width: 380,
                          child: _CartPanel(onCheckout: _checkout),
                        ),
                      ],
                    )
                  : _productGrid(filtered),
            ),
          ],
        ),
        bottomNavigationBar:
            wide ? null : _NarrowCartBar(onCheckout: _checkout),
      ),
    );
  }

  Widget _searchBar(List<Product> all, List<String> types) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    focusNode: _searchFocus,
                    autofocus: isDesktop,
                    decoration: InputDecoration(
                      hintText: tr('بحث بالاسم أو الباركود'),
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                _search.clear();
                                setState(() => _query = '');
                              },
                            ),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                    onSubmitted: (_) => _submitSearch(all),
                  ),
                ),
                const SizedBox(width: 8),
                // الكاميرا للهاتف فقط — على الحاسوب القارئ السلكي.
                if (isMobile)
                  ScanButton(
                    onCode: (code) {
                      _search.text = code;
                      _submitSearch(all);
                    },
                  ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: tr('سلة معلّقة'),
                  icon: const Icon(Icons.pause_circle_outline),
                  onPressed: () => showHeldCartsSheet(context, ref),
                ),
              ],
            ),
            if (types.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _typeChip('', tr('الكل')),
                    for (final t in types) _typeChip(t, t),
                  ],
                ),
              ),
            ],
          ],
        ),
      );

  Widget _typeChip(String value, String label) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 6),
        child: ChoiceChip(
          label: Text(label),
          selected: _typeFilter == value,
          onSelected: (_) => setState(() => _typeFilter = value),
        ),
      );

  Widget _productGrid(List<Product> items) {
    if (items.isEmpty) {
      return EmptyState(tr('لا توجد منتجات مطابقة'),
          icon: Icons.inventory_2_outlined);
    }
    return LayoutBuilder(
      builder: (context, box) {
        final columns = (box.maxWidth / 200).floor().clamp(2, 8);
        return GridView.builder(
          padding: const EdgeInsets.all(10),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            childAspectRatio: 1.15,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: items.length,
          itemBuilder: (context, i) => _ProductTile(
            product: items[i],
            onTap: () => ref.read(cartProvider.notifier).add(items[i]),
          ),
        );
      },
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({required this.product, required this.onTap});
  final Product product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final out = product.isOut;
    // GlassCard بلا ضباب — هذه بطاقة داخل قائمة متمرّرة.
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(10),
      borderColor: out ? Sem.danger.withValues(alpha: 0.5) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: product.images.isEmpty
                ? Icon(Icons.image_outlined,
                    color: Sem.inkSoft.withValues(alpha: 0.4), size: 34)
                : ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      product.images.first,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_outlined),
                    ),
                  ),
          ),
          const SizedBox(height: 6),
          Text(
            product.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                money(product.salePrice),
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 14),
              ),
              Text(
                '${product.quantity}',
                style: TextStyle(
                  color: out ? Sem.danger : Sem.inkSoft,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// لوحة السلّة على الشاشات العريضة.
class _CartPanel extends ConsumerWidget {
  const _CartPanel({required this.onCheckout});
  final Future<void> Function({required bool print}) onCheckout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final notifier = ref.read(cartProvider.notifier);

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 4, 10, 10),
      // GlassPanel بضباب: هذه طبقة ساكنة لا تتمرّر ككل، فالضباب فيها مقبول.
      child: GlassPanel(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Text(
                  tr('السلة'),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                if (!cart.isEmpty)
                  TextButton.icon(
                    onPressed: notifier.clear,
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: Text(tr('تفريغ')),
                  ),
              ],
            ),
            const Divider(),
            Expanded(
              child: cart.isEmpty
                  ? EmptyState(tr('السلة فارغة'),
                      icon: Icons.shopping_cart_outlined)
                  : ListView.builder(
                      itemCount: cart.lines.length,
                      itemBuilder: (context, i) => _CartLineTile(index: i),
                    ),
            ),
            const Divider(),
            _CartTotals(onCheckout: onCheckout),
          ],
        ),
      ),
    );
  }
}

class _CartLineTile extends ConsumerWidget {
  const _CartLineTile({required this.index});
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    if (index >= cart.lines.length) return const SizedBox.shrink();
    final line = cart.lines[index];
    final n = ref.read(cartProvider.notifier);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  '${money(line.unitPrice)} × ${line.quantity}',
                  style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove_circle_outline, size: 20),
            onPressed: () => n.setQuantity(index, line.quantity - 1),
          ),
          Text('${line.quantity}',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_circle_outline, size: 20),
            onPressed: () => n.setQuantity(index, line.quantity + 1),
          ),
          SizedBox(
            width: 74,
            child: Text(
              money(line.lineTotal),
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

class _CartTotals extends ConsumerWidget {
  const _CartTotals({required this.onCheckout});
  final Future<void> Function({required bool print}) onCheckout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    return Column(
      children: [
        if (cart.discountValue > 0)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(tr('خصم'), style: const TextStyle(color: Sem.inkSoft)),
              Text('- ${money(cart.discountValue)}',
                  style: const TextStyle(color: Sem.warning)),
            ],
          ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(tr('الإجمالي'),
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
            Text(
              money2(cart.total),
              style: const TextStyle(
                  fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: cart.isEmpty
                    ? null
                    : () => showPaymentDialog(context, ref),
                icon: const Icon(Icons.payments_outlined),
                label: Text(tr('الدفع')),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: tr('بيع نقدي مع طباعة'),
              onPressed:
                  cart.isEmpty ? null : () => onCheckout(print: true),
              icon: const Icon(Icons.print_outlined),
            ),
          ],
        ),
        if (isDesktop)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              tr('Enter بيع • Space بيع مع طباعة • Esc تفريغ البحث'),
              style: const TextStyle(color: Sem.inkSoft, fontSize: 11),
            ),
          ),
      ],
    );
  }
}

/// شريط السلّة على الشاشات الضيّقة (الهاتف).
class _NarrowCartBar extends ConsumerWidget {
  const _NarrowCartBar({required this.onCheckout});
  final Future<void> Function({required bool print}) onCheckout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    if (cart.isEmpty) return const SizedBox.shrink();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: GlassPanel(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              IconButton(
                icon: Badge(
                  label: Text('${cart.pieces}'),
                  child: const Icon(Icons.shopping_cart_outlined),
                ),
                onPressed: () => _showCartSheet(context),
              ),
              Expanded(
                child: Text(
                  money2(cart.total),
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              ElevatedButton(
                onPressed: () => showPaymentDialog(context, ref),
                child: Text(tr('الدفع')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCartSheet(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) => SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.7,
          child: _CartPanel(onCheckout: onCheckout),
        ),
      );
}
