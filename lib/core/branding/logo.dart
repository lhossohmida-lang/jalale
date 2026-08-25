import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/session.dart';

/// الشعار المضمَّن في التطبيق — آخر حلقة في سلسلة السقوط.
/// يولّده `tool/make_logo_asset.dart` بخلفية شفّافة ليكون قابلاً للتلوين.
const bundledLogoAsset = 'assets/images/logo_mark.png';

/// بايتات شعار المحل المخصَّص، **مفكوكة الترميز مرّة واحدة**.
///
/// لماذا في Provider لا في `build`؟ لأن `base64Decode` لصورة 512×512 يكلّف
/// مللي ثانية أو أكثر؛ استدعاؤه في `build` يعني تنفيذه في **كل إطار** لكل
/// شاشة تعرض الشعار — وهو ما يجعل التمرير يتقطّع بسبب صورة ثابتة لا تتغيّر.
/// Riverpod يحتفظ بالناتج ولا يعيد الفكّ إلا حين يتغيّر النصّ فعلاً.
final customLogoBytesProvider = Provider<Uint8List?>((ref) {
  final b64 = ref.watch(settingsValueProvider).logoBase64;
  if (b64.isEmpty) return null;
  try {
    final bytes = base64Decode(b64);
    return bytes.isEmpty ? null : bytes;
  } on FormatException {
    // شعار تالف لا يُسقط شيئاً: السلسلة تسقط إلى المضمَّن.
    return null;
  }
});

/// مصدر صورة الشعار للعرض: **مخصَّص ← مضمَّن**.
final logoImageProvider = Provider<ImageProvider>((ref) {
  final bytes = ref.watch(customLogoBytesProvider);
  if (bytes != null) return MemoryImage(bytes);
  return const AssetImage(bundledLogoAsset);
});

class Watermark {
  const Watermark(this.image, this.opacity);
  final ImageProvider? image;
  final double opacity;
}

/// العلامة المائية خلف كل الشاشات: 62٪ من العرض، وشفافيتها من الإعدادات.
final watermarkProvider = Provider<Watermark>((ref) {
  final s = ref.watch(settingsValueProvider);
  final image = ref.watch(logoImageProvider);
  // شفافية صفر تعني «مطفأة» — فلا نرسم شيئاً أصلاً بدل رسم طبقة غير مرئية.
  if (s.watermarkOpacity <= 0.001) return const Watermark(null, 0);
  return Watermark(image, s.watermarkOpacity.clamp(0.0, 0.4));
});
