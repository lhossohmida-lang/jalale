import 'package:flutter/material.dart';

/// زوج لوني فاتح — **كل ثيم مزيجٌ من لونين مختلفين**، لا تدرّجٌ من لون واحد.
///
/// اللونان متباعدان في دائرة الألوان عمداً (مشمشي↔ذهبي، نعناعي↔سماوي…):
/// لونان متقاربان جداً يُنتجان خلفيةً تبدو **لوناً واحداً مسطّحاً** فيضيع
/// أثر التدرّج كلّه. التباعد هو ما يجعل الزجاج يبدو زجاجاً.
///
/// **لا أبيض في أيّ زوج**: الأبيض يجعل البطاقة نصف الشفافة غير مميّزة عن
/// الخلفية، فتختفي حوافّ البطاقات ويصير كل شيء لوحةً واحدة.
class GlassPalette {
  const GlassPalette({
    required this.id,
    required this.arabicName,
    required this.a,
    required this.b,
    required this.accent,
  });

  final String id;

  /// الاسم كما يظهر في الإعدادات — يُمرَّر على `tr()` عند العرض.
  final String arabicName;

  /// لونا التدرّج القطري للخلفية — **مختلفان بوضوح**.
  final Color a;
  final Color b;

  /// لون التمييز للأزرار الأساسية ومؤشّرات التبويب.
  final Color accent;

  /// تعبئة البطاقة الزجاجية.
  ///
  /// ⚠️ العتامة الافتراضية **0.82 لا 0.62**: البطاقات كانت شفّافة أكثر من
  /// اللازم فتتداخل مع العلامة المائية والتدرّج تحتها ويصير النصّ والحقول
  /// صعبة القراءة — خصوصاً القوائم الطويلة (بطاقة الولايات مثلاً) حيث تمرّ
  /// حوافّ الشعار خلف الأسطر. الزجاج يجب أن يُرى منه لا أن يُقرأ عبره.
  Color card([double opacity = 0.82]) =>
      Color.lerp(a, b, 0.35)!.withValues(alpha: opacity);

  /// حدّ واضح يفصل البطاقة عن الخلفية.
  Color get border => Color.lerp(accent, a, 0.55)!.withValues(alpha: 0.55);

  LinearGradient get backgroundGradient => LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [a, b],
      );

  // ————— الثيمات —————
  //
  // ⚠️ كل ثيم **لونان من درجتين مختلفتين في دائرة الألوان**، لا درجتان من
  // اللون نفسه. النسخة السابقة كانت مشمشياً↔ذهبياً ونعناعياً↔سماوياً فاتحاً
  // جداً: الفرق بينهما أقلّ من أن تراه العين، فبدت الخلفية **لوناً واحداً
  // مسطّحاً** وضاع أثر التدرّج كلّه.
  //
  // القاعدة المتّبعة هنا: بُعد كافٍ في الدرجة ليُرى المزيج (دافئ↔بارد غالباً)،
  // مع إبقاء الاثنين **فاتحين ومنسجمين** فلا يصير التدرّج صاخباً.

  /// خوخي ← سماوي. دافئ يلتقي بارداً — أوضح المزائج.
  static const peachSky = GlassPalette(
    id: 'sandy',
    arabicName: 'خوخي وسماوي',
    a: Color(0xFFFBDFD2),
    b: Color(0xFFD3E7F7),
    accent: Color(0xFFC2673E),
  );

  /// نعناعي ← ليلكي.
  static const mintLilac = GlassPalette(
    id: 'minty',
    arabicName: 'نعناعي وليلكي',
    a: Color(0xFFD2F0E2),
    b: Color(0xFFE0D8F5),
    accent: Color(0xFF2E8B6E),
  );

  /// وردي ← ليموني.
  static const roseLemon = GlassPalette(
    id: 'rose',
    arabicName: 'وردي وليموني',
    a: Color(0xFFFBDCE6),
    b: Color(0xFFF6F0C8),
    accent: Color(0xFFC04976),
  );

  /// بنفسجي ← وردي فاتح.
  static const violetRose = GlassPalette(
    id: 'violet',
    arabicName: 'بنفسجي ووردي',
    a: Color(0xFFE6DAF8),
    b: Color(0xFFFBDCEA),
    accent: Color(0xFF6A3FA0),
  );

  /// سماوي ← ليموني.
  static const skyLemon = GlassPalette(
    id: 'sky',
    arabicName: 'سماوي وليموني',
    a: Color(0xFFD0E6F8),
    b: Color(0xFFF3F1C9),
    accent: Color(0xFF2F6FA8),
  );

  /// زيتوني ← مشمشي.
  static const oliveApricot = GlassPalette(
    id: 'olive',
    arabicName: 'زيتوني ومشمشي',
    a: Color(0xFFDDECC6),
    b: Color(0xFFFBE2CB),
    accent: Color(0xFF5F7F33),
  );

  /// فيروزي ← وردي.
  static const tealRose = GlassPalette(
    id: 'teal',
    arabicName: 'فيروزي ووردي',
    a: Color(0xFFC8EAE6),
    b: Color(0xFFFADEE2),
    accent: Color(0xFF1F7A75),
  );

  /// رملي ← ليلكي.
  static const sandLilac = GlassPalette(
    id: 'slate',
    arabicName: 'رملي وليلكي',
    a: Color(0xFFF2E6CE),
    b: Color(0xFFDCD9F2),
    accent: Color(0xFF7A6A9E),
  );

  static const all = <GlassPalette>[
    peachSky,
    mintLilac,
    roseLemon,
    violetRose,
    skyLemon,
    oliveApricot,
    tealRose,
    sandLilac,
  ];

  static GlassPalette byId(String id) =>
      all.firstWhere((p) => p.id == id, orElse: () => peachSky);
}

/// الألوان الدلالية — **ثابتة في كل الثيمات**.
///
/// لماذا لا تتبع الثيم؟ لأن معناها محاسبي لا جمالي: الأحمر «خسارة أو متأخّر»
/// في كل الأحوال. تغييره مع الثيم يجعل صاحب المحل يقرأ رقماً خاطئاً.
abstract final class Sem {
  /// حبر النصّ. داكن **دائماً** — انظر قاعدة الثيم الفاتح الإجباري.
  static const ink = Color(0xFF1F2A30);
  static const inkSoft = Color(0xFF52646E);

  static const danger = Color(0xFFC62828);
  static const success = Color(0xFF2E7D32);
  static const warning = Color(0xFFEF6C00);

  /// بنفسجي اسم الفاعل. اختير لأنه اللون الوحيد بلا معنى محاسبي في التطبيق،
  /// فلا يلتبس على القارئ بربح أو خسارة أو تأخّر.
  static const actor = Color(0xFF6A1B9A);

  /// رمادي «قادم» في جدول أشهر التقسيط.
  static const neutral = Color(0xFF78909C);
}
