import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/product.dart';
import '../../models/sale.dart';

/// سطر في السلّة قبل أن يصير سطر فاتورة.
class CartLine {
  const CartLine({
    required this.product,
    this.quantity = 1,
    this.size = '',
    this.color = '',
    this.priceOverride,
  });

  final Product product;
  final int quantity;
  final String size;
  final String color;

  /// سعر يدوي لهذا السطر — يغلب سعر المنتج وخصم VIP.
  final double? priceOverride;

  double get unitPrice => priceOverride ?? product.salePrice;
  double get lineTotal => unitPrice * quantity;

  CartLine copyWith({
    int? quantity,
    String? size,
    String? color,
    double? priceOverride,
    bool clearOverride = false,
  }) =>
      CartLine(
        product: product,
        quantity: quantity ?? this.quantity,
        size: size ?? this.size,
        color: color ?? this.color,
        priceOverride:
            clearOverride ? null : (priceOverride ?? this.priceOverride),
      );

  SaleItem toSaleItem(double discountPercent) {
    // الخصم لا يُطبَّق على السطر ذي السعر اليدوي: من كتب سعراً بيده قصده.
    final price = priceOverride ?? product.salePrice * (1 - discountPercent / 100);
    return SaleItem(
      productId: product.id,
      name: product.name,
      quantity: quantity,
      unitPrice: price,
      // 🔒 تكلفة الوحدة تُنسخ **لحظة البيع**: تغيير سعر الشراء غداً يجب ألّا
      // يعيد كتابة فائدة فواتير الأمس.
      unitCost: product.purchasePrice,
      size: size,
      color: color,
      barcode: product.barcode,
    );
  }
}

class CartState {
  const CartState({
    this.lines = const [],
    this.discountPercent = 0,
    this.customerId = '',
    this.customerName = '',
  });

  final List<CartLine> lines;

  /// نسبة الخصم المطبّقة على السلّة كلّها (خصم VIP أو يدوي).
  final double discountPercent;
  final String customerId;
  final String customerName;

  bool get isEmpty => lines.isEmpty;
  int get pieces => lines.fold<int>(0, (s, l) => s + l.quantity);

  /// المجموع قبل الخصم.
  double get subtotal => lines.fold<double>(0, (s, l) => s + l.lineTotal);

  /// قيمة الخصم — السطور ذات السعر اليدوي معفاة منه.
  double get discountValue => lines
      .where((l) => l.priceOverride == null)
      .fold<double>(0, (s, l) => s + l.lineTotal * discountPercent / 100);

  double get total => subtotal - discountValue;
}

class CartNotifier extends Notifier<CartState> {
  @override
  CartState build() => const CartState();

  /// إضافة منتج. المنتج الموجود بنفس المقاس واللون يزيد كمّيةً لا سطراً
  /// جديداً — سطران متطابقان في وصل واحد يربكان الزبون.
  void add(Product p, {String size = '', String color = ''}) {
    final i = state.lines.indexWhere((l) =>
        l.product.id == p.id &&
        l.size == size &&
        l.color == color &&
        l.priceOverride == null);
    if (i >= 0) {
      final lines = [...state.lines];
      lines[i] = lines[i].copyWith(quantity: lines[i].quantity + 1);
      state = _with(lines);
    } else {
      state = _with([
        ...state.lines,
        CartLine(product: p, size: size, color: color),
      ]);
    }
  }

  void setQuantity(int index, int q) {
    if (index < 0 || index >= state.lines.length) return;
    if (q <= 0) {
      remove(index);
      return;
    }
    final lines = [...state.lines];
    lines[index] = lines[index].copyWith(quantity: q);
    state = _with(lines);
  }

  void setPrice(int index, double? price) {
    if (index < 0 || index >= state.lines.length) return;
    final lines = [...state.lines];
    lines[index] = price == null
        ? lines[index].copyWith(clearOverride: true)
        : lines[index].copyWith(priceOverride: price);
    state = _with(lines);
  }

  void setLineVariant(int index, {String? size, String? color}) {
    if (index < 0 || index >= state.lines.length) return;
    final lines = [...state.lines];
    lines[index] = lines[index].copyWith(size: size, color: color);
    state = _with(lines);
  }

  void remove(int index) {
    if (index < 0 || index >= state.lines.length) return;
    state = _with([...state.lines]..removeAt(index));
  }

  void setDiscount(double percent) => state = CartState(
        lines: state.lines,
        discountPercent: percent.clamp(0, 100),
        customerId: state.customerId,
        customerName: state.customerName,
      );

  void setCustomer(String id, String name) => state = CartState(
        lines: state.lines,
        discountPercent: state.discountPercent,
        customerId: id,
        customerName: name,
      );

  void clear() => state = const CartState();

  void loadFrom(HeldCart held, List<Product> catalog) {
    final lines = <CartLine>[];
    for (final item in held.items) {
      final p = catalog.where((x) => x.id == item.productId).firstOrNull;
      if (p == null) continue;
      lines.add(CartLine(
        product: p,
        quantity: item.quantity,
        size: item.size,
        color: item.color,
        // السعر المحفوظ يُستعاد كسعر يدوي: سلّة عُلّقت أمس بسعر أمس يجب أن
        // تُستأنف بذلك السعر لا بسعر اليوم الذي قد يكون تغيّر.
        priceOverride: item.unitPrice,
      ));
    }
    state = CartState(lines: lines, discountPercent: held.discount);
  }

  CartState _with(List<CartLine> lines) => CartState(
        lines: lines,
        discountPercent: state.discountPercent,
        customerId: state.customerId,
        customerName: state.customerName,
      );
}

final cartProvider = NotifierProvider<CartNotifier, CartState>(CartNotifier.new);
