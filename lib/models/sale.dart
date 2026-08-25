import 'dart:math' as math;

import 'convert.dart';

/// طريقة الدفع. **الفرق الجوهري في هذا التطبيق** عن نقطة بيع عادية.
enum PaymentMode {
  cash('cash', 'كاش'),
  installment('installment', 'بالتقسيط');

  const PaymentMode(this.id, this.arabicName);
  final String id;
  final String arabicName;

  static PaymentMode byId(String id) =>
      id == 'installment' ? PaymentMode.installment : PaymentMode.cash;
}

/// سطر في الفاتورة. الأسعار تُنسخ لحظة البيع ولا تُقرأ من المنتج لاحقاً:
/// تغيير سعر منتج بعد شهر يجب ألّا يعيد كتابة تاريخ الفواتير.
class SaleItem {
  const SaleItem({
    required this.productId,
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.unitCost,
    this.size = '',
    this.color = '',
    this.barcode = '',
  });

  final String productId;
  final String name;
  final int quantity;

  /// سعر البيع للوحدة **بعد الخصم** إن وُجد.
  final double unitPrice;

  /// سعر الشراء لحظة البيع — منه تُحسب تكلفة المبيعات والفائدة.
  final double unitCost;
  final String size;
  final String color;
  final String barcode;

  double get lineTotal => unitPrice * quantity;
  double get lineCost => unitCost * quantity;
  double get lineProfit => lineTotal - lineCost;

  factory SaleItem.fromMap(Map<String, dynamic> m) => SaleItem(
        productId: strOf(m['productId']),
        name: strOf(m['name']),
        quantity: intOf(m['quantity'], 1),
        unitPrice: numOf(m['unitPrice']),
        unitCost: numOf(m['unitCost']),
        size: strOf(m['size']),
        color: strOf(m['color']),
        barcode: strOf(m['barcode']),
      );

  Map<String, dynamic> toMap() => {
        'productId': productId,
        'name': name,
        'quantity': quantity,
        'unitPrice': unitPrice,
        'unitCost': unitCost,
        'size': size,
        'color': color,
        'barcode': barcode,
      };
}

class Sale {
  const Sale({
    required this.id,
    required this.items,
    required this.total,
    required this.date,
    this.mode = PaymentMode.cash,
    this.discount = 0,
    this.paidAmountOrNull,
    this.customerId = '',
    this.customerName = '',
    this.installmentAccountId = '',
    this.number = 0,
    this.createdBy = '',
    this.createdByName = '',
    this.note = '',
  });


  final String id;
  final List<SaleItem> items;

  /// المجموع المقبوض. في التقسيط هذا هو **السعر بالتقسيط** لا الكاش —
  /// لأن الفاتورة تُوثّق ما التزم به الزبون.
  final double total;
  final DateTime date;
  final PaymentMode mode;
  final double discount;

  /// المدفوع فعلاً. **افتراضه = [total]** (بيع نقدي مسدَّد).
  ///
  /// الافتراض مقصود: الغالبية العظمى من الفواتير نقدية مدفوعة كاملةً،
  /// وإجبار كل موضع في الكود على تمريره كان سينتج أصفاراً منسيّة تُظهر كل
  /// بيعة نقدية كأنها دين.
  /// null يعني «لم يُذكر» ⇒ مدفوع بالكامل. لا تقرأه مباشرةً — استعمل
  /// [paidAmount].
  final double? paidAmountOrNull;
  double get paidAmount => paidAmountOrNull ?? total;

  /// ما في ذمّة الزبون.
  double get remaining => math.max(0, total - paidAmount);
  final String customerId;
  final String customerName;

  /// يربط الفاتورة بحساب التقسيط. فارغ في البيع الكاش.
  final String installmentAccountId;
  final int number;

  /// **من نفّذ البيعة** — يُكتب لحظة الإنشاء لا يُستنتج لاحقاً (§9).
  final String createdBy;
  final String createdByName;
  final String note;

  double get cost => items.fold<double>(0, (s, i) => s + i.lineCost);
  double get profit => total - cost;
  int get pieces => items.fold<int>(0, (s, i) => s + i.quantity);

  /// عنوان بطاقة الفاتورة = **أسماء المنتجات** لا رقمها.
  /// صاحب المحل يتعرّف على البيعة بما بيع فيها، ورقم الفاتورة لا يعني له شيئاً.
  String get title {
    if (items.isEmpty) return 'فاتورة';
    final names = items.map((i) => i.name).toList();
    if (names.length <= 2) return names.join(' + ');
    return '${names.take(2).join(' + ')} +${names.length - 2}';
  }

  factory Sale.fromMap(String id, Map<String, dynamic> m) => Sale(
        id: id,
        items: mapsOf(m['items']).map(SaleItem.fromMap).toList(),
        total: numOf(m['total']),
        date: dateOrNow(m['date']),
        mode: PaymentMode.byId(strOf(m['mode'], 'cash')),
        discount: numOf(m['discount']),
        paidAmountOrNull:
            m['paidAmount'] == null ? null : numOf(m['paidAmount']),
        customerId: strOf(m['customerId']),
        customerName: strOf(m['customerName']),
        installmentAccountId: strOf(m['installmentAccountId']),
        number: intOf(m['number']),
        createdBy: strOf(m['createdBy']),
        createdByName: strOf(m['createdByName']),
        note: strOf(m['note']),
      );

  Map<String, dynamic> toMap() => {
        'items': items.map((i) => i.toMap()).toList(),
        'total': total,
        'date': date.toIso8601String(),
        'mode': mode.id,
        'discount': discount,
        'paidAmount': paidAmount,
        'customerId': customerId,
        'customerName': customerName,
        'installmentAccountId': installmentAccountId,
        'number': number,
        'createdBy': createdBy,
        'createdByName': createdByName,
        'note': note,
      };
}

/// سلّة معلّقة — تُحفظ لتُستأنف لاحقاً على نفس الجهاز أو غيره.
class HeldCart {
  const HeldCart({
    required this.id,
    required this.items,
    required this.date,
    this.label = '',
    this.discount = 0,
  });

  final String id;
  final List<SaleItem> items;
  final DateTime date;
  final String label;
  final double discount;

  double get total => items.fold<double>(0, (s, i) => s + i.lineTotal);

  factory HeldCart.fromMap(String id, Map<String, dynamic> m) => HeldCart(
        id: id,
        items: mapsOf(m['items']).map(SaleItem.fromMap).toList(),
        date: dateOrNow(m['date']),
        label: strOf(m['label']),
        discount: numOf(m['discount']),
      );

  Map<String, dynamic> toMap() => {
        'items': items.map((i) => i.toMap()).toList(),
        'date': date.toIso8601String(),
        'label': label,
        'discount': discount,
      };
}
