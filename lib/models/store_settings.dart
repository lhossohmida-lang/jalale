import 'convert.dart';
import 'department.dart';
import 'product.dart';

enum DocAlign {
  right('right'),
  center('center'),
  left('left');

  const DocAlign(this.id);
  final String id;

  static DocAlign byId(String id) {
    for (final a in DocAlign.values) {
      if (a.id == id) return a;
    }
    return DocAlign.center;
  }
}

/// سطر حرّ يكتبه صاحب المحل في ترويسة أو تذييل مستند مطبوع.
class DocLine {
  const DocLine({
    required this.text,
    this.size = 10,
    this.bold = false,
    this.align = DocAlign.center,
    this.inFooter = false,
  });

  final String text;
  final double size;
  final bool bold;
  final DocAlign align;

  /// أعلى المستند أم أسفله.
  final bool inFooter;

  factory DocLine.fromMap(Map<String, dynamic> m) => DocLine(
        text: strOf(m['text']),
        size: numOf(m['size'], 10),
        bold: boolOf(m['bold']),
        align: DocAlign.byId(strOf(m['align'], 'center')),
        inFooter: boolOf(m['inFooter']),
      );

  Map<String, dynamic> toMap() => {
        'text': text,
        'size': size,
        'bold': bold,
        'align': align.id,
        'inFooter': inFooter,
      };
}

/// مصدر الشعار في مستند مطبوع، بترتيب السقوط المعتمد.
enum LogoSource {
  /// صورة اختارها المستخدم لهذا المستند وحده.
  custom('custom'),

  /// شعار المحل المشترك من الإعدادات.
  store('store'),

  /// الشعار المضمَّن في التطبيق.
  bundled('bundled'),

  none('none');

  const LogoSource(this.id);
  final String id;

  static LogoSource byId(String id) {
    for (final s in LogoSource.values) {
      if (s.id == id) return s;
    }
    return LogoSource.store;
  }
}

/// إعدادات مستند مطبوع.
///
/// **نموذج واحد للوصل ولملصق الشحن معاً** — الملصق يتحكَّم فيه صاحب المحل
/// كالوصل تماماً بنفس أصناف المحتوى. نموذجان منفصلان كانا سيعنيان أن كل
/// تحسين يُكتب مرّتين وأن أحدهما يتخلّف عن الآخر.
class DocConfig {
  const DocConfig({
    this.showStoreName = true,
    this.nameAlign = DocAlign.center,
    this.lines = const [],
    this.logoSource = LogoSource.store,
    this.logoBase64 = '',
    this.logoWidthMm = 25,
    this.logoInFooter = false,
    this.showFacebookQr = false,
    this.showInstagramQr = false,
    this.showStoreQr = false,
  });

  final bool showStoreName;
  final DocAlign nameAlign;
  final List<DocLine> lines;
  final LogoSource logoSource;

  /// صورة مخصَّصة لهذا المستند (base64) حين [logoSource] = custom.
  final String logoBase64;
  final double logoWidthMm;
  final bool logoInFooter;

  final bool showFacebookQr;
  final bool showInstagramQr;
  final bool showStoreQr;

  bool get hasAnyQr => showFacebookQr || showInstagramQr || showStoreQr;

  List<DocLine> get headerLines =>
      lines.where((l) => !l.inFooter).toList();
  List<DocLine> get footerLines => lines.where((l) => l.inFooter).toList();

  factory DocConfig.fromMap(Map<String, dynamic> m) => DocConfig(
        showStoreName: boolOf(m['showStoreName'], true),
        nameAlign: DocAlign.byId(strOf(m['nameAlign'], 'center')),
        lines: mapsOf(m['lines']).map(DocLine.fromMap).toList(),
        logoSource: LogoSource.byId(strOf(m['logoSource'], 'store')),
        logoBase64: strOf(m['logoBase64']),
        logoWidthMm: numOf(m['logoWidthMm'], 25),
        logoInFooter: boolOf(m['logoInFooter']),
        showFacebookQr: boolOf(m['showFacebookQr']),
        showInstagramQr: boolOf(m['showInstagramQr']),
        showStoreQr: boolOf(m['showStoreQr']),
      );

  Map<String, dynamic> toMap() => {
        'showStoreName': showStoreName,
        'nameAlign': nameAlign.id,
        'lines': lines.map((l) => l.toMap()).toList(),
        'logoSource': logoSource.id,
        'logoBase64': logoBase64,
        'logoWidthMm': logoWidthMm,
        'logoInFooter': logoInFooter,
        'showFacebookQr': showFacebookQr,
        'showInstagramQr': showInstagramQr,
        'showStoreQr': showStoreQr,
      };

  DocConfig copyWith({
    bool? showStoreName,
    DocAlign? nameAlign,
    List<DocLine>? lines,
    LogoSource? logoSource,
    String? logoBase64,
    double? logoWidthMm,
    bool? logoInFooter,
    bool? showFacebookQr,
    bool? showInstagramQr,
    bool? showStoreQr,
  }) =>
      DocConfig(
        showStoreName: showStoreName ?? this.showStoreName,
        nameAlign: nameAlign ?? this.nameAlign,
        lines: lines ?? this.lines,
        logoSource: logoSource ?? this.logoSource,
        logoBase64: logoBase64 ?? this.logoBase64,
        logoWidthMm: logoWidthMm ?? this.logoWidthMm,
        logoInFooter: logoInFooter ?? this.logoInFooter,
        showFacebookQr: showFacebookQr ?? this.showFacebookQr,
        showInstagramQr: showInstagramQr ?? this.showInstagramQr,
        showStoreQr: showStoreQr ?? this.showStoreQr,
      );
}

/// بند في جدول نسب التقسيط: عدد أشهر ← نسبة مئوية.
class InstallmentRate {
  const InstallmentRate(this.months, this.percent);
  final int months;
  final double percent;

  factory InstallmentRate.fromMap(Map<String, dynamic> m) =>
      InstallmentRate(intOf(m['months'], 1), numOf(m['percent']));

  Map<String, dynamic> toMap() => {'months': months, 'percent': percent};
}

/// الولايات الـ58. الترتيب هو الترقيم الرسمي، والفهرس+1 هو رقم الولاية.
const algerianWilayas = <String>[
  'أدرار', 'الشلف', 'الأغواط', 'أم البواقي', 'باتنة', 'بجاية', 'بسكرة',
  'بشار', 'البليدة', 'البويرة', 'تمنراست', 'تبسة', 'تلمسان', 'تيارت',
  'تيزي وزو', 'الجزائر', 'الجلفة', 'جيجل', 'سطيف', 'سعيدة', 'سكيكدة',
  'سيدي بلعباس', 'عنابة', 'قالمة', 'قسنطينة', 'المدية', 'مستغانم',
  'المسيلة', 'معسكر', 'ورقلة', 'وهران', 'البيض', 'إليزي', 'برج بوعريريج',
  'بومرداس', 'الطارف', 'تندوف', 'تيسمسيلت', 'الوادي', 'خنشلة',
  'سوق أهراس', 'تيبازة', 'ميلة', 'عين الدفلى', 'النعامة', 'عين تموشنت',
  'غرداية', 'غليزان', 'تيميمون', 'برج باجي مختار', 'أولاد جلال',
  'بني عباس', 'عين صالح', 'عين قزام', 'تقرت', 'جانت', 'المغير', 'المنيعة',
];

/// إعدادات المحل — **مشتركة بين كل أجهزة المحل** (مستند واحد في Firestore).
///
/// ما ليس هنا عمداً: الثيم واللغة والطابعة واسم الوصل المحلّي — تلك في
/// [AppPrefs] لأنها تخصّ الجهاز لا المحل.
class StoreSettings {
  const StoreSettings({
    this.storeName = '',
    this.tagline = '',
    this.phone = '',
    this.facebookUrl = '',
    this.facebookName = '',
    this.instagramUrl = '',
    this.instagramName = '',
    this.storeUrl = '',
    this.pinHash = '',
    this.departments = const [],
    this.sizes = const [],
    this.colors = const [],
    this.lowStockThreshold = 3,
    this.installmentRates = const [],
    this.receipt = const DocConfig(),
    this.label = const DocConfig(),
    this.deliveryDefault = 0,
    this.deliveryByWilaya = const {},
    this.logoBase64 = '',
    this.watermarkOpacity = 0.06,
    this.lastDayClose,
    this.orphanImages = const [],
    this.labelWidthMm = 40,
    this.labelHeightMm = 30,
    this.labelPitchMm = 32,
  });

  final String storeName;
  final String tagline;
  final String phone;

  final String facebookUrl;

  /// اسم الحساب المكتوب تحت رمز QR. فارغ = «Facebook».
  final String facebookName;
  final String instagramUrl;
  final String instagramName;

  /// عنوان المتجر الإلكتروني.
  final String storeUrl;

  /// تجزئة SHA-256 للرقم السرّي. **الرقم نفسه لا يُخزَّن أبداً.**
  /// فارغ = لا رقم مضبوط، فتمرّ بوابة القفل بتنبيه.
  final String pinHash;

  /// أقسام المحل وأصنافها. تُدار من الإعدادات وتُنشر للمتجر العام.
  final List<Department> departments;

  final List<String> sizes;
  final List<ProductColor> colors;
  final int lowStockThreshold;
  final List<InstallmentRate> installmentRates;

  final DocConfig receipt;
  final DocConfig label;

  /// سعر التوصيل الموحّد. **صفر = توصيل مجاني** لا «غير مضبوط».
  final double deliveryDefault;

  /// استثناءات لكل ولاية: اسم الولاية ← السعر.
  /// الغياب من الخريطة = استعمل الموحّد؛ الوجود بقيمة صفر = مجاني.
  final Map<String, double> deliveryByWilaya;

  /// شعار المحل PNG بترميز base64، مصغَّر إلى 512 قبل الحفظ.
  /// مشترك لأن الشعار هوية المحل: يتغيّر على هاتف العامل أيضاً.
  final String logoBase64;
  final double watermarkOpacity;

  /// لحظة آخر إغلاق يوم — يبدأ منها اليوم المحاسبي، لا من منتصف الليل.
  final DateTime? lastDayClose;

  /// صور Cloudinary اليتيمة بعد حذف منتجاتها. تُسجَّل ولا تُحذف من التطبيق:
  /// الحذف من Cloudinary يتطلّب مفتاح إدارة، ووضعه في APK يُوزَّع = تسليمه.
  final List<String> orphanImages;

  final double labelWidthMm;
  final double labelHeightMm;

  /// **الخطوة بين ملصقين** — لا ارتفاع الملصق. ارتفاع صفحة تيكت الباركود
  /// يساوي هذه لا تلك، وإلا انزلقت الطباعة ملصقاً بعد ملصق.
  final double labelPitchMm;

  bool get hasPin => pinHash.isNotEmpty;

  /// سعر التوصيل لولاية.
  double deliveryFor(String wilaya) =>
      deliveryByWilaya[wilaya] ?? deliveryDefault;

  /// القسم بمعرّفه، أو null.
  Department? departmentById(String id) {
    for (final d in departments) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// كل الأصناف في كل الأقسام — لقوائم الفلترة العامة.
  ///
  /// **كل صنف ينتمي إلى قسم**: لا مستوى ثانٍ مستقلّ. قائمة أنواع بلا قسم
  /// كانت تُنتج تصنيفين متوازيين لنفس البضاعة فلا يعرف المستخدم أيّهما
  /// يملأ.
  List<String> get allCategories {
    final out = <String>{};
    for (final d in departments) {
      out.addAll(d.categories);
    }
    return out.toList()..sort();
  }

  /// نسبة عدد أشهر معيّن، أو null إن لم تكن في الجدول.
  double? rateFor(int months) {
    for (final r in installmentRates) {
      if (r.months == months) return r.percent;
    }
    return null;
  }

  /// نطاق المتجر بلا بروتوكول ولا مسار — يُكتب تحت رمز QR الموقع.
  String get storeDomain {
    var u = storeUrl.trim();
    if (u.isEmpty) return '';
    u = u.replaceFirst(RegExp(r'^https?://'), '');
    final slash = u.indexOf('/');
    if (slash > 0) u = u.substring(0, slash);
    return u;
  }

  /// العنوان الكامل مع البروتوكول.
  ///
  /// إكمال `https://` إلزامي: بدونه يُفسَّر العنوان مساراً نسبياً فلا يفتح
  /// المتصفّح شيئاً **بصمت** — والمستخدم يظن الزر معطّلاً.
  String get storeUrlFull {
    final u = storeUrl.trim();
    if (u.isEmpty) return '';
    if (u.startsWith('http://') || u.startsWith('https://')) return u;
    return 'https://$u';
  }

  factory StoreSettings.fromMap(Map<String, dynamic> m) => StoreSettings(
        storeName: strOf(m['storeName']),
        tagline: strOf(m['tagline']),
        phone: strOf(m['phone']),
        facebookUrl: strOf(m['facebookUrl']),
        facebookName: strOf(m['facebookName']),
        instagramUrl: strOf(m['instagramUrl']),
        instagramName: strOf(m['instagramName']),
        storeUrl: strOf(m['storeUrl']),
        pinHash: strOf(m['pinHash']),
        departments:
            mapsOf(m['departments']).map(Department.fromMap).toList(),
        sizes: stringsOf(m['sizes']),
        colors: mapsOf(m['colors']).map(ProductColor.fromMap).toList(),
        lowStockThreshold: intOf(m['lowStockThreshold'], 3),
        installmentRates:
            mapsOf(m['installmentRates']).map(InstallmentRate.fromMap).toList(),
        receipt: DocConfig.fromMap(
            Map<String, dynamic>.from(m['receipt'] as Map? ?? const {})),
        label: DocConfig.fromMap(
            Map<String, dynamic>.from(m['label'] as Map? ?? const {})),
        deliveryDefault: numOf(m['deliveryDefault']),
        deliveryByWilaya: {
          for (final e in (m['deliveryByWilaya'] as Map? ?? const {}).entries)
            '${e.key}': numOf(e.value),
        },
        logoBase64: strOf(m['logoBase64']),
        watermarkOpacity: numOf(m['watermarkOpacity'], 0.06),
        lastDayClose: dateOf(m['lastDayClose']),
        orphanImages: stringsOf(m['orphanImages']),
        labelWidthMm: numOf(m['labelWidthMm'], 40),
        labelHeightMm: numOf(m['labelHeightMm'], 30),
        labelPitchMm: numOf(m['labelPitchMm'], 32),
      );

  Map<String, dynamic> toMap() => {
        'storeName': storeName,
        'tagline': tagline,
        'phone': phone,
        'facebookUrl': facebookUrl,
        'facebookName': facebookName,
        'instagramUrl': instagramUrl,
        'instagramName': instagramName,
        'storeUrl': storeUrl,
        'pinHash': pinHash,
        'departments': departments.map((d) => d.toMap()).toList(),
        'sizes': sizes,
        'colors': colors.map((c) => c.toMap()).toList(),
        'lowStockThreshold': lowStockThreshold,
        'installmentRates': installmentRates.map((r) => r.toMap()).toList(),
        'receipt': receipt.toMap(),
        'label': label.toMap(),
        'deliveryDefault': deliveryDefault,
        'deliveryByWilaya': deliveryByWilaya,
        'logoBase64': logoBase64,
        'watermarkOpacity': watermarkOpacity,
        'lastDayClose': lastDayClose?.toIso8601String(),
        'orphanImages': orphanImages,
        'labelWidthMm': labelWidthMm,
        'labelHeightMm': labelHeightMm,
        'labelPitchMm': labelPitchMm,
      };

  /// 🚫 هوية المتجر للمرآة العامة — **قائمة بيضاء صريحة**.
  ///
  /// **ممنوع هنا**: تجزئة الرقم السرّي (تُفتح بالقوة الغاشمة على 4 أرقام في
  /// ثوانٍ)، أي إعداد داخلي، و**الشعار** — ثقيل بلا داعٍ، والموقع له نسخته
  /// في `public/`.
  ///
  /// [storefrontFields] نسخة طبق الأصل من هذه المفاتيح ويقارنها اختبار
  /// بقواعد الأمان.
  Map<String, dynamic> toStorefrontMap() => {
        'storeName': storeName,
        'tagline': tagline,
        'phone': phone,
        'facebookUrl': facebookUrl,
        'instagramUrl': instagramUrl,
        'updatedAt': DateTime.now().toIso8601String(),
      };

  StoreSettings copyWith({
    String? storeName,
    String? tagline,
    String? phone,
    String? facebookUrl,
    String? facebookName,
    String? instagramUrl,
    String? instagramName,
    String? storeUrl,
    String? pinHash,
    List<Department>? departments,
    List<String>? sizes,
    List<ProductColor>? colors,
    int? lowStockThreshold,
    List<InstallmentRate>? installmentRates,
    DocConfig? receipt,
    DocConfig? label,
    double? deliveryDefault,
    Map<String, double>? deliveryByWilaya,
    String? logoBase64,
    double? watermarkOpacity,
    DateTime? lastDayClose,
    List<String>? orphanImages,
    double? labelWidthMm,
    double? labelHeightMm,
    double? labelPitchMm,
  }) =>
      StoreSettings(
        storeName: storeName ?? this.storeName,
        tagline: tagline ?? this.tagline,
        phone: phone ?? this.phone,
        facebookUrl: facebookUrl ?? this.facebookUrl,
        facebookName: facebookName ?? this.facebookName,
        instagramUrl: instagramUrl ?? this.instagramUrl,
        instagramName: instagramName ?? this.instagramName,
        storeUrl: storeUrl ?? this.storeUrl,
        pinHash: pinHash ?? this.pinHash,
        departments: departments ?? this.departments,
        sizes: sizes ?? this.sizes,
        colors: colors ?? this.colors,
        lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
        installmentRates: installmentRates ?? this.installmentRates,
        receipt: receipt ?? this.receipt,
        label: label ?? this.label,
        deliveryDefault: deliveryDefault ?? this.deliveryDefault,
        deliveryByWilaya: deliveryByWilaya ?? this.deliveryByWilaya,
        logoBase64: logoBase64 ?? this.logoBase64,
        watermarkOpacity: watermarkOpacity ?? this.watermarkOpacity,
        lastDayClose: lastDayClose ?? this.lastDayClose,
        orphanImages: orphanImages ?? this.orphanImages,
        labelWidthMm: labelWidthMm ?? this.labelWidthMm,
        labelHeightMm: labelHeightMm ?? this.labelHeightMm,
        labelPitchMm: labelPitchMm ?? this.labelPitchMm,
      );
}

/// حقول هوية المتجر المسموح نشرها.
/// **يجب أن تطابق `hasOnly([...])` في firestore.rules** — يقارنهما اختبار.
const storefrontFields = <String>[
  'storeName',
  'tagline',
  'phone',
  'facebookUrl',
  'instagramUrl',
  'updatedAt',
];
