import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/i18n/i18n.dart';
import 'core/theme/palettes.dart';
import 'data/session.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/pin_gate.dart';
import 'features/auth/store_setup_screen.dart';
import 'features/cashbox/cashbox_screen.dart';
import 'features/installments/installment_account_screen.dart';
import 'features/installments/installments_screen.dart';
import 'features/employees/employees_screen.dart';
import 'features/import/import_screen.dart';
import 'features/inventory/inventory_screen.dart';
import 'features/orders/orders_screen.dart';
import 'features/reports/capital_screen.dart';
import 'features/reports/reports_screen.dart';
import 'features/suppliers/purchases_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/suppliers/suppliers_screen.dart';
import 'features/pos/pos_screen.dart';
import 'models/app_user.dart';
import 'routes.dart';

/// يُعيد بناء الراوتر حين تتغيّر حالة الدخول — go_router يقرأ `redirect`
/// عند كل تغيّر في `refreshListenable`.
class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh(this.ref) {
    ref.listen(authStateProvider, (_, _) => notifyListeners());
    ref.listen(storeMappingProvider, (_, _) => notifyListeners());
  }
  final Ref ref;
}

/// يلفّ شاشة قسم بالبوابة وبفحص الصلاحية.
///
/// الترتيب مقصود: **الصلاحية أولاً ثم القفل**. عاملٌ بلا صلاحية لا يُسأل عن
/// الرقم السرّي أصلاً — سؤاله ثم رفضه بعد إدخاله صحيحاً إهانةٌ بلا فائدة.
Widget _guard(AppSection section, Widget child) =>
    _SectionGuard(section: section, child: child);

class _SectionGuard extends ConsumerWidget {
  const _SectionGuard({required this.section, required this.child});

  final AppSection section;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 🔒 كل حالة تنتهي إلى شاشة يفهمها المستخدم — لا دوران أبدي.
    //
    // العطب الذي عُولج هنا: الشرط كان `user == null` واحداً يبتلع ثلاث حالات
    // مختلفة تماماً (يُحمَّل / لا محل مرتبط / القواعد ترفض)، فيعرض لكلّها
    // دائرةً تدور بلا نصّ ولا مخرج. حسابٌ أُنشئ من وحدة تحكّم Firebase كان
    // يعلق فيها إلى الأبد لأن مستند الربط غير موجود ولن يوجد من تلقائه.
    final mapping = ref.watch(storeMappingProvider);

    // خطأ قراءة الخريطة: أشيع سببه أن القواعد لم تُنشر. يُعرض نصّاً.
    if (mapping.hasError) {
      return StoreSetupScreen(error: mapping.error);
    }
    if (mapping.isLoading) {
      return const SessionLoadingScreen();
    }
    // داخل، لكن بلا محل: الحالة التي لم تكن لها شاشة.
    if (mapping.value == null) {
      return const StoreSetupScreen();
    }

    final userAsync = ref.watch(currentUserProvider);
    if (userAsync.hasError) {
      return StoreSetupScreen(error: userAsync.error);
    }
    final user = userAsync.value;
    if (user == null) {
      return SessionLoadingScreen(label: tr('جارٍ تحميل صلاحياتك…'));
    }

    if (!user.can(section)) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              tr('ليس لديك صلاحية هذا القسم'),
              style: const TextStyle(fontSize: 16, color: Sem.inkSoft),
            ),
          ),
        ),
      );
    }
    // نقطة البيع وحدها خارج بوابة الرقم السرّي.
    if (section == AppSection.pos) return child;
    return PinGate(section: section, child: child);
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthRefresh(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: Routes.pos,
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authStateProvider);
      // أثناء التحميل الأول لا تُحوَّل الوجهة: التحويل هنا يقذف المستخدم
      // إلى شاشة الدخول للحظة ثم يعيده، فيومض التطبيق عند كل إقلاع.
      if (auth.isLoading) return null;

      final signedIn = auth.value != null;
      final atLogin = state.matchedLocation == Routes.login;

      if (!signedIn) return atLogin ? null : Routes.login;
      if (atLogin) return Routes.pos;
      return null;
    },
    routes: [
      GoRoute(
        path: Routes.login,
        builder: (_, _) => const LoginScreen(),
      ),
      GoRoute(
        path: Routes.pos,
        builder: (_, _) => _guard(AppSection.pos, const PosScreen()),
      ),
      GoRoute(
        path: Routes.inventory,
        builder: (_, _) =>
            _guard(AppSection.inventory, const InventoryScreen()),
      ),
      GoRoute(
        path: Routes.installments,
        builder: (_, _) =>
            _guard(AppSection.installments, const InstallmentsScreen()),
        routes: [
          // مسار فرعي ليعود الرجوع إلى قائمة الحسابات لا إلى نقطة البيع.
          GoRoute(
            path: ':id',
            builder: (_, state) => _guard(
              AppSection.installments,
              InstallmentAccountScreen(
                accountId: state.pathParameters['id'] ?? '',
              ),
            ),
          ),
        ],
      ),
      GoRoute(
        path: Routes.cashbox,
        builder: (_, _) => _guard(AppSection.cashbox, const CashboxScreen()),
      ),
      GoRoute(
        path: Routes.suppliers,
        builder: (_, _) =>
            _guard(AppSection.suppliers, const SuppliersScreen()),
      ),
      GoRoute(
        path: Routes.purchases,
        builder: (_, _) =>
            _guard(AppSection.purchases, const PurchasesScreen()),
      ),
      GoRoute(
        path: Routes.reports,
        builder: (_, _) => _guard(AppSection.reports, const ReportsScreen()),
      ),
      GoRoute(
        path: Routes.employees,
        builder: (_, _) =>
            _guard(AppSection.employees, const EmployeesScreen()),
      ),
      GoRoute(
        path: Routes.settings,
        builder: (_, _) => _guard(AppSection.settings, const SettingsScreen()),
      ),
      GoRoute(
        path: Routes.orders,
        builder: (_, _) => _guard(AppSection.orders, const OrdersScreen()),
      ),
      GoRoute(
        path: Routes.import,
        // النوع يأتي من الاستعلام (`?kind=suppliers`) فيفتح كل بابٍ الشاشةَ
        // على نوعه — انظر شرح ImportKind.
        builder: (_, state) => _guard(
          AppSection.inventory,
          ImportScreen(
            initialKind: ImportKind.byId(state.uri.queryParameters['kind']),
          ),
        ),
      ),
      GoRoute(
        path: Routes.capital,
        builder: (_, _) => _guard(AppSection.capital, const CapitalScreen()),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(),
      body: Center(
        child: Text('صفحة غير موجودة: ${state.uri}'),
      ),
    ),
  );
});
