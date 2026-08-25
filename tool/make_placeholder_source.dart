import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

/// يولّد شعاراً **مؤقّتاً** ليعمل خطّ الأنابيب قبل وصول شعار المحل الحقيقي.
///
/// استبدل `tool/assets/logo_source.png` بشعار المحل ثم أعد تشغيل:
/// `dart run tool/make_logo_asset.dart` و`dart run tool/generate_icons.dart`.
///
/// ⚠️ الرسم **بكسلاً بكسلاً** لا بدوال `fillCircle`: تمرير لون شفّاف إلى
/// دوال الرسم في `package:image` **يمزجه** بما تحته ولا يمسحه، فتخرج الحلقة
/// قرصاً مصمتاً. الحساب المباشر لا يحتمل هذا اللبس.
void main() {
  const side = 1024;
  const c = side / 2;

  final im = img.Image(width: side, height: side, numChannels: 4);
  final clear = img.ColorRgba8(0, 0, 0, 0);
  final ink = img.ColorRgba8(36, 49, 56, 255);

  // أعمدة ثلاثة متدرّجة ترمز إلى أقساط متتابعة.
  const barWidth = 58.0;
  final bars = <({double x, double top})>[
    (x: c - 200, top: c + 250 - 170),
    (x: c, top: c + 250 - 285),
    (x: c + 200, top: c + 250 - 400),
  ];

  for (var y = 0; y < side; y++) {
    for (var x = 0; x < side; x++) {
      final dx = x - c;
      final dy = y - c;
      final r = math.sqrt(dx * dx + dy * dy);

      // حلقة خارجية مفتوحة من الأسفل — تُحسب بالمسافة لا بالرسم.
      final onRing = r <= 470 && r >= 436;
      final angle = math.atan2(dy, dx);
      final inGap = angle > 0.6 && angle < 2.54; // فتحة أسفل الحلقة
      var solid = onRing && !inGap;

      if (!solid) {
        for (final b in bars) {
          if ((x - b.x).abs() <= barWidth / 2 &&
              y >= b.top &&
              y <= c + 250) {
            solid = true;
            break;
          }
        }
      }

      im.setPixel(x, y, solid ? ink : clear);
    }
  }

  Directory('tool/assets').createSync(recursive: true);
  File('tool/assets/logo_source.png').writeAsBytesSync(img.encodePng(im));

  var opaque = 0;
  for (var y = 0; y < side; y++) {
    for (var x = 0; x < side; x++) {
      if (im.getPixel(x, y).a > 20) opaque++;
    }
  }
  stdout.writeln('✓ tool/assets/logo_source.png (مؤقّت — استبدله بشعار المحل)');
  stdout.writeln(
    'نسبة البكسلات المعتمة: '
    '${(opaque / (side * side) * 100).toStringAsFixed(1)}٪',
  );
}
