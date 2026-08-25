import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/i18n.dart';
import '../../core/prefs.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass.dart';
import '../../data/repos.dart';
import '../../data/session.dart';
import '../../models/cashbox.dart';
import '../../models/sale.dart';
import '../cashbox/cashbox_screen.dart' show showCashTxDialog;
import '../../routes.dart';
import '../shell/app_drawer.dart';
import '../printing/receipt_printer.dart';
import 'finance.dart';
import 'report_pdf.dart';

enum _Range { day, week, month, year, custom }

/// شاشة التقارير — تخطيطها مطابق لقسم التقارير في KMSAN.
///
/// البنية مقصودة بترتيبها: بطاقات في عمودين، وبينهما **قرص سحب الأرباح**
/// في المنتصف. موضعه بين البطاقات لا فوقها ولا تحتها يقول بصرياً ما تقوله
/// المحاسبة: هو رقمٌ **بين** الفائدة والنقد ولا ينتمي إلى أيّهما — لا يُطرح
/// من الفائدة ولا يُعدّ مصروفاً.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  _Range _range = _Range.day;
  DateTimeRange? _custom;

  (DateTime, DateTime) _bounds(DateTime? lastClose) {
    final now = DateTime.now();
    return switch (_range) {
      _Range.day => (accountingDayStart(lastClose, now), dayEnd(now)),
      _Range.week => (weekStart(now), dayEnd(now)),
      _Range.month => (monthStart(now), dayEnd(now)),
      _Range.year => (DateTime(now.year), dayEnd(now)),
      _Range.custom => (
          dayStart(_custom?.start ?? now),
          dayEnd(_custom?.end ?? now),
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final sales = ref.watch(salesProvider).value ?? const <Sale>[];
    final txs = ref.watch(cashboxProvider).value ?? const <CashTx>[];
    final settings = ref.watch(settingsValueProvider);
    final palette = ref.watch(paletteProvider);

    final (from, to) = _bounds(settings.lastDayClose);
    final r = buildReport(
      sales: sales,
      transactions: txs,
      from: from,
      to: to,
    );
    // 🔒 رصيد الصندوق من **كل** الحركات منذ البداية لا من الفترة.
    final balance = cashBalance(txs);

    final periodTx = txs
        .where((t) => !t.date.isBefore(from) && !t.date.isAfter(to))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final periodSales = sales
        .where((s) => !s.date.isBefore(from) && !s.date.isAfter(to))
        .toList();

    // العنوان يحمل التسمية المحلّية للنقد كما في KMSAN.
    return SectionScaffold(
      title: '${tr('التقارير')} (${tr('لاروسات')})',
      actions: [
        IconButton(
          tooltip: tr('طباعة التقرير'),
          icon: const Icon(Icons.print_outlined),
          onPressed: () => _print(r, balance, periodSales, periodTx, from, to),
        ),
      ],
      body: LayoutBuilder(
        builder: (context, box) {
          // التخطيط **بالعرض فقط** — فتح لوحة المفاتيح يُنقص الارتفاع،
          // والقرار المبني عليه يُرجّح الشاشة مع كل كتابة.
          final wide = box.maxWidth >= 720;
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
            children: [
              _periodChips(),
              const SizedBox(height: 6),
              Text(
                '${tr('من')} ${dateTimeShort(from)} '
                '${tr('إلى')} ${dateTimeShort(to)}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
              ),
              const SizedBox(height: 14),

              if (wide)
                _wideGrid(r, balance, palette)
              else
                _narrowColumn(r, balance, palette),

              const SizedBox(height: 14),
              _actionButtons(),
              const SizedBox(height: 18),
              const Divider(),
              _ledger(periodSales, periodTx),
            ],
          );
        },
      ),
    );
  }

  /// اسم الفترة كما يظهر في ترويسة الورقة.
  String get _periodLabel => switch (_range) {
        _Range.day => tr('اليوم'),
        _Range.week => tr('الأسبوع'),
        _Range.month => tr('الشهر'),
        _Range.year => tr('السنة'),
        _Range.custom => tr('فترة مخصّصة'),
      };

  /// يبني تقرير الفترة ويفتح معاينة الطباعة.
  ///
  /// المعاينة لا الطباعة المباشرة: التقرير يُطبع على A4 من طابعة مكتبية
  /// غالباً، وهي ليست الطابعة المحفوظة للوصولات الحرارية. ترك الاختيار
  /// للمستخدم أسلم من إرسال ورقة A4 إلى بكرة عرضها 80مم.
  Future<void> _print(
    PeriodReport r,
    double balance,
    List<Sale> periodSales,
    List<CashTx> periodTx,
    DateTime from,
    DateTime to,
  ) async {
    final printer = ref.read(receiptPrinterProvider);
    try {
      final doc = await buildReportPdf(
        report: r,
        cashBalanceNow: balance,
        sales: periodSales,
        transactions: periodTx,
        from: from,
        to: to,
        periodLabel: _periodLabel,
        settings: ref.read(settingsValueProvider),
        nameOverride: AppPrefs.instance.receiptNameOverride,
        bundledLogo: await printer.bundledLogoBytes(),
      );
      await printer.preview(doc);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Sem.danger),
      );
    }
  }

  Widget _periodChips() => Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final e in const [
            (_Range.day, 'اليوم'),
            (_Range.week, 'الأسبوع'),
            (_Range.month, 'الشهر'),
            (_Range.year, 'السنة'),
            (_Range.custom, 'مخصّصة'),
          ])
            ChoiceChip(
              label: Text(tr(e.$2)),
              selected: _range == e.$1,
              onSelected: (_) => _pick(e.$1),
            ),
        ],
      );

  Future<void> _pick(_Range picked) async {
    if (picked == _Range.custom) {
      final r = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime.now().add(const Duration(days: 1)),
        initialDateRange: _custom,
      );
      if (r == null) return;
      setState(() {
        _custom = r;
        _range = picked;
      });
      return;
    }
    setState(() => _range = picked);
  }

  // ————— البطاقات —————

  List<_Metric> _left(PeriodReport r, double balance, GlassPalette p) => [
        _Metric(
          label: tr('رأس المال المُباع'),
          value: r.costOfGoodsSold,
          hint: tr('كلفة شراء ما خرج'),
          icon: Icons.inventory_2_outlined,
          accent: p.accent,
        ),
        _Metric(
          label: '${tr('لاروسات')} ${tr('بعد المصاريف')}',
          value: r.netCash,
          hint: tr('صافي النقد الداخل والخارج'),
          icon: Icons.account_balance_wallet_outlined,
          accent: p.accent,
        ),
        _Metric(
          label: tr('رصيد الصندوق'),
          value: balance,
          hint: tr('الآن — كل الفترات'),
          icon: Icons.point_of_sale_outlined,
          accent: Sem.warning,
        ),
      ];

  List<_Metric> _right(PeriodReport r, GlassPalette p) => [
        _Metric(
          label: tr('المبيعات'),
          value: r.salesTotal,
          hint: '${r.saleCount} ${tr('فاتورة')} • '
              '${r.pieces} ${tr('قطعة')}',
          icon: Icons.shopping_bag_outlined,
          accent: p.accent,
        ),
        _Metric(
          label: tr('الفائدة الخام'),
          value: r.grossProfit,
          hint: '${tr('المبيعات')} − ${tr('رأس المال المُباع')}',
          icon: Icons.trending_up,
          accent: Sem.success,
        ),
        _Metric(
          label: tr('الفائدة بعد المصاريف'),
          value: r.netProfit,
          hint: '${tr('المصاريف')} ${money2(r.expenses)}',
          icon: Icons.savings_outlined,
          accent: Sem.success,
        ),
      ];

  Widget _wideGrid(PeriodReport r, double balance, GlassPalette p) {
    final left = _left(r, balance, p);
    final right = _right(r, p);
    return Stack(
      alignment: Alignment.center,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: [
                  for (final m in left)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _MetricCard(metric: m),
                    ),
                ],
              ),
            ),
            // فراغ يتوسّطه قرص سحب الأرباح.
            const SizedBox(width: 150),
            Expanded(
              child: Column(
                children: [
                  for (final m in right)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _MetricCard(metric: m),
                    ),
                ],
              ),
            ),
          ],
        ),
        _WithdrawDisc(amount: r.profitWithdrawals, accent: p.accent),
      ],
    );
  }

  Widget _narrowColumn(PeriodReport r, double balance, GlassPalette p) =>
      Column(
        children: [
          for (final m in [..._right(r, p), ..._left(r, balance, p)])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _MetricCard(metric: m),
            ),
          const SizedBox(height: 4),
          _WithdrawDisc(amount: r.profitWithdrawals, accent: p.accent),
        ],
      );

  Widget _actionButtons() => Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => showCashTxDialog(
                context,
                incoming: true,
              ),
              icon: const Icon(Icons.add_circle_outline, size: 18),
              label: Text(tr('إيداع')),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => showCashTxDialog(
                context,
                incoming: false,
              ),
              icon: const Icon(Icons.remove_circle_outline, size: 18),
              label: Text('${tr('سحب')} / ${tr('مصروف')}'),
            ),
          ),
        ],
      );

  // ————— السجل —————

  Widget _ledger(List<Sale> periodSales, List<CashTx> periodTx) {
    final count = periodSales.length + periodTx.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.receipt_long_outlined,
                  size: 18, color: Sem.inkSoft),
              const SizedBox(width: 8),
              Text(
                '${tr('السجل')} — $count ${tr('عملية')}',
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ],
          ),
        ),
        if (count == 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 30),
            child: EmptyState(tr('لا عمليات في هذه الفترة'),
                icon: Icons.receipt_long_outlined),
          )
        else
          for (final row in _mergedLedger(periodSales, periodTx))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: row,
            ),
      ],
    );
  }

  /// الفواتير وحركات الصندوق **مرتّبة زمنياً معاً** — لا قائمتين منفصلتين:
  /// صاحب المحل يقرأ فترته كشريط زمني واحد.
  List<Widget> _mergedLedger(List<Sale> sales, List<CashTx> txs) {
    final rows = <({DateTime at, Widget widget})>[
      for (final s in sales) (at: s.date, widget: _saleRow(s)),
      for (final t in txs) (at: t.date, widget: _txRow(t)),
    ]..sort((a, b) => b.at.compareTo(a.at));
    return rows.map((e) => e.widget).toList();
  }

  /// 🔒 السجل هنا **بديل قسم السجل المحذوف**، فيحمل كل تفصيله:
  /// الفواتير بأسماء منتجاتها وفاعلها، وكل حركة صندوق بنوعها وملاحظتها
  /// وحسابها — سحوبات ودفعات ومصاريف ومشتريات وإرجاعات. قسمان يعرضان
  /// نفس البيانات كانا يجعلان المستخدم يبحث عن فرقٍ لا وجود له.
  Widget _saleRow(Sale s) => GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            const Icon(Icons.shopping_bag_outlined,
                size: 18, color: Sem.success),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 🔒 العنوان = **أسماء المنتجات** لا رقم الفاتورة.
                  Text(s.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text(
                    [
                      dateTimeShort(s.date),
                      if (s.mode == PaymentMode.installment) tr('بالتقسيط'),
                      if (s.customerName.isNotEmpty) s.customerName,
                      '${s.pieces} ${tr('قطعة')}',
                    ].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Sem.inkSoft, fontSize: 12),
                  ),
                ],
              ),
            ),
            SellerBadge(s.createdByName, compact: true),
            const SizedBox(width: 8),
            Text(money2(s.total),
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      );

  Widget _txRow(CashTx t) {
    final incoming = t.type.isIncoming;
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Icon(incoming ? Icons.south_west : Icons.north_east,
              size: 18, color: incoming ? Sem.success : Sem.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(t.effectiveType.arabicName),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(
                  [
                    dateTimeShort(t.date),
                    if (t.accountName.isNotEmpty) t.accountName,
                    if (t.note.isNotEmpty) t.note,
                  ].join(' • '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
                ),
              ],
            ),
          ),
          SellerBadge(t.createdByName, compact: true),
          const SizedBox(width: 8),
          Text(
            '${incoming ? '+' : '−'} ${money2(t.amount)}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: incoming ? Sem.success : Sem.danger,
            ),
          ),
        ],
      ),
    );
  }
}

/// رقمٌ معروض في بطاقة.
class _Metric {
  const _Metric({
    required this.label,
    required this.value,
    required this.hint,
    required this.icon,
    required this.accent,
  });

  final String label;
  final double value;
  final String hint;
  final IconData icon;
  final Color accent;
}

/// بطاقة رقم بشريط لوني على الحافة.
///
/// الشريط على **حافة البداية** (يمين في RTL) لا على الحدّ كلّه: يميّز صنف
/// الرقم بلمحة (أخضر للفائدة، برتقالي للصندوق) بلا أن يصير كل شيء ملوّناً.
class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.metric});
  final _Metric metric;

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          GlassCard(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        metric.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
                    Icon(metric.icon, size: 18, color: metric.accent),
                  ],
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    money2(metric.value),
                    style: TextStyle(
                      color: metric.accent,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  metric.hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Sem.inkSoft, fontSize: 11),
                ),
              ],
            ),
          ),
          PositionedDirectional(
            start: 0,
            top: 8,
            bottom: 8,
            child: Container(
              width: 4,
              decoration: BoxDecoration(
                color: metric.accent,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ],
      );
}

/// قرص سحب الأرباح — **وهو مدخل صندوق النقود**.
///
/// الضغط عليه يفتح الصندوق. الجمع بينهما مقصود: سحب الأرباح هو أشيع حركة
/// يسجّلها صاحب المحل في صندوقه، فالرقم الذي يقرؤه هو نفسه الباب الذي
/// يدخل منه ليضيف حركة.
///
/// 🔒 نصّ «ليس مصروفاً» مكتوب على القرص عمداً. سحب الأرباح هو الرقم الذي
/// يسأل عنه صاحب المحل كل شهر: «أخذتُ منه فلماذا لم تنقص فائدتي؟». الجواب
/// مكتوب حيث يقع نظره على الرقم، لا في شرحٍ يقرؤه أحد.
class _WithdrawDisc extends StatelessWidget {
  const _WithdrawDisc({required this.amount, required this.accent});

  final double amount;
  final Color accent;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tr('افتح صندوق النقود'),
        child: Material(
          color: accent,
          shape: const CircleBorder(),
          elevation: 6,
          shadowColor: accent.withValues(alpha: 0.5),
          child: InkWell(
            // `push` لا `go`: الرجوع يعود إلى التقارير لا إلى نقطة البيع.
            // والمسار هو نفسه المسجَّل في الراوتر، فيمرّ بفحص الصلاحية
            // وبوابة الرقم السرّي كأي قسم آخر.
            onTap: () => context.push(Routes.cashbox),
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 138,
              height: 138,
              child: _discBody(),
            ),
          ),
        ),
      );

  Widget _discBody() => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.savings, color: Colors.white, size: 26),
            const SizedBox(height: 4),
            Text(
              tr('سحب الأرباح'),
              style: const TextStyle(
                  color: Colors.white, fontSize: 12.5),
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  money2(amount),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            Text(
              tr('ليس مصروفاً'),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 10.5,
              ),
            ),
            const SizedBox(height: 2),
            // إشارة صريحة إلى أن القرص قابل للضغط: قرصٌ ملوّن بلا أي أثر
            // للنقر يبدو زينةً، فلا يجرّبه أحد.
            Icon(Icons.touch_app_outlined,
                size: 13, color: Colors.white.withValues(alpha: 0.8)),
          ],
        );
}
