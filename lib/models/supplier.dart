import 'convert.dart';

/// قيد في حساب المورّد: مشترى يزيد ما علينا، أو دفعة تنقصه.
class SupplierEntry {
  const SupplierEntry({
    required this.id,
    required this.amount,
    required this.date,
    required this.isPayment,
    this.note = '',
    this.refId = '',
    this.createdBy = '',
    this.createdByName = '',
  });

  final String id;
  final double amount;
  final DateTime date;
  final bool isPayment;
  final String note;
  final String refId;
  final String createdBy;
  final String createdByName;

  factory SupplierEntry.fromMap(Map<String, dynamic> m) => SupplierEntry(
        id: strOf(m['id']),
        amount: numOf(m['amount']).abs(),
        date: dateOrNow(m['date']),
        isPayment: boolOf(m['isPayment']),
        note: strOf(m['note']),
        refId: strOf(m['refId']),
        createdBy: strOf(m['createdBy']),
        createdByName: strOf(m['createdByName']),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'amount': amount.abs(),
        'date': date.toIso8601String(),
        'isPayment': isPayment,
        'note': note,
        'refId': refId,
        'createdBy': createdBy,
        'createdByName': createdByName,
      };
}

class Supplier {
  const Supplier({
    required this.id,
    required this.name,
    this.phone = '',
    this.address = '',
    this.note = '',
    this.entries = const [],
    this.createdAt,
  });

  final String id;
  final String name;
  final String phone;
  final String address;
  final String note;
  final List<SupplierEntry> entries;
  final DateTime? createdAt;

  /// مجموع المشتريات منه.
  double get purchased =>
      entries.where((e) => !e.isPayment).fold<double>(0, (s, e) => s + e.amount);

  double get paid =>
      entries.where((e) => e.isPayment).fold<double>(0, (s, e) => s + e.amount);

  /// **ما ندين به له** — يُطرح من وعاء الزكاة.
  double get balance => purchased - paid;

  factory Supplier.fromMap(String id, Map<String, dynamic> m) => Supplier(
        id: id,
        name: strOf(m['name']),
        phone: strOf(m['phone']),
        address: strOf(m['address']),
        note: strOf(m['note']),
        entries: mapsOf(m['entries']).map(SupplierEntry.fromMap).toList(),
        createdAt: dateOf(m['createdAt']),
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'phone': phone,
        'address': address,
        'note': note,
        'entries': entries.map((e) => e.toMap()).toList(),
        'createdAt': (createdAt ?? DateTime.now()).toIso8601String(),
        'balanceCache': balance,
      };

  Supplier copyWith({
    String? name,
    String? phone,
    String? address,
    String? note,
    List<SupplierEntry>? entries,
  }) =>
      Supplier(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        address: address ?? this.address,
        note: note ?? this.note,
        entries: entries ?? this.entries,
        createdAt: createdAt,
      );
}

/// سطر في فاتورة شراء.
class PurchaseItem {
  const PurchaseItem({
    required this.productId,
    required this.name,
    required this.quantity,
    required this.unitCost,
    this.previousCost = 0,
    this.newSalePrice = 0,
  });

  final String productId;
  final String name;
  final int quantity;

  /// سعر الشراء الجديد — يُكتب في المنتج بنفس الدفعة.
  final double unitCost;

  /// التكلفة السابقة، تُحفظ للعرض بجانب الجديدة.
  /// اكتشاف أن التكلفة قفزت بعد أسبوع من البيع بالسعر القديم متأخّر جداً.
  final double previousCost;

  /// سعر بيع جديد إن اختار صاحب المحل تحديثه.
  final double newSalePrice;

  double get lineTotal => unitCost * quantity;

  factory PurchaseItem.fromMap(Map<String, dynamic> m) => PurchaseItem(
        productId: strOf(m['productId']),
        name: strOf(m['name']),
        quantity: intOf(m['quantity'], 1),
        unitCost: numOf(m['unitCost']),
        previousCost: numOf(m['previousCost']),
        newSalePrice: numOf(m['newSalePrice']),
      );

  Map<String, dynamic> toMap() => {
        'productId': productId,
        'name': name,
        'quantity': quantity,
        'unitCost': unitCost,
        'previousCost': previousCost,
        'newSalePrice': newSalePrice,
      };
}

/// فاتورة شراء بضاعة من مورّد.
///
/// 🔒 ثمنها **ليس مصروفاً**: يُسجَّل في الصندوق بنوع [CashTxType.purchase]
/// المستقلّ. يدخل الحساب مرّة واحدة عند البيع كتكلفة مبيعات.
class Purchase {
  const Purchase({
    required this.id,
    required this.supplierId,
    required this.supplierName,
    required this.items,
    required this.date,
    this.paidNow = 0,
    this.note = '',
    this.createdBy = '',
    this.createdByName = '',
  });

  final String id;
  final String supplierId;
  final String supplierName;
  final List<PurchaseItem> items;
  final DateTime date;

  /// ما دُفع نقداً للمورّد الآن؛ الباقي يبقى ديناً عليه في حسابه.
  final double paidNow;
  final String note;
  final String createdBy;
  final String createdByName;

  double get total => items.fold<double>(0, (s, i) => s + i.lineTotal);

  String get title {
    if (items.isEmpty) return 'مشترى';
    final names = items.map((i) => i.name).toList();
    if (names.length <= 2) return names.join(' + ');
    return '${names.take(2).join(' + ')} +${names.length - 2}';
  }

  factory Purchase.fromMap(String id, Map<String, dynamic> m) => Purchase(
        id: id,
        supplierId: strOf(m['supplierId']),
        supplierName: strOf(m['supplierName']),
        items: mapsOf(m['items']).map(PurchaseItem.fromMap).toList(),
        date: dateOrNow(m['date']),
        paidNow: numOf(m['paidNow']),
        note: strOf(m['note']),
        createdBy: strOf(m['createdBy']),
        createdByName: strOf(m['createdByName']),
      );

  Map<String, dynamic> toMap() => {
        'supplierId': supplierId,
        'supplierName': supplierName,
        'items': items.map((i) => i.toMap()).toList(),
        'date': date.toIso8601String(),
        'paidNow': paidNow,
        'total': total,
        'note': note,
        'createdBy': createdBy,
        'createdByName': createdByName,
      };
}
