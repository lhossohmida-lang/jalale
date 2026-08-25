import 'package:intl/intl.dart';

/// تنسيق المبالغ. بلا كسور حين تكون القيمة صحيحة — «12000» أوضح من
/// «12000.00» على وصل حراري ضيّق، والكسور تظهر حين تكون حقيقية فقط.
String money(num v) {
  final rounded = (v * 100).round() / 100;
  final f = rounded == rounded.roundToDouble()
      ? NumberFormat('#,##0', 'en')
      : NumberFormat('#,##0.00', 'en');
  return f.format(rounded);
}

/// مبلغ مع الوحدة.
///
/// «د.ج» بالنقاط لا «دج»: هكذا تُكتب في الفواتير الرسمية الجزائرية، وهو ما
/// يعتاده صاحب المحل في أوراقه.
String money2(num v) => '${money(v)} د.ج';

String dateShort(DateTime d) => DateFormat('yyyy/MM/dd').format(d);
String dateTimeShort(DateTime d) => DateFormat('yyyy/MM/dd HH:mm').format(d);
String timeShort(DateTime d) => DateFormat('HH:mm').format(d);
String monthLabel(DateTime d) => DateFormat('MM/yyyy').format(d);

/// تحويل الأرقام العربية-الهندية والفاصلة العشرية العربية `٫` إلى اللاتينية.
///
/// لماذا؟ لأن ملفات الاستيراد التي يكتبها المورّدون بالعربية تحتوي «١٢٫٥»،
/// و`double.parse` عليها يرمي. الاستيراد كان يفشل بصفوف كاملة لهذا وحده.
String normalizeDigits(String input) {
  const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
  const easternIndic = '۰۱۲۳۴۵۶۷۸۹';
  final buf = StringBuffer();
  for (final rune in input.runes) {
    final ch = String.fromCharCode(rune);
    final ai = arabicIndic.indexOf(ch);
    if (ai >= 0) {
      buf.write(ai);
      continue;
    }
    final ei = easternIndic.indexOf(ch);
    if (ei >= 0) {
      buf.write(ei);
      continue;
    }
    if (ch == '٫') {
      buf.write('.');
      continue;
    }
    // فاصل الآلاف العربي يُحذف لا يُترجم — «١٢٬٥٠٠» يصير 12500.
    if (ch == '٬') continue;
    buf.write(ch);
  }
  return buf.toString();
}

/// تحليل رقم متسامح: يقبل الأرقام العربية والفواصل والمسافات.
double? parseNum(String? raw) {
  if (raw == null) return null;
  var s = normalizeDigits(raw).trim();
  if (s.isEmpty) return null;
  s = s.replaceAll(',', '').replaceAll(' ', '').replaceAll(' ', '');
  return double.tryParse(s);
}

int? parseInt(String? raw) => parseNum(raw)?.round();

/// اليوم بلا وقت.
DateTime dayStart(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime dayEnd(DateTime d) => DateTime(d.year, d.month, d.day, 23, 59, 59, 999);

/// بداية الأسبوع (السبت — أول أيام الأسبوع في الجزائر).
DateTime weekStart(DateTime d) {
  final day = dayStart(d);
  // DateTime.saturday == 6؛ الفرق من السبت الماضي.
  final delta = (day.weekday - DateTime.saturday + 7) % 7;
  return day.subtract(Duration(days: delta));
}

DateTime monthStart(DateTime d) => DateTime(d.year, d.month);

/// «منذ ٣ أيام» وما شابه — للسجل والتنبيهات.
String relativeDays(DateTime from, DateTime to) {
  final days = dayStart(to).difference(dayStart(from)).inDays;
  if (days == 0) return 'اليوم';
  if (days == 1) return 'أمس';
  if (days < 0) return 'بعد ${-days} يوم';
  return 'منذ $days يوم';
}
