import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/palettes.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/glass.dart';
import '../../data/repos.dart';
import '../../data/session.dart';
import '../../models/app_user.dart';
import '../../models/cashbox.dart';
import '../auth/login_screen.dart' show firebaseErrorAr;
import '../shell/app_drawer.dart';
import 'employee_service.dart';

class EmployeesScreen extends ConsumerWidget {
  const EmployeesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(storeUsersProvider).value ?? const <AppUser>[];
    final txs = ref.watch(cashboxProvider).value ?? const <CashTx>[];
    final me = ref.watch(currentUserProvider).value;

    return SectionScaffold(
      title: tr('العمال'),
      floatingActionButton: (me?.isOwner ?? false)
          ? FloatingActionButton.extended(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const _NewEmployeeDialog(),
              ),
              icon: const Icon(Icons.person_add_alt),
              label: Text(tr('عامل جديد')),
            )
          : null,
      body: users.isEmpty
          ? EmptyState(tr('لا يوجد عمال'), icon: Icons.badge_outlined)
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 90),
              itemCount: users.length,
              itemBuilder: (context, i) {
                final u = users[i];
                // السحوبات تُجمع من حركات الصندوق باسم العامل.
                final withdrawn = txs
                    .where((t) =>
                        t.type == CashTxType.employeeWithdrawal &&
                        t.accountId == u.uid)
                    .fold<double>(0, (s, t) => s + t.amount);

                return GlassCard(
                  margin: const EdgeInsets.only(bottom: 8),
                  onTap: (me?.isOwner ?? false)
                      ? () => showDialog<void>(
                            context: context,
                            builder: (_) => _EmployeeEditor(user: u),
                          )
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(child: SellerBadge(u.name)),
                                if (u.isOwner) ...[
                                  const SizedBox(width: 6),
                                  const Icon(Icons.workspace_premium_outlined,
                                      size: 16, color: Sem.warning),
                                ],
                              ],
                            ),
                          ),
                          Text(
                            u.salaryKind == SalaryKind.daily
                                ? '${money(u.salary)} / ${tr('يوم')}'
                                : '${money(u.salary)} / ${tr('شهر')}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(u.email,
                          style: const TextStyle(
                              color: Sem.inkSoft, fontSize: 12)),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text(
                            '${tr('السحوبات')} ${money2(withdrawn)}',
                            style: const TextStyle(
                                color: Sem.danger, fontSize: 12),
                          ),
                          const Spacer(),
                          Text(
                            u.isOwner
                                ? tr('كل الصلاحيات')
                                : trf('{0} قسم', [u.sections.length]),
                            style: const TextStyle(
                                color: Sem.inkSoft, fontSize: 12),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

/// اختيار صلاحيات الأقسام — مشترك بين الإنشاء والتعديل.
class _SectionPicker extends StatelessWidget {
  const _SectionPicker({required this.selected, required this.onChanged});

  final Set<AppSection> selected;
  final void Function(Set<AppSection>) onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final s in AppSection.values)
            FilterChip(
              label: Text(tr(s.arabicName)),
              selected: selected.contains(s),
              onSelected: (on) {
                final next = {...selected};
                if (on) {
                  next.add(s);
                } else {
                  next.remove(s);
                }
                onChanged(next);
              },
            ),
        ],
      );
}

class _NewEmployeeDialog extends ConsumerStatefulWidget {
  const _NewEmployeeDialog();

  @override
  ConsumerState<_NewEmployeeDialog> createState() =>
      _NewEmployeeDialogState();
}

class _NewEmployeeDialogState extends ConsumerState<_NewEmployeeDialog> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _salary = TextEditingController(text: '0');
  SalaryKind _kind = SalaryKind.monthly;
  // نقطة البيع مفتوحة افتراضياً: هي عمل العامل الأساسي.
  Set<AppSection> _sections = {AppSection.pos};
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_email, _password, _name, _salary]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('عامل جديد')),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _name,
                  autofocus: true,
                  decoration: InputDecoration(labelText: tr('الاسم')),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration:
                      InputDecoration(labelText: tr('البريد الإلكتروني')),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _password,
                  decoration: InputDecoration(
                    labelText: tr('كلمة المرور'),
                    helperText: tr('6 أحرف على الأقل'),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _salary,
                        keyboardType: TextInputType.number,
                        decoration:
                            InputDecoration(labelText: tr('الراتب')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<SalaryKind>(
                        initialValue: _kind,
                        decoration:
                            InputDecoration(labelText: tr('نوع الراتب')),
                        items: [
                          DropdownMenuItem(
                              value: SalaryKind.daily,
                              child: Text(tr('يومي'))),
                          DropdownMenuItem(
                              value: SalaryKind.monthly,
                              child: Text(tr('شهري'))),
                        ],
                        onChanged: (v) =>
                            setState(() => _kind = v ?? _kind),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(tr('الصلاحيات'),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                _SectionPicker(
                  selected: _sections,
                  onChanged: (s) => setState(() => _sections = s),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: const TextStyle(color: Sem.danger)),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: _busy ? null : _create,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(tr('إنشاء')),
          ),
        ],
      );

  Future<void> _create() async {
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = tr('البريد الإلكتروني غير صالح'));
      return;
    }
    if (_password.text.length < 6) {
      setState(() => _error = tr('كلمة المرور قصيرة — 6 أحرف على الأقل'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(employeeServiceProvider).createEmployee(
            email: email,
            password: _password.text,
            name: _name.text.trim(),
            sections: _sections,
            salary: parseNum(_salary.text) ?? 0,
            salaryKind: _kind,
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = tr(firebaseErrorAr(e));
          _busy = false;
        });
      }
    }
  }
}

class _EmployeeEditor extends ConsumerStatefulWidget {
  const _EmployeeEditor({required this.user});
  final AppUser user;

  @override
  ConsumerState<_EmployeeEditor> createState() => _EmployeeEditorState();
}

class _EmployeeEditorState extends ConsumerState<_EmployeeEditor> {
  late final _name = TextEditingController(text: widget.user.name);
  late final _salary = TextEditingController(text: money(widget.user.salary));
  late SalaryKind _kind = widget.user.salaryKind;
  late Set<AppSection> _sections = {...widget.user.sections};
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _salary.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('تعديل عامل')),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _name,
                  decoration: InputDecoration(labelText: tr('الاسم')),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _salary,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: tr('الراتب')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<SalaryKind>(
                        initialValue: _kind,
                        decoration:
                            InputDecoration(labelText: tr('نوع الراتب')),
                        items: [
                          DropdownMenuItem(
                              value: SalaryKind.daily,
                              child: Text(tr('يومي'))),
                          DropdownMenuItem(
                              value: SalaryKind.monthly,
                              child: Text(tr('شهري'))),
                        ],
                        onChanged: (v) => setState(() => _kind = v ?? _kind),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (!widget.user.isOwner) ...[
                  Text(tr('الصلاحيات'),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  _SectionPicker(
                    selected: _sections,
                    onChanged: (s) => setState(() => _sections = s),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: const TextStyle(color: Sem.danger)),
                ],
              ],
            ),
          ),
        ),
        actions: [
          if (!widget.user.isOwner)
            TextButton.icon(
              onPressed: _busy ? null : _delete,
              icon: const Icon(Icons.delete_outline, color: Sem.danger),
              label: Text(tr('حذف'),
                  style: const TextStyle(color: Sem.danger)),
            ),
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: Text(tr('إلغاء')),
          ),
          ElevatedButton(
            onPressed: _busy ? null : _save,
            child: Text(tr('حفظ')),
          ),
        ],
      );

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await ref.read(employeeServiceProvider).updateEmployee(
            widget.user.copyWith(
              name: _name.text.trim(),
              salary: parseNum(_salary.text) ?? 0,
              salaryKind: _kind,
              sections: _sections,
            ),
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = tr(firebaseErrorAr(e));
          _busy = false;
        });
      }
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('حذف العامل')),
        content: Text(
          tr('يُحذف من المحل ومن خريطة الدخول فلا يستطيع الوصول إلى شيء.\n'
              'حساب البريد نفسه يبقى موجوداً — حذفه يحتاج صلاحيات خادم.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('تراجع')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Sem.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('حذف')),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _busy = true);
    try {
      await ref.read(employeeServiceProvider).deleteEmployee(widget.user.uid);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          // رسالة صادقة: القواعد لا تسمح — لا «انشر القواعد».
          _error = tr(firebaseErrorAr(e));
          _busy = false;
        });
      }
    }
  }
}
