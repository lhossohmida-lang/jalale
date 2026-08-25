import 'convert.dart';

/// لون منتج: اسم عربي + قيمة ARGB.
///
/// يُخزَّن الاثنان معاً لأن الاسم وحده لا يُرسَم، وARGB وحده لا يُقرأ:
/// «أحمر خمري» في وصل الزبون أوضح من `#7B1E2B`.
class ProductColor {
  const ProductColor(this.name, this.argb);
  final String name;
  final int argb;

  factory ProductColor.fromMap(Map<String, dynamic> m) =>
      ProductColor(strOf(m['name']), intOf(m['argb'], 0xFF9E9E9E));

  Map<String, dynamic> toMap() => {'name': name, 'argb': argb};

  @override
  bool operator ==(Object other) =>
      other is ProductColor && other.name == name && other.argb == argb;

  @override
  int get hashCode => Object.hash(name, argb);
}

class Product {
  const Product({
    required this.id,
    required this.name,
    this.description = '',
    this.purchasePrice = 0,
    this.salePrice = 0,
    this.quantity = 0,
    this.department = '',
    this.type = '',
    this.barcode = '',
    this.sizes = const [],
    this.colors = const [],
    this.images = const [],
    this.publishedToStore = false,
    this.createdAt,
    this.updatedAt,
    this.supplierId = '',
    this.supplierName = '',
  });

  final String id;
  final String name;
  final String description;
  final double purchasePrice;
  final double salePrice;
  final int quantity;
  /// معرّف القسم ([Department.id]). فارغ = بلا قسم، ويظهر في بطاقة «الكل».
  final String department;

  /// **الصنف** داخل القسم (ثلاجات، غسّالات…). الاسم `type` تاريخي.
  final String type;

  /// **فارغ مبدئياً عمداً** ليُمسح مباشرة بالقارئ السلكي عند إضافة المنتج.
  final String barcode;
  final List<String> sizes;
  final List<ProductColor> colors;

  /// روابط Cloudinary. الحذف من Cloudinary لا يتمّ من التطبيق أبداً — يتطلّب
  /// مفتاح إدارة، ووضعه في APK يُوزَّع يعني تسليمه لأول من يفكّه.
  final List<String> images;
  final bool publishedToStore;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String supplierId;
  final String supplierName;

  double get profitPerUnit => salePrice - purchasePrice;
  double get stockCost => purchasePrice * quantity;
  double get stockValue => salePrice * quantity;
  bool get isOut => quantity <= 0;

  /// «قارب النفاد» **ولم ينفد بعد** — الفصل مقصود حتى يطابق الرقمُ ما تراه
  /// العين: لو عُدّ النافد ضمن المقارب لظهر «قارب النفاد: 12» وفيه 9 نافدة.
  bool isLow(int threshold) => quantity > 0 && quantity <= threshold;

  factory Product.fromMap(String id, Map<String, dynamic> m) => Product(
        id: id,
        name: strOf(m['name']),
        description: strOf(m['description']),
        purchasePrice: numOf(m['purchasePrice']),
        salePrice: numOf(m['salePrice']),
        quantity: intOf(m['quantity']),
        department: strOf(m['department']),
        type: strOf(m['type']),
        barcode: strOf(m['barcode']),
        sizes: stringsOf(m['sizes']),
        colors: mapsOf(m['colors']).map(ProductColor.fromMap).toList(),
        images: stringsOf(m['images']),
        publishedToStore: boolOf(m['publishedToStore']),
        createdAt: dateOf(m['createdAt']),
        updatedAt: dateOf(m['updatedAt']),
        supplierId: strOf(m['supplierId']),
        supplierName: strOf(m['supplierName']),
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'description': description,
        'purchasePrice': purchasePrice,
        'salePrice': salePrice,
        'quantity': quantity,
        'department': department,
        'type': type,
        'barcode': barcode,
        'sizes': sizes,
        'colors': colors.map((c) => c.toMap()).toList(),
        'images': images,
        'publishedToStore': publishedToStore,
        'createdAt': createdAt?.toIso8601String(),
        'updatedAt': DateTime.now().toIso8601String(),
        'supplierId': supplierId,
        'supplierName': supplierName,
      };

  /// 🚫 المرآة العامة — **قائمة بيضاء صريحة، لا نسخة منقوصة من toMap()**.
  ///
  /// `publicCatalog` يقرؤه أي زائر على الإنترنت بلا مصادقة. لو بُنيت هذه
  /// الدالة بالحذف من الخريطة الكاملة، لسرّب أوّلُ حقلٍ جديدٍ يُضاف للنموذج
  /// نفسَه إلى العلن بصمت. البناء بالإضافة يجعل التسريب مستحيلاً بالبنية.
  ///
  /// **ممنوع هنا**: سعر الشراء، المورّد، الباركود، الكميات.
  /// [publicProductFields] نسخة طبق الأصل من هذه المفاتيح ويقارنها اختبار
  /// بقواعد الأمان.
  Map<String, dynamic> toPublicMap() => {
        'name': name,
        'description': description,
        'salePrice': salePrice,
        'department': department,
        'type': type,
        'images': images,
        'sizes': sizes,
        'colors': colors.map((c) => c.toMap()).toList(),
        // منطقياً فقط: الكمية نفسها معلومة تجارية لا تُنشر.
        'inStock': quantity > 0,
        'publishedToStore': publishedToStore,
        'updatedAt': DateTime.now().toIso8601String(),
      };

  Product copyWith({
    String? name,
    String? description,
    double? purchasePrice,
    double? salePrice,
    int? quantity,
    String? department,
    String? type,
    String? barcode,
    List<String>? sizes,
    List<ProductColor>? colors,
    List<String>? images,
    bool? publishedToStore,
    String? supplierId,
    String? supplierName,
  }) =>
      Product(
        id: id,
        name: name ?? this.name,
        description: description ?? this.description,
        purchasePrice: purchasePrice ?? this.purchasePrice,
        salePrice: salePrice ?? this.salePrice,
        quantity: quantity ?? this.quantity,
        department: department ?? this.department,
        type: type ?? this.type,
        barcode: barcode ?? this.barcode,
        sizes: sizes ?? this.sizes,
        colors: colors ?? this.colors,
        images: images ?? this.images,
        publishedToStore: publishedToStore ?? this.publishedToStore,
        createdAt: createdAt,
        updatedAt: DateTime.now(),
        supplierId: supplierId ?? this.supplierId,
        supplierName: supplierName ?? this.supplierName,
      );
}

/// الحقول المسموح نشرها في المرآة العامة.
/// **يجب أن تطابق `hasOnly([...])` في firestore.rules** — يقارنهما اختبار.
const publicProductFields = <String>[
  'name',
  'description',
  'salePrice',
  'department',
  'type',
  'images',
  'sizes',
  'colors',
  'inStock',
  'publishedToStore',
  'updatedAt',
];
