import 'package:flutter_test/flutter_test.dart';
import 'package:taqsit/features/import/xlsx_reader.dart';

/// 🔒 المحلّل اليدوي يُثبَّت باختبار **ذهاب-إياب**: نكتب ملفاً ونقرؤه ونقارن.
/// بلا هذا لا شيء يضمن أن القراءة تفهم ما تكتبه الكتابة.
void main() {
  group('ذهاب وإياب xlsx', () {
    test('جدول بسيط يعود كما كُتب', () {
      final rows = [
        ['الاسم', 'السعر', 'الكمية'],
        ['قميص قطن', '2500', '10'],
        ['بنطال', '3200.5', '4'],
      ];
      final table = readXlsx(writeXlsx(rows));
      expect(table.rows, rows);
    });

    test('العربية والرموز تعود سليمة', () {
      final rows = [
        ['منتج & آخر', 'وصف <خاص>', 'ألوان: أحمر/أزرق'],
      ];
      final table = readXlsx(writeXlsx(rows));
      expect(table.rows.first, rows.first);
    });

    test('🔒 الخلايا الفارغة تحفظ مواضع الأعمدة', () {
      // العطب الذي يحرسه: الخلية الفارغة تُحذف من XML، وبلا إعادة بنائها
      // بالفهرس تنزاح الأعمدة يساراً فيُقرأ السعر في خانة الكمية.
      final rows = [
        ['أ', '', 'ج'],
        ['', '', 'ز'],
      ];
      final table = readXlsx(writeXlsx(rows));
      expect(table.rows[0].length, 3);
      expect(table.rows[0][2], 'ج');
      expect(table.rows[1][2], 'ز');
    });

    test('أعمدة تتجاوز Z', () {
      final rows = [List.generate(30, (i) => 'c$i')];
      final table = readXlsx(writeXlsx(rows));
      expect(table.rows.first.length, 30);
      expect(table.rows.first.last, 'c29');
    });

    test('جدول فارغ لا يرمي', () {
      expect(readXlsx(writeXlsx([])).rows, isEmpty);
    });
  });

  group('CSV', () {
    test('فواصل وأسطر', () {
      final t = readCsv('الاسم,السعر\nقميص,2500\n');
      expect(t.rows.length, 2);
      expect(t.rows[1], ['قميص', '2500']);
    });

    test('الفاصلة المنقوطة مقبولة كفاصل', () {
      final t = readCsv('a;b;c');
      expect(t.rows.first, ['a', 'b', 'c']);
    });

    test('حقل مقتبس فيه فاصلة', () {
      final t = readCsv('"قميص, أزرق",2500');
      expect(t.rows.first[0], 'قميص, أزرق');
      expect(t.rows.first[1], '2500');
    });

    test('اقتباس مزدوج داخل حقل', () {
      final t = readCsv('"قال ""مرحباً""",1');
      expect(t.rows.first[0], 'قال "مرحباً"');
    });

    test('نهايات أسطر ويندوز', () {
      final t = readCsv('a,b\r\nc,d\r\n');
      expect(t.rows.length, 2);
      expect(t.rows[1], ['c', 'd']);
    });
  });

  group('الأرقام العربية', () {
    test('🔒 الأرقام العربية-الهندية تُقرأ', () {
      expect(cellNumber('١٢٥'), 125);
    });

    test('🔒 الفاصلة العشرية العربية ٫', () {
      expect(cellNumber('١٢٫٥'), closeTo(12.5, 0.001));
    });

    test('فاصل الآلاف العربي يُحذف', () {
      expect(cellNumber('١٢٬٥٠٠'), 12500);
    });

    test('فاصل الآلاف اللاتيني يُحذف', () {
      expect(cellNumber('12,500'), 12500);
    });

    test('نصّ ليس رقماً يُرجع null ولا يرمي', () {
      expect(cellNumber('قميص'), isNull);
      expect(cellNumber(''), isNull);
    });
  });

  group('مطابقة الرؤوس', () {
    const synonyms = {
      'name': ['الاسم', 'اسم المنتج', 'name', 'product'],
      'salePrice': ['سعر البيع', 'السعر', 'price', 'sale price'],
    };

    test('عربي وإنجليزي', () {
      expect(matchHeader('الاسم', synonyms), 'name');
      expect(matchHeader('Price', synonyms), 'salePrice');
    });

    test('مسافات زائدة وحروف كبيرة', () {
      expect(matchHeader('  Sale   Price  ', synonyms), 'salePrice');
    });

    test('رأس غير معروف يُرجع null', () {
      expect(matchHeader('عمود غريب', synonyms), isNull);
      expect(matchHeader('', synonyms), isNull);
    });
  });
}
