import 'convert.dart';

/// أقسام التطبيق التي تُمنح صلاحيتها للعامل، ويقفلها الرقم السرّي.
///
/// المعرّفات نصوص إنجليزية ثابتة لأنها تُخزَّن في Firestore: تغيير اسم القسم
/// المعروض لا يجوز أن يسحب الصلاحيات من العمال.
enum AppSection {
  pos('pos', 'نقطة البيع'),
  inventory('inventory', 'المخزون'),
  installments('installments', 'حسابات الزبائن'),
  suppliers('suppliers', 'الموردون'),
  purchases('purchases', 'المشتريات'),
  cashbox('cashbox', 'الصندوق'),
  reports('reports', 'التقارير'),
  capital('capital', 'رأس المال'),
  employees('employees', 'العمال'),
  orders('orders', 'الطلبات'),
  settings('settings', 'الإعدادات');

  const AppSection(this.id, this.arabicName);
  final String id;
  final String arabicName;

  static AppSection? byId(String id) {
    for (final s in AppSection.values) {
      if (s.id == id) return s;
    }
    return null;
  }
}

enum SalaryKind { daily, monthly }

/// مستخدم المحل: صاحبه أو عامل فيه.
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.name,
    required this.isOwner,
    this.sections = const {},
    this.salary = 0,
    this.salaryKind = SalaryKind.monthly,
    this.withdrawnAmount = 0,
    this.createdAt,
    this.active = true,
  });

  final String uid;
  final String email;

  /// الاسم كما يظهر في السجل والتقارير.
  final String name;
  final bool isOwner;
  final Set<AppSection> sections;
  final double salary;
  final SalaryKind salaryKind;

  /// مجموع ما سحبه العامل من الصندوق على حساب راتبه.
  final double withdrawnAmount;
  final DateTime? createdAt;
  final bool active;

  bool can(AppSection s) => isOwner || sections.contains(s);

  factory AppUser.fromMap(String uid, Map<String, dynamic> m) => AppUser(
        uid: uid,
        email: strOf(m['email']),
        name: strOf(m['name']),
        isOwner: strOf(m['role']) == 'owner',
        sections: stringsOf(m['sections'])
            .map(AppSection.byId)
            .whereType<AppSection>()
            .toSet(),
        salary: numOf(m['salary']),
        salaryKind: strOf(m['salaryKind']) == 'daily'
            ? SalaryKind.daily
            : SalaryKind.monthly,
        withdrawnAmount: numOf(m['withdrawnAmount']),
        createdAt: dateOf(m['createdAt']),
        active: boolOf(m['active'], true),
      );

  Map<String, dynamic> toMap() => {
        'email': email,
        'name': name,
        'role': isOwner ? 'owner' : 'employee',
        'sections': sections.map((s) => s.id).toList(),
        'salary': salary,
        'salaryKind': salaryKind == SalaryKind.daily ? 'daily' : 'monthly',
        'withdrawnAmount': withdrawnAmount,
        'createdAt': createdAt?.toIso8601String(),
        'active': active,
      };

  AppUser copyWith({
    String? name,
    Set<AppSection>? sections,
    double? salary,
    SalaryKind? salaryKind,
    double? withdrawnAmount,
    bool? active,
  }) =>
      AppUser(
        uid: uid,
        email: email,
        name: name ?? this.name,
        isOwner: isOwner,
        sections: sections ?? this.sections,
        salary: salary ?? this.salary,
        salaryKind: salaryKind ?? this.salaryKind,
        withdrawnAmount: withdrawnAmount ?? this.withdrawnAmount,
        createdAt: createdAt,
        active: active ?? this.active,
      );
}

/// اسم افتراضي مشتقّ من البريد: `user123@x.com` ← `user123`.
///
/// هو قبيح في السجل عمداً — لذلك حقل «اسمي في السجل» في الإعدادات موجود.
/// الاشتقاق مجرّد حتى لا يظهر سطر بلا اسم إطلاقاً في أول يوم عمل.
String nameFromEmail(String email) {
  final at = email.indexOf('@');
  final head = at > 0 ? email.substring(0, at) : email;
  return head.isEmpty ? 'مستخدم' : head;
}
