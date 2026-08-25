import 'convert.dart';

/// **قسم** في المحل: «الأدوات المنزلية»، «الهواتف»…
///
/// التطبيق يخدم محلات من أصناف مختلفة، والمحل الواحد قد يجمع تجارتين تحت
/// سقف واحد. القسم هو المستوى الأعلى في تنظيم المخزون، وتحته **أصناف**
/// (ثلاجات، غسّالات…).
///
/// المستويان مقصودان: مستوى واحد يجعل قائمة الأنواع تطول حتى لا تُقرأ،
/// وثلاثة مستويات تجعل إدخال منتج واحد يحتاج ثلاث قوائم منسدلة.
class Department {
  const Department({
    required this.id,
    required this.name,
    this.imageUrl = '',
    this.categories = const [],
  });

  /// معرّف ثابت لا يتغيّر بتغيّر الاسم.
  ///
  /// **الربط بالمعرّف لا بالاسم**: لو رُبط المنتج باسم القسم لانفصل عنه
  /// أوّل مرّة يُصحَّح فيها خطأ إملائي في الاسم، فتختفي منتجاته من قسمها
  /// بلا سبب ظاهر.
  final String id;

  final String name;

  /// صورة بطاقة القسم — رابط Cloudinary.
  ///
  /// رابطٌ لا base64: بطاقات الأقسام تُعرض في **المتجر العام** أيضاً،
  /// وحشر صور بترميز base64 في مستند الإعدادات يُضخّمه حتى يقترب من حدّ
  /// المليون بايت لكل مستند في Firestore.
  final String imageUrl;

  /// الأصناف داخل هذا القسم.
  final List<String> categories;

  factory Department.fromMap(Map<String, dynamic> m) => Department(
        id: strOf(m['id']),
        name: strOf(m['name']),
        imageUrl: strOf(m['imageUrl']),
        categories: stringsOf(m['categories']),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'imageUrl': imageUrl,
        'categories': categories,
      };

  /// ما يُنشر للمتجر العام: الاسم والصورة والأصناف — لا شيء آخر.
  Map<String, dynamic> toPublicMap() => {
        'id': id,
        'name': name,
        'imageUrl': imageUrl,
        'categories': categories,
      };

  Department copyWith({
    String? name,
    String? imageUrl,
    List<String>? categories,
  }) =>
      Department(
        id: id,
        name: name ?? this.name,
        imageUrl: imageUrl ?? this.imageUrl,
        categories: categories ?? this.categories,
      );
}

/// معرّف بطاقة «الكل» في شاشة المخزون.
///
/// ليس قسماً حقيقياً ولا يُخزَّن: بطاقة افتراضية تعرض كل المنتجات مهما كان
/// قسمها — وتشمل ما لا قسم له أصلاً (المستورد قبل إنشاء الأقسام مثلاً).
const allDepartmentsId = '__all__';
