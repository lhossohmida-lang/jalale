import 'convert.dart';

enum PrintDocKind {
  receipt('receipt', 'وصل'),
  label('label', 'ملصق شحن'),
  barcode('barcode', 'تيكت باركود');

  const PrintDocKind(this.id, this.arabicName);
  final String id;
  final String arabicName;

  static PrintDocKind byId(String id) {
    for (final k in PrintDocKind.values) {
      if (k.id == id) return k;
    }
    return PrintDocKind.receipt;
  }
}

enum PrintJobStatus { pending, claimed, done, failed }

/// أمر طباعة عن بُعد: الهاتف يضعه، الحاسوب ينفّذه.
///
/// **بلا PDF إطلاقاً.** الهاتف يرسل *ماذا* يُطبع لا *كيف*: الحاسوب يعيد بناء
/// المستند بإعداداته هو ومعايرة طابعته هو. لو أُرسل PDF جاهزاً من الهاتف
/// لخرج بمقاس ورق الهاتف وخطوطه ومعايرة لا تخصّ تلك الطابعة.
class PrintJob {
  const PrintJob({
    required this.id,
    required this.kind,
    required this.refId,
    required this.createdAt,
    this.copies = 1,
    this.status = PrintJobStatus.pending,
    this.claimedBy = '',
    this.error = '',
    this.createdBy = '',
    this.createdByName = '',
  });

  final String id;
  final PrintDocKind kind;

  /// معرّف الفاتورة أو الحجز أو المنتج.
  final String refId;
  final DateTime createdAt;
  final int copies;
  final PrintJobStatus status;

  /// معرّف الجهاز الذي حجز الأمر — الحجز بمعاملة ذرّية ضد الطباعة المزدوجة
  /// حين يعمل حاسوبان في المحل.
  final String claimedBy;
  final String error;
  final String createdBy;
  final String createdByName;

  factory PrintJob.fromMap(String id, Map<String, dynamic> m) => PrintJob(
        id: id,
        kind: PrintDocKind.byId(strOf(m['kind'], 'receipt')),
        refId: strOf(m['refId']),
        createdAt: dateOrNow(m['createdAt']),
        copies: intOf(m['copies'], 1),
        status: switch (strOf(m['status'], 'pending')) {
          'claimed' => PrintJobStatus.claimed,
          'done' => PrintJobStatus.done,
          'failed' => PrintJobStatus.failed,
          _ => PrintJobStatus.pending,
        },
        claimedBy: strOf(m['claimedBy']),
        error: strOf(m['error']),
        createdBy: strOf(m['createdBy']),
        createdByName: strOf(m['createdByName']),
      );

  Map<String, dynamic> toMap() => {
        'kind': kind.id,
        'refId': refId,
        'createdAt': createdAt.toIso8601String(),
        'copies': copies,
        'status': status.name,
        'claimedBy': claimedBy,
        'error': error,
        'createdBy': createdBy,
        'createdByName': createdByName,
      };
}

/// طلب من المتجر الإلكتروني. **كاش/COD دائماً** — التقسيط حضوري في المحل فقط
/// لأنه يقتضي معرفة الزبون وتوقيعه على جدول.
class PublicOrder {
  const PublicOrder({
    required this.id,
    required this.number,
    required this.customerName,
    required this.phone,
    required this.wilaya,
    required this.items,
    required this.total,
    required this.createdAt,
    this.address = '',
    this.deliveryFee = 0,
    this.status = 'new',
    this.note = '',
  });

  final String id;
  final int number;
  final String customerName;
  final String phone;
  final String wilaya;
  final String address;
  final List<PublicOrderItem> items;
  final double total;
  final double deliveryFee;
  final DateTime createdAt;
  final String status;
  final String note;

  double get grandTotal => total + deliveryFee;

  factory PublicOrder.fromMap(String id, Map<String, dynamic> m) => PublicOrder(
        id: id,
        number: intOf(m['number']),
        customerName: strOf(m['customerName']),
        phone: strOf(m['phone']),
        wilaya: strOf(m['wilaya']),
        address: strOf(m['address']),
        items: mapsOf(m['items']).map(PublicOrderItem.fromMap).toList(),
        total: numOf(m['total']),
        deliveryFee: numOf(m['deliveryFee']),
        createdAt: dateOrNow(m['createdAt']),
        status: strOf(m['status'], 'new'),
        note: strOf(m['note']),
      );

  Map<String, dynamic> toMap() => {
        'number': number,
        'customerName': customerName,
        'phone': phone,
        'wilaya': wilaya,
        'address': address,
        'items': items.map((i) => i.toMap()).toList(),
        'total': total,
        'deliveryFee': deliveryFee,
        'createdAt': createdAt.toIso8601String(),
        'status': status,
        'note': note,
      };
}

class PublicOrderItem {
  const PublicOrderItem({
    required this.productId,
    required this.name,
    required this.quantity,
    required this.unitPrice,
    this.size = '',
    this.color = '',
  });

  final String productId;
  final String name;
  final int quantity;
  final double unitPrice;
  final String size;
  final String color;

  double get lineTotal => unitPrice * quantity;

  factory PublicOrderItem.fromMap(Map<String, dynamic> m) => PublicOrderItem(
        productId: strOf(m['productId']),
        name: strOf(m['name']),
        quantity: intOf(m['quantity'], 1),
        unitPrice: numOf(m['unitPrice']),
        size: strOf(m['size']),
        color: strOf(m['color']),
      );

  Map<String, dynamic> toMap() => {
        'productId': productId,
        'name': name,
        'quantity': quantity,
        'unitPrice': unitPrice,
        'size': size,
        'color': color,
      };
}
