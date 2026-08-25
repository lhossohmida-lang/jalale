import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// يولّد كل أيقونات التطبيق من **مصدر واحد**.
///
/// المصدر `tool/assets/logo_source.png` — **خارج `assets/` عمداً**: كل ما في
/// `assets/` يُحزَم داخل التطبيق ويُشحن إلى كل هاتف، وصورة المصدر الكبيرة لا
/// يقرؤها أحد وقت التشغيل. مكانها هنا يوفّر حجمها في كل نسخة.
///
/// شغّله بـ: `dart run tool/generate_icons.dart`
void main(List<String> args) {
  final sourcePath = args.isNotEmpty ? args.first : 'tool/assets/logo_source.png';
  final source = File(sourcePath);
  if (!source.existsSync()) {
    stderr.writeln('لم يُعثَر على المصدر: $sourcePath');
    stderr.writeln('ضع شعار المحل (PNG مربّع، 1024 على الأقل) هناك.');
    exit(1);
  }

  final decoded = img.decodeImage(source.readAsBytesSync());
  if (decoded == null) {
    stderr.writeln('تعذّر قراءة الصورة');
    exit(1);
  }
  stdout.writeln('المصدر: ${decoded.width}×${decoded.height}');

  // ————— أيقونات أندرويد الخمس —————
  const androidSizes = <String, int>{
    'mipmap-mdpi': 48,
    'mipmap-hdpi': 72,
    'mipmap-xhdpi': 96,
    'mipmap-xxhdpi': 144,
    'mipmap-xxxhdpi': 192,
  };
  for (final entry in androidSizes.entries) {
    final dir = Directory('android/app/src/main/res/${entry.key}');
    dir.createSync(recursive: true);
    final resized = img.copyResize(
      decoded,
      width: entry.value,
      height: entry.value,
      interpolation: img.Interpolation.cubic,
    );
    File('${dir.path}/ic_launcher.png')
        .writeAsBytesSync(img.encodePng(resized));
    stdout.writeln('✓ ${entry.key}/ic_launcher.png (${entry.value}px)');
  }

  // ————— أيقونة ويندوز: ملف ICO واحد بسبعة مقاسات —————
  //
  // 🔒 السبعة كلّها ضرورية. ويندوز يختار المقاس الأقرب لما يعرضه؛ لو وُجد
  // مقاس واحد كبير فقط لكبّره أو صغّره بخوارزمية رديئة، فتظهر الأيقونة
  // مهترئة في شريط المهام وقائمة ابدأ — وهي أوّل ما يراه المستخدم.
  const icoSizes = [16, 24, 32, 48, 64, 128, 256];
  final icoDir = Directory('windows/runner/resources');
  icoDir.createSync(recursive: true);
  final icoPath = '${icoDir.path}/app_icon.ico';
  File(icoPath).writeAsBytesSync(buildIco(decoded, icoSizes));
  stdout.writeln('✓ app_icon.ico (${icoSizes.join(', ')})');

  // ————— favicon للموقع —————
  final favDir = Directory('storefront/public');
  favDir.createSync(recursive: true);
  File('${favDir.path}/favicon.png').writeAsBytesSync(
    img.encodePng(img.copyResize(decoded, width: 64, height: 64)),
  );
  stdout.writeln('✓ storefront/public/favicon.png');

  // التحقّق من بنية ICO — لا نثق بأننا كتبناها صحيحة، نقرؤها ونعدّها.
  final report = verifyIco(File(icoPath).readAsBytesSync());
  stdout.writeln(report.ok
      ? '✓ فحص ICO: ${report.count} صورة — ${report.sizes.join(', ')}'
      : '✗ فحص ICO فشل: ${report.message}');
  if (!report.ok) exit(1);
}

/// يكتب ملف ICO **يدوياً**.
///
/// البنية: ترويسة 6 بايت + مدخل 16 بايت لكل صورة + بيانات الصور (PNG).
/// تُكتب يدوياً لأن `package:image` لا يصدّر ICO متعدّد المقاسات.
Uint8List buildIco(img.Image source, List<int> sizes) {
  final images = <Uint8List>[];
  for (final size in sizes) {
    final resized = img.copyResize(
      source,
      width: size,
      height: size,
      interpolation: img.Interpolation.cubic,
    );
    images.add(Uint8List.fromList(img.encodePng(resized)));
  }

  const headerSize = 6;
  const entrySize = 16;
  final out = BytesBuilder();

  // الترويسة: محجوز(2) + النوع 1=ICO(2) + العدد(2)
  out.add(_u16(0));
  out.add(_u16(1));
  out.add(_u16(sizes.length));

  var offset = headerSize + entrySize * sizes.length;
  for (var i = 0; i < sizes.length; i++) {
    final size = sizes[i];
    final data = images[i];
    out.add(Uint8List.fromList([
      // 256 يُكتب صفراً في ICO — الحقل بايت واحد فلا يتّسع لـ256.
      size >= 256 ? 0 : size,
      size >= 256 ? 0 : size,
      0, // عدد ألوان اللوحة: 0 لصور الألوان الكاملة
      0, // محجوز
    ]));
    out.add(_u16(1)); // مستويات الألوان
    out.add(_u16(32)); // بتّات لكل بكسل
    out.add(_u32(data.length));
    out.add(_u32(offset));
    offset += data.length;
  }

  for (final data in images) {
    out.add(data);
  }
  return out.toBytes();
}

class IcoReport {
  const IcoReport(this.ok, this.count, this.sizes, [this.message = '']);
  final bool ok;
  final int count;
  final List<int> sizes;
  final String message;
}

/// يقرأ ملف ICO ويتحقّق من بنيته — الكتابة وحدها لا تُصدَّق.
IcoReport verifyIco(Uint8List bytes) {
  if (bytes.length < 6) return const IcoReport(false, 0, [], 'الملف قصير جداً');
  final type = bytes[2] | (bytes[3] << 8);
  if (type != 1) return IcoReport(false, 0, const [], 'النوع $type ليس ICO');

  final count = bytes[4] | (bytes[5] << 8);
  if (count == 0) return const IcoReport(false, 0, [], 'لا صور في الملف');

  final sizes = <int>[];
  for (var i = 0; i < count; i++) {
    final base = 6 + i * 16;
    if (base + 16 > bytes.length) {
      return IcoReport(false, count, sizes, 'مدخل $i مقطوع');
    }
    final w = bytes[base] == 0 ? 256 : bytes[base];
    final length = bytes[base + 8] |
        (bytes[base + 9] << 8) |
        (bytes[base + 10] << 16) |
        (bytes[base + 11] << 24);
    final offset = bytes[base + 12] |
        (bytes[base + 13] << 8) |
        (bytes[base + 14] << 16) |
        (bytes[base + 15] << 24);
    if (offset + length > bytes.length) {
      return IcoReport(false, count, sizes, 'صورة $i خارج حدود الملف');
    }
    sizes.add(w);
  }
  return IcoReport(true, count, sizes);
}

Uint8List _u16(int v) => Uint8List.fromList([v & 0xFF, (v >> 8) & 0xFF]);

Uint8List _u32(int v) => Uint8List.fromList([
      v & 0xFF,
      (v >> 8) & 0xFF,
      (v >> 16) & 0xFF,
      (v >> 24) & 0xFF,
    ]);
