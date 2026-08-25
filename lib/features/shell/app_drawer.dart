import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/branding/logo.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../data/session.dart';
import '../../models/app_user.dart';
import '../../routes.dart';
import '../auth/pin_gate.dart';

IconData iconFor(AppSection s) => switch (s) {
      AppSection.pos => Icons.point_of_sale,
      AppSection.inventory => Icons.inventory_2_outlined,
      AppSection.installments => Icons.calendar_month_outlined,
      AppSection.suppliers => Icons.local_shipping_outlined,
      AppSection.purchases => Icons.add_shopping_cart_outlined,
      AppSection.cashbox => Icons.savings_outlined,
      AppSection.reports => Icons.bar_chart_outlined,
      AppSection.capital => Icons.account_balance_outlined,
      AppSection.employees => Icons.badge_outlined,
      AppSection.orders => Icons.shopping_bag_outlined,
      AppSection.settings => Icons.settings_outlined,
    };

/// درج التنقّل. يعرض **ما يملك المستخدم صلاحيته فقط** — إخفاء ما لا يُسمح به
/// أوضح من عرضه ثم رفضه: العامل لا يقضي يومه يضغط أقساماً تقول له «ممنوع».
class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;
    final settings = ref.watch(settingsValueProvider);
    final unlocked = ref.watch(pinUnlockProvider);
    final current = GoRouterState.of(context).uri.path;

    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: Image(
                      image: ref.watch(logoImageProvider),
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.storefront, size: 34),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          settings.storeName.isEmpty
                              ? tr('نقطة البيع')
                              : settings.storeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        if (user != null)
                          Text(
                            user.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Sem.inkSoft, fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                children: [
                  for (final s in AppSection.values)
                    // 🔒 **الصندوق لا يظهر في الدرج**: مدخله الوحيد هو قرص
                    // سحب الأرباح داخل التقارير — تلك الدائرة **هي** صندوق
                    // النقود. مدخلان لشاشة واحدة يجعلان المستخدم يظنّهما
                    // شاشتين مختلفتين ويبحث عن فرقٍ لا وجود له.
                    //
                    // الصلاحية والقفل يبقيان على حالهما: القسم ما زال
                    // مسجَّلاً في الراوتر خلف `_guard` و`PinGate`.
                    if (s != AppSection.cashbox && (user?.can(s) ?? false))
                      ListTile(
                        dense: true,
                        selected: current == Routes.forSection(s),
                        leading: Icon(iconFor(s)),
                        title: Text(tr(s.arabicName)),
                        // قفل صغير يُطمئن صاحب المحل أن القسم محمي فعلاً،
                        // ويختفي بعد فتحه لهذه الجلسة.
                        trailing: (s != AppSection.pos &&
                                settings.hasPin &&
                                !unlocked.contains(s))
                            ? const Icon(Icons.lock_outline,
                                size: 16, color: Sem.inkSoft)
                            : null,
                        onTap: () {
                          Navigator.of(context).pop();
                          context.go(Routes.forSection(s));
                        },
                      ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              dense: true,
              leading: const Icon(Icons.translate),
              title: Text(tr('اللغة')),
              trailing: Text(
                ref.watch(languageProvider) == 'ar' ? 'العربية' : 'Français',
                style: const TextStyle(color: Sem.inkSoft),
              ),
              onTap: () => ref.read(languageProvider.notifier).toggle(),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.logout, color: Sem.danger),
              title: Text(tr('خروج'),
                  style: const TextStyle(color: Sem.danger)),
              onTap: () async {
                // إقفال كل الأقسام قبل الخروج: لولاه لدخل المستخدم التالي
                // على جهاز المحل فوجد الأقسام مفتوحة من جلسة سابقة.
                ref.read(pinUnlockProvider.notifier).lockAll();
                await ref.read(firebaseAuthProvider).signOut();
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// هيكل موحّد لشاشات الأقسام: شريط علوي + درج + جسم.
class SectionScaffold extends StatelessWidget {
  const SectionScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.floatingActionButton,
    this.bottom,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final Widget? floatingActionButton;
  final PreferredSizeWidget? bottom;

  @override
  Widget build(BuildContext context) {
    // 🔒 شاشة **مدفوعة فوق غيرها** تعرض زرّ رجوع لا أيقونة درج.
    //
    // العطب الذي يمنعه: Scaffold يفضّل أيقونة الدرج على زرّ الرجوع حين
    // يكون `drawer` مضبوطاً. فتُفتح شاشة من داخل أخرى (الصندوق من قرص
    // التقارير) ولا يجد المستخدم سبيلاً للرجوع إلا الدرج — الذي يقذفه إلى
    // قسم آخر بدل أن يعيده من حيث أتى.
    final pushed = Navigator.of(context).canPop();
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: actions,
        bottom: bottom,
        leading: pushed
            ? IconButton(
                icon: const Icon(Icons.arrow_forward),
                tooltip: tr('رجوع'),
                onPressed: () => Navigator.of(context).maybePop(),
              )
            : null,
      ),
      // الدرج يُحذف في الشاشة المدفوعة: وجوده مع زرّ الرجوع يعطي مخرجين
      // متناقضين من نفس الشاشة.
      drawer: pushed ? null : const AppDrawer(),
      body: body,
      floatingActionButton: floatingActionButton,
    );
  }
}
