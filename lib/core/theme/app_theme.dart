import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../prefs.dart';
import 'palettes.dart';

/// خطّ الواجهة.
///
/// **Tajawal** — سانس-سيريف عربي حديث، من أسرة الخطوط التي تظهر بها واجهات
/// ويندوز والمتصفّحات. جُرّب Amiri ثم Scheherazade قبله وكلاهما خطّ نسخٍ
/// بأطراف: جميل على الورق، غريبٌ في واجهة تطبيق وأبطأ مسحاً بالعين.
///
/// الطباعة تبقى على Amiri (انظر pubspec): مصمَّم للورق، وأضيق فيوفّر في
/// الوصل الحراري، وقياسات الوصولات مثبَّتة عليه بالمليمتر.
const uiFontFamily = 'Tajawal';

/// الوزن الافتراضي لنصّ الواجهة.
///
/// **w700 (عريض)** لا w400: شاشة نقطة بيع تُقرأ من مسافة ذراع في محل مضاء
/// إضاءةً قوية، والبائع ينظر إليها لمحاً بين زبون وآخر. الوزن الرفيع يجعله
/// يقترب من الشاشة ليقرأ رقماً.
///
/// جعلُه افتراضياً في `textTheme` أضمن من كتابته في كل `TextStyle`: نسيانه
/// في موضع واحد يُنتج سطراً رفيعاً وسط الشاشة يبدو غلطة.
const uiFontWeight = FontWeight.w700;

/// وزن العناوين والأرقام الكبيرة — أعرض من النصّ العادي بدرجة.
const uiHeadingWeight = FontWeight.w800;

/// متحكّم الزوج اللوني. محلّي لكل جهاز (انظر [AppPrefs]).
class PaletteNotifier extends Notifier<GlassPalette> {
  @override
  GlassPalette build() => GlassPalette.byId(AppPrefs.instance.palette);

  Future<void> set(String id) async {
    state = GlassPalette.byId(id);
    await AppPrefs.instance.setPalette(id);
  }
}

final paletteProvider =
    NotifierProvider<PaletteNotifier, GlassPalette>(PaletteNotifier.new);

/// يبني ThemeData من الزوج اللوني.
///
/// دروس مدفوعة الثمن مثبَّتة هنا:
/// 1. `scaffoldBackgroundColor: transparent` — بدونه يرسم الـ Scaffold خلفيته
///    فيغطّي التدرّج والعلامة المائية اللذين يرسمهما GlassBackground تحته.
/// 2. **ممنوع لون نصّ أبيض** في labelStyle/hintStyle: النصّ الأبيض على بطاقة
///    فاتحة غير مقروء إطلاقاً، وهو ما حدث حين ورث التطبيق ألوان الثيم الليلي.
ThemeData buildGlassTheme(GlassPalette p) {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: uiFontFamily,
    colorScheme: ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: Brightness.light,
    ).copyWith(
      surface: p.card(0.9),
      onSurface: Sem.ink,
      primary: p.accent,
      onPrimary: Colors.white,
      error: Sem.danger,
    ),
  );

  const inkText = TextStyle(color: Sem.ink);

  return base.copyWith(
    scaffoldBackgroundColor: Colors.transparent,
    // ⚠️ **`canvasColor` معتم لا شفّاف.**
    //
    // العطب الذي دُفع ثمنه: جُعل شفّافاً ظنّاً أنه يخصّ خلفية الصفحة، وهو
    // في الحقيقة خلفية **القوائم المنسدلة** (`DropdownButton`) والقوائم
    // المنبثقة. النتيجة: قائمة الأقسام تُرسم بلا خلفية، فتتراكب حروفها مع
    // ما تحتها في الشاشة ويصير النصّ كتلةً غير مقروءة.
    //
    // شفافية خلفية الصفحة يوفّرها `scaffoldBackgroundColor` وحده — وهو
    // المكان الصحيح لها.
    canvasColor: p.card(0.99),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(p.card(0.99)),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(p.card(0.99)),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.card(0.99),
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.card(0.97),
      surfaceTintColor: Colors.transparent,
    ),
    textTheme: _boldify(
      base.textTheme.apply(
        bodyColor: Sem.ink,
        displayColor: Sem.ink,
        fontFamily: uiFontFamily,
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.card(0.86),
      foregroundColor: Sem.ink,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: const TextStyle(
        color: Sem.ink,
        fontSize: 20,
        fontWeight: uiHeadingWeight,
        fontFamily: uiFontFamily,
      ),
    ),
    cardTheme: CardThemeData(
      color: p.card(),
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: p.border),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.card(0.96),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.border),
      ),
      titleTextStyle: const TextStyle(
        color: Sem.ink,
        fontSize: 19,
        fontWeight: uiHeadingWeight,
        fontFamily: uiFontFamily,
      ),
      contentTextStyle: const TextStyle(
        color: Sem.ink,
        fontSize: 15,
        fontFamily: uiFontFamily,
      ),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: p.card(0.93),
      surfaceTintColor: Colors.transparent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.card(0.72),
      // النصّ الداكن هنا ليس تفصيلاً جمالياً: هو ما يجعل عناوين الخانات مقروءة.
      labelStyle: inkText,
      floatingLabelStyle: TextStyle(color: p.accent),
      hintStyle: const TextStyle(color: Sem.inkSoft),
      prefixIconColor: Sem.inkSoft,
      suffixIconColor: Sem.inkSoft,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.accent, width: 1.6),
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        textStyle: const TextStyle(
          fontFamily: uiFontFamily,
          fontSize: 16,
          fontWeight: uiHeadingWeight,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Sem.ink,
        side: BorderSide(color: p.accent.withValues(alpha: 0.6)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: p.accent),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.card(0.72),
      selectedColor: p.accent.withValues(alpha: 0.85),
      labelStyle: inkText,
      secondaryLabelStyle: const TextStyle(color: Colors.white),
      side: BorderSide(color: p.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: DividerThemeData(
      color: Sem.ink.withValues(alpha: 0.12),
      space: 1,
      thickness: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Sem.ink,
      contentTextStyle: const TextStyle(color: Colors.white, fontFamily: uiFontFamily),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    listTileTheme: const ListTileThemeData(
      textColor: Sem.ink,
      iconColor: Sem.inkSoft,
    ),
    iconTheme: const IconThemeData(color: Sem.ink),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accent),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? p.accent : Sem.inkSoft,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? p.accent : Colors.transparent,
      ),
      side: BorderSide(color: Sem.inkSoft.withValues(alpha: 0.8)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: Sem.ink,
      unselectedLabelColor: Sem.inkSoft,
      indicatorColor: p.accent,
    ),
  );
}

/// يرفع وزن كل أنماط النصّ إلى [uiFontWeight] ما لم تكن أعرض منه أصلاً.
///
/// العناوين الغليظة تبقى غليظة؛ النصّ العادي وحده هو ما يثقُل.
TextTheme _boldify(TextTheme t) {
  TextStyle? w(TextStyle? s) {
    if (s == null) return null;
    final current = s.fontWeight ?? FontWeight.w400;
    return current.value >= uiFontWeight.value
        ? s
        : s.copyWith(fontWeight: uiFontWeight);
  }

  return t.copyWith(
    displayLarge: w(t.displayLarge),
    displayMedium: w(t.displayMedium),
    displaySmall: w(t.displaySmall),
    headlineLarge: w(t.headlineLarge),
    headlineMedium: w(t.headlineMedium),
    headlineSmall: w(t.headlineSmall),
    titleLarge: w(t.titleLarge),
    titleMedium: w(t.titleMedium),
    titleSmall: w(t.titleSmall),
    bodyLarge: w(t.bodyLarge),
    bodyMedium: w(t.bodyMedium),
    bodySmall: w(t.bodySmall),
    labelLarge: w(t.labelLarge),
    labelMedium: w(t.labelMedium),
    labelSmall: w(t.labelSmall),
  );
}
