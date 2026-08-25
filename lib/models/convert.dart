import 'package:cloud_firestore/cloud_firestore.dart';

/// محوّلات قراءة من Firestore.
///
/// لماذا كلّها متسامحة ولا ترمي؟ لأن مستنداً واحداً فيه حقل بنوع غير متوقّع
/// — وهو أمر يحدث بعد كل تغيير في النموذج — كان يُسقط الشاشة كلّها فيبدو
/// للمستخدم أن كل بياناته ضاعت. السقوط إلى قيمة افتراضية يُظهر البقية سليمة.
double numOf(Object? v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim()) ?? fallback;
  return fallback;
}

int intOf(Object? v, [int fallback = 0]) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim()) ?? fallback;
  return fallback;
}

String strOf(Object? v, [String fallback = '']) {
  if (v is String) return v;
  if (v == null) return fallback;
  return '$v';
}

bool boolOf(Object? v, [bool fallback = false]) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) return v == 'true' || v == '1';
  return fallback;
}

/// يقرأ التاريخ من Timestamp أو من نصّ ISO أو من مللي ثانية.
///
/// الأشكال الثلاثة موجودة فعلاً في البيانات: Firestore يكتب Timestamp،
/// والاستيراد من xlsx يكتب نصّاً، والبيع المتفائل يكتب الوقت محلياً قبل
/// أن يستبدله الخادم.
DateTime? dateOf(Object? v) {
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
  if (v is String && v.isNotEmpty) return DateTime.tryParse(v);
  return null;
}

DateTime dateOrNow(Object? v) => dateOf(v) ?? DateTime.now();

List<String> stringsOf(Object? v) {
  if (v is List) return v.map((e) => '$e').where((e) => e.isNotEmpty).toList();
  return const [];
}

List<Map<String, dynamic>> mapsOf(Object? v) {
  if (v is List) {
    return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
  return const [];
}

/// اليوم بلا وقت — لمقارنة تواريخ الاستحقاق بلا أن تفسدها الساعات.
DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);
