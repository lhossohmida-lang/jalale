import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../../core/utils/format.dart';

/// محلّل xlsx **مكتوب يدوياً** فوق `archive` + `xml`.
///
/// 🔒 لماذا لا حزمة جاهزة؟ لأن `excel` و`spreadsheet_decoder` تقيّدان `xml`
/// عند الإصدار 6، وحزمة `pdf` — وهي قلب الطباعة في هذا التطبيق — تتطلّب
/// `xml ^7`. لا يمكن إرضاء الطرفين، والطباعة أهمّ من راحة الاستيراد.
///
/// ملف xlsx هو zip فيه XML: `xl/worksheets/sheet1.xml` للخلايا،
/// و`xl/sharedStrings.xml` لجدول النصوص المشتركة.
class SheetTable {
  const SheetTable(this.rows);

  /// صفوف من خلايا نصّية. الصفوف غير المتساوية الطول واردة وطبيعية.
  final List<List<String>> rows;

  bool get isEmpty => rows.isEmpty;
}

/// يقرأ أول ورقة في ملف xlsx.
SheetTable readXlsx(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);

  ArchiveFile? find(String name) {
    for (final f in archive.files) {
      if (f.name == name) return f;
    }
    return null;
  }

  // جدول النصوص المشتركة: خلايا النصّ في xlsx تخزّن **فهرساً** فيه لا النصّ.
  final shared = <String>[];
  final sharedFile = find('xl/sharedStrings.xml');
  if (sharedFile != null) {
    final doc = XmlDocument.parse(utf8.decode(sharedFile.content as List<int>));
    for (final si in doc.findAllElements('si')) {
      // النصّ قد يكون مجزّأً على عدّة عناصر `t` حين يحمل تنسيقاً مختلطاً؛
      // ضمّها إلزامي وإلا قُرئ «قميص أزرق» كـ«قميص» وحدها.
      shared.add(si.findAllElements('t').map((t) => t.innerText).join());
    }
  }

  final sheetFile = find('xl/worksheets/sheet1.xml') ??
      archive.files
          .where((f) => f.name.startsWith('xl/worksheets/'))
          .firstOrNull;
  if (sheetFile == null) return const SheetTable([]);

  final doc = XmlDocument.parse(utf8.decode(sheetFile.content as List<int>));
  final rows = <List<String>>[];

  for (final row in doc.findAllElements('row')) {
    final cells = <int, String>{};
    for (final c in row.findAllElements('c')) {
      final refAttr = c.getAttribute('r') ?? '';
      final col = _columnIndex(refAttr);
      final type = c.getAttribute('t');

      String value;
      if (type == 's') {
        // فهرس في جدول النصوص المشتركة.
        final idx = int.tryParse(c.findElements('v').firstOrNull?.innerText ?? '');
        value = (idx != null && idx >= 0 && idx < shared.length)
            ? shared[idx]
            : '';
      } else if (type == 'inlineStr') {
        value = c.findAllElements('t').map((t) => t.innerText).join();
      } else {
        value = c.findElements('v').firstOrNull?.innerText ?? '';
      }
      cells[col] = value;
    }
    if (cells.isEmpty) {
      rows.add(const []);
      continue;
    }
    // الخلايا الفارغة تُحذف من XML تماماً؛ إعادة بنائها بالفهرس إلزامية
    // وإلا انزاحت الأعمدة يساراً وقُرئ السعر في خانة الكمية.
    final width = cells.keys.reduce((a, b) => a > b ? a : b) + 1;
    rows.add(List.generate(width, (i) => cells[i] ?? ''));
  }

  return SheetTable(rows);
}

/// يحوّل مرجع خلية (`B7`) إلى فهرس عمود صفري (`1`).
int _columnIndex(String ref) {
  var index = 0;
  for (final code in ref.codeUnits) {
    if (code >= 65 && code <= 90) {
      index = index * 26 + (code - 64);
    } else if (code >= 97 && code <= 122) {
      index = index * 26 + (code - 96);
    } else {
      break;
    }
  }
  return index > 0 ? index - 1 : 0;
}

/// قارئ CSV بسيط يدعم الحقول المقتبسة والفواصل داخلها.
SheetTable readCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;

  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (inQuotes) {
      if (ch == '"') {
        // اقتباس مزدوج داخل حقل مقتبس = اقتباس واحد حرفي.
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(ch);
      }
      continue;
    }
    switch (ch) {
      case '"':
        inQuotes = true;
      case ',':
      case ';':
        row.add(field.toString());
        field.clear();
      case '\n':
        row.add(field.toString());
        field.clear();
        rows.add(row);
        row = <String>[];
      case '\r':
        break;
      default:
        field.write(ch);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    rows.add(row);
  }
  return SheetTable(rows);
}

/// يكتب جدولاً إلى xlsx — للتصدير وللاختبار الذهاب-إياب.
///
/// الكتابة بأبسط شكل صالح: خلايا `inlineStr` بلا جدول نصوص مشتركة. الملف
/// أكبر قليلاً لكنه يُفتح في Excel وLibreOffice، والبساطة هنا تعني أن
/// الاختبار يثبّت المحلّل فعلاً لا يثبّت اتفاقاً بينه وبين كاتبٍ معقّد.
Uint8List writeXlsx(List<List<String>> rows) {
  final buf = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
    ..write('<worksheet xmlns="http://schemas.openxmlformats.org/'
        'spreadsheetml/2006/main"><sheetData>');

  for (var r = 0; r < rows.length; r++) {
    buf.write('<row r="${r + 1}">');
    for (var c = 0; c < rows[r].length; c++) {
      final ref = '${_columnName(c)}${r + 1}';
      buf.write('<c r="$ref" t="inlineStr"><is><t>');
      buf.write(_escapeXml(rows[r][c]));
      buf.write('</t></is></c>');
    }
    buf.write('</row>');
  }
  buf.write('</sheetData></worksheet>');

  const contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/'
      'content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-'
      'package.relationships+xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.'
      'openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/'
      'vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
      '</Types>';

  const rels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/'
      'relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/'
      'officeDocument/2006/relationships/officeDocument" Target="xl/'
      'workbook.xml"/></Relationships>';

  const workbook = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/'
      'main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/'
      'relationships"><sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/>'
      '</sheets></workbook>';

  const workbookRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/'
      'relationships"><Relationship Id="rId1" Type="http://schemas.'
      'openxmlformats.org/officeDocument/2006/relationships/worksheet" '
      'Target="worksheets/sheet1.xml"/></Relationships>';

  final archive = Archive();
  void add(String name, String content) {
    final data = utf8.encode(content);
    archive.add(ArchiveFile.bytes(name, data));
  }

  add('[Content_Types].xml', contentTypes);
  add('_rels/.rels', rels);
  add('xl/workbook.xml', workbook);
  add('xl/_rels/workbook.xml.rels', workbookRels);
  add('xl/worksheets/sheet1.xml', buf.toString());

  return Uint8List.fromList(ZipEncoder().encode(archive));
}

String _columnName(int index) {
  var i = index;
  final out = StringBuffer();
  do {
    out.write(String.fromCharCode(65 + (i % 26)));
    i = i ~/ 26 - 1;
  } while (i >= 0);
  return String.fromCharCodes(out.toString().codeUnits.reversed);
}

String _escapeXml(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

/// يطابق رأس عمود على حقل معروف عبر جدول مرادفات.
///
/// المرادفات عربية وإنجليزية معاً لأن ملفات الموردين تأتي بالاثنين، وأحياناً
/// بمسافات زائدة أو حروف كبيرة.
String? matchHeader(String raw, Map<String, List<String>> synonyms) {
  final norm = raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  if (norm.isEmpty) return null;
  for (final entry in synonyms.entries) {
    for (final syn in entry.value) {
      if (norm == syn.toLowerCase()) return entry.key;
    }
  }
  return null;
}

/// يقرأ رقماً من خلية بتسامح: أرقام عربية، فاصلة عشرية `٫`، فواصل آلاف.
double? cellNumber(String raw) => parseNum(raw);
