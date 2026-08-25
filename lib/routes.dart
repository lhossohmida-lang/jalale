import 'models/app_user.dart';

/// مسارات التطبيق كثوابت في ملف بلا تبعيات.
///
/// وجودها منفصلة عن `router.dart` يكسر الاعتماد الدائري: الدرج والشاشات
/// تحتاج المسارات، والراوتر يحتاج الشاشات. لو كانت المسارات في الراوتر
/// لاستورد كلٌّ الآخر.
abstract final class Routes {
  static const login = '/login';
  static const pos = '/';
  static const inventory = '/inventory';
  static const installments = '/installments';
  static const suppliers = '/suppliers';
  static const purchases = '/purchases';
  static const cashbox = '/cashbox';
  static const reports = '/reports';
  static const capital = '/capital';
  static const employees = '/employees';
  static const orders = '/orders';
  static const settings = '/settings';
  static const import = '/import';

  /// حساب تقسيط بعينه.
  static String installmentAccount(String id) => '/installments/$id';

  /// مسار كل قسم، لبناء الدرج من [AppSection] مباشرة.
  static String forSection(AppSection s) => switch (s) {
        AppSection.pos => pos,
        AppSection.inventory => inventory,
        AppSection.installments => installments,
        AppSection.suppliers => suppliers,
        AppSection.purchases => purchases,
        AppSection.cashbox => cashbox,
        AppSection.reports => reports,
        AppSection.capital => capital,
        AppSection.employees => employees,
        AppSection.orders => orders,
        AppSection.settings => settings,
      };
}

/// أيقونة كل قسم — في مكان واحد ليتطابق الدرج مع أي قائمة أخرى.
const sectionIcons = <AppSection, int>{};
