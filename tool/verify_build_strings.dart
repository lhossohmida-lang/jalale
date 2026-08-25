import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// يتحقّق أن نصوص التطبيق العربية موجودة فعلاً **داخل الملف المبني**.
///
/// ⚠️ **الدرس المدفوع**: Dart يخزّن النصوص غير اللاتينية **UTF-16LE** داخل
/// `app.so` / `libapp.so`. البحث بـ grep عادي على UTF-8 يرجع «غير موجود»
/// **زوراً** فيظنّ المطوّر أن الترجمة لم تُحزَم ويطارد وهماً.
/// لذلك يفحص هذا السكربت **بالترميزين معاً** ويقول أيّهما وُجد.
void main(List<String> args) {
  final needles = <String>[
    'نقطة البيع',
    'السعر بالتقسيط',
    'القسط الشهري',
    'مجموع عند الاستلام',
    'Point de vente',
  ];

  final targets = <String>[
    'build/windows/x64/runner/Release/data/app.so',
    'build/app/intermediates/flutter/release/arm64-v8a/app.so',
    'build/app/outputs/flutter-apk/app-arm64-v8a-release.apk',
  ];

  var checked = 0;
  var failures = 0;

  for (final path in targets) {
    final file = File(path);
    if (!file.existsSync()) {
      stdout.writeln('- تخطٍّ (غير موجود): $path');
      continue;
    }
    checked++;
    final bytes = file.readAsBytesSync();
    stdout.writeln('\n=== $path (${(bytes.length / 1048576).toStringAsFixed(1)} م.ب) ===');

    for (final needle in needles) {
      final utf8Hit = indexOfBytes(bytes, Uint8List.fromList(utf8.encode(needle)));
      final utf16Hit = indexOfBytes(bytes, utf16le(needle));
      final found = utf8Hit >= 0 || utf16Hit >= 0;
      if (!found) failures++;
      final how = utf16Hit >= 0
          ? 'UTF-16LE @$utf16Hit'
          : (utf8Hit >= 0 ? 'UTF-8 @$utf8Hit' : '**غير موجود**');
      stdout.writeln('${found ? "✓" : "✗"} «$needle» — $how');
    }
  }

  if (checked == 0) {
    stderr.writeln('\nلم يُفحص شيء — ابنِ التطبيق أولاً.');
    exit(1);
  }
  if (failures > 0) {
    stderr.writeln('\n✗ $failures نصّاً غير موجود في الملفات المبنية.');
    exit(1);
  }
  stdout.writeln('\n✓ كل النصوص موجودة في الملفات المبنية.');
}

/// يرمّز نصّاً UTF-16LE كما يخزّنه Dart في الملف المبني.
Uint8List utf16le(String s) {
  final units = s.codeUnits;
  final out = Uint8List(units.length * 2);
  for (var i = 0; i < units.length; i++) {
    out[i * 2] = units[i] & 0xFF;
    out[i * 2 + 1] = (units[i] >> 8) & 0xFF;
  }
  return out;
}

int indexOfBytes(List<int> haystack, List<int> needle) {
  if (needle.isEmpty) return -1;
  final first = needle[0];
  final limit = haystack.length - needle.length;
  outer:
  for (var i = 0; i <= limit; i++) {
    if (haystack[i] != first) continue;
    for (var j = 1; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) continue outer;
    }
    return i;
  }
  return -1;
}
