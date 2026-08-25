import 'dart:io';

import 'package:image/image.dart' as img;

/// يولّد `assets/images/logo_mark.png` بخلفية **شفّافة**.
///
/// 🔒 لماذا الشفافية شرط؟ لأن الشعار يُلوَّن في الواجهة بـ
/// `Image.asset(color: …, colorBlendMode: BlendMode.srcIn)`، و`srcIn` تصبغ
/// **كل بكسل معتم**. لو بقيت الخلفية بيضاء معتمة لصار الشعار مربّعاً مصمتاً
/// بلون واحد بدل شكله — وهو عطبٌ يظهر فقط بعد التلوين فيبدو مُحيّراً.
///
/// الطريقة: **القتامة ← ألفا**. البكسل الفاتح يصير شفّافاً والداكن معتماً،
/// فيُحفظ شكل الرسم مهما كانت خلفية المصدر.
///
/// شغّله بـ: `dart run tool/make_logo_asset.dart`
void main(List<String> args) {
  final sourcePath = args.isNotEmpty ? args.first : 'tool/assets/logo_source.png';
  final source = File(sourcePath);
  if (!source.existsSync()) {
    stderr.writeln('لم يُعثَر على المصدر: $sourcePath');
    exit(1);
  }

  final decoded = img.decodeImage(source.readAsBytesSync());
  if (decoded == null) {
    stderr.writeln('تعذّر قراءة الصورة');
    exit(1);
  }

  const side = 512;
  final resized = img.copyResize(
    decoded,
    width: side,
    height: side,
    interpolation: img.Interpolation.cubic,
  );

  final out = img.Image(width: side, height: side, numChannels: 4);
  var opaque = 0;

  for (var y = 0; y < side; y++) {
    for (var x = 0; x < side; x++) {
      final p = resized.getPixel(x, y);

      // القتامة المُدرَكة (luma). الأوزان ليست اعتباطية: العين أحسّ بالأخضر
      // وأقلّ حسّاً بالأزرق، ومتوسّط حسابي بسيط يجعل الأزرق الداكن يبدو فاتحاً.
      final luma = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;

      // ألفا المصدر تُحترم: بكسل شفّاف أصلاً يبقى شفّافاً مهما كان لونه.
      final sourceAlpha = p.a / 255.0;
      final alpha = ((255 - luma) * sourceAlpha).round().clamp(0, 255);

      if (alpha > 20) opaque++;

      // اللون أسود موحّد: `srcIn` تستبدله بلون الواجهة على أي حال، والأسود
      // يجعل الأصل مقروءاً حين يُعرض بلا تلوين.
      out.setPixelRgba(x, y, 0, 0, 0, alpha);
    }
  }

  final dir = Directory('assets/images');
  dir.createSync(recursive: true);
  final target = File('${dir.path}/logo_mark.png');
  target.writeAsBytesSync(img.encodePng(out));

  final ratio = opaque / (side * side) * 100;
  stdout.writeln('✓ ${target.path} ($side×$side)');
  // التحقّق مطبوع: نسبة معقولة تعني أن الشكل حُفظ.
  stdout.writeln('نسبة البكسلات المعتمة: ${ratio.toStringAsFixed(1)}٪');

  if (ratio < 2) {
    stderr.writeln(
      '⚠ النسبة منخفضة جداً — المصدر فاتح كلّه؟ الشعار سيظهر شبه خالٍ.',
    );
    exit(1);
  }
  if (ratio > 92) {
    stderr.writeln(
      '⚠ النسبة عالية جداً — المصدر داكن كلّه؟ الشعار سيظهر مربّعاً مصمتاً.',
    );
    exit(1);
  }
}
