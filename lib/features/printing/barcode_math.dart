import 'dart:math' as math;

/// حساب عرض رمز Code128 بالوحدات (modules).
///
/// ## لماذا 8 أرقام لا 13؟ — قياس لا رأي
///
/// عرض وحدة Code128 يجب أن يكون **مضاعفاً صحيحاً لنقطة الطابعة**. لو لم يكن
/// كذلك تُقرَّب كل وحدة إلى أقرب نقطة بمقدار مختلف، فتتفاوت سماكات الخطوط
/// المتجاورة ويرفض القارئ الرمز — وهو رفض متقطّع مزعج: يُقرأ من 5سم ولا
/// يُقرأ من 15سم.
///
/// على ملصق 40مم بدقّة 203dpi:
/// * **8 أرقام** = 79 وحدة. مع منطقة صامتة 10 وحدات على كل جانب = 99 وحدة.
///   99 × 3 نقاط = 297 نقطة = 37.2مم ≤ 40مم. **3 نقاط لكل وحدة، يُقرأ من بعيد.**
/// * **13 رقماً** = 123 وحدة (الطول الفردي يجبر تبديل مجموعة المحارف +22
///   وحدة). مع المناطق الصامتة = 143 وحدة؛ حتى بنقطتين لكل وحدة = 286 نقطة
///   = 35.8مم، وبثلاث = 53.7مم **أكبر من الملصق**. أي أنه إمّا لا يدخل أو
///   يدخل بوحدة نحيلة لا تُقرأ.
///
/// بنية Code128: بداية 11 + كل محرف 11 + تدقيق 11 + نهاية 13.

/// عدد وحدات رمز Code128 لسلسلة أرقام طولها [digits].
///
/// الأرقام تُرمَّز في مجموعة C زوجاً زوجاً (محرف واحد لكل رقمين). الطول
/// **الفردي** يفرض تبديل المجموعة لمحرف واحد: محرف تبديل + محرف للرقم
/// المفرد = 22 وحدة إضافية.
int code128ModuleCount(int digits) {
  if (digits <= 0) return 0;
  const start = 11;
  const checksum = 11;
  const stop = 13;
  final pairs = digits ~/ 2;
  final odd = digits.isOdd;
  final dataChars = pairs + (odd ? 2 : 0); // تبديل المجموعة + الرقم المفرد
  return start + dataChars * 11 + checksum + stop;
}

/// المنطقة الصامتة الدنيا على كل جانب — **10 وحدات** حسب المواصفة.
/// أقلّ منها يجعل القارئ يخلط حافة الملصق بأول خط.
const quietZoneModules = 10;

int totalModules(int digits) {
  final symbol = code128ModuleCount(digits);
  // رمز غير موجود لا منطقة صامتة له: بلا هذا الشرط يُرجع 20 وحدة لسلسلة
  // فارغة، فيقسم [dotsPerModuleFor] على عرضٍ وهمي ويُخرج رقماً بلا معنى.
  if (symbol == 0) return 0;
  return symbol + 2 * quietZoneModules;
}

/// عدد نقاط الطابعة لكل مليمتر.
double dotsPerMm(int dpi) => dpi / 25.4;

/// أكبر عدد **صحيح** من النقاط لكل وحدة يجعل الرمز يدخل في [widthMm].
///
/// الرقم الصحيح هو بيت القصيد: 2.7 نقطة لكل وحدة تعني أن الطابعة تقرّب كل
/// وحدة إلى 3 أو 2 حسب موقعها، فتتفاوت السماكات. صفر يعني **أن الرمز لا
/// يدخل أصلاً** بهذا الطول على هذا الملصق.
int dotsPerModuleFor({
  required int digits,
  required double widthMm,
  required int dpi,
}) {
  final availableDots = widthMm * dotsPerMm(dpi);
  final modules = totalModules(digits);
  if (modules == 0) return 0;
  return (availableDots / modules).floor();
}

/// عرض الرمز المحسوب بالمليمترات (بلا المناطق الصامتة).
///
/// الرمز يُرسم **بعرضه المحسوب ولا يُمدّ**: تمديده إلى عرض الملصق يضرب
/// الوحدات في كسر غير صحيح — وهو بالضبط ما يجعله غير مقروء.
double symbolWidthMm({
  required int digits,
  required int dotsPerModule,
  required int dpi,
}) =>
    code128ModuleCount(digits) * dotsPerModule / dotsPerMm(dpi);

/// هل يُقرأ رمز بهذا الطول على ملصق بهذا العرض؟
/// المعيار: نقطتان على الأقلّ لكل وحدة.
bool isScannable({
  required int digits,
  required double widthMm,
  required int dpi,
}) =>
    dotsPerModuleFor(digits: digits, widthMm: widthMm, dpi: dpi) >= 2;

/// يولّد باركود من **8 خانات**.
///
/// لماذا 8؟ انظر الحساب أعلاه. والباركود يبقى **فارغاً مبدئياً** في المنتج
/// الجديد ليُمسح مباشرة بالقارئ السلكي؛ هذا الزرّ لمن لا ملصق مصنعياً عنده.
String generateBarcode8([math.Random? rng]) {
  final r = rng ?? math.Random();
  // النطاق يبدأ من 10000000 حتى لا يُنتَج رقم بأصفار بادئة: بعض القارئات
  // تُسقط الصفر البادئ فيصير الرقم من 7 خانات ولا يطابق شيئاً.
  return (10000000 + r.nextInt(90000000)).toString();
}
