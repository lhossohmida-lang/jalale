import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

import '../../data/firestore_refs.dart';
import '../../data/session.dart';
import '../../models/store_settings.dart';

class SettingsService {
  SettingsService(this.ref);
  final Ref ref;

  StoreRefs get _refs {
    final r = ref.read(refsProvider);
    if (r == null) throw StateError('لا يوجد محل — أعد تسجيل الدخول');
    return r;
  }

  /// حفظ الإعدادات.
  ///
  /// 🔒 **هوية المتجر تُنشر للمرآة العامة في نفس الدفعة.**
  ///
  /// أسوأ الأعطال الصامتة: يغيّر صاحب المحل اسم متجره أو هاتفه في التطبيق،
  /// يُحفظ بنجاح، ويبقى الموقع على الاسم القديم **بلا أي خطأ** — لا رسالة
  /// ولا مؤشّر، فقط زبائن يتّصلون برقم قديم. الدفعة الواحدة تجعل نسيان
  /// المرآة مستحيلاً بنيوياً.
  Future<void> save(StoreSettings settings) async {
    final refs = _refs;
    final batch = FirebaseFirestore.instance.batch();
    batch.set(refs.settings, settings.toMap(), SetOptions(merge: true));
    // القائمة البيضاء في toStorefrontMap تمنع تسريب تجزئة الرقم السرّي
    // وأي إعداد داخلي إلى صفحة يقرؤها أي زائر.
    batch.set(refs.storefront, settings.toStorefrontMap());
    // الأقسام تُنشر في مستند مستقلّ: المتجر يعرض بطاقاتها قبل أن يقرأ أي
    // منتج، وحشرها في مستند الهوية كان سيُضخّمه بلا داعٍ.
    batch.set(refs.publicDepartments, {
      'departments': settings.departments.map((d) => d.toPublicMap()).toList(),
      'updatedAt': DateTime.now().toIso8601String(),
    });
    await batch.commit();
  }

  /// حفظ حقول معدودة بلا لمس البقية.
  Future<void> patch(Map<String, dynamic> fields) =>
      _refs.settings.set(fields, SetOptions(merge: true));

  /// يصغّر صورة الشعار ويرمّزها base64.
  ///
  /// 512 بكسل حدٌّ مقصود: مستند Firestore أقصاه ميغابايت واحد، وصورة هاتف
  /// حديث خامّاً تتجاوزه وحدها فيفشل الحفظ كلّه برسالة عن حجم المستند.
  /// والضغط هنا يدوي لأن `image_picker` **يتجاهل maxWidth وimageQuality على
  /// ويندوز** — الاعتماد عليه كان يمرّر الصورة الأصلية كما هي.
  static String encodeLogo(Uint8List raw, {int maxSide = 512}) {
    final decoded = img.decodeImage(raw);
    if (decoded == null) throw const FormatException('تعذّر قراءة الصورة');

    final resized = decoded.width > maxSide || decoded.height > maxSide
        ? img.copyResize(
            decoded,
            width: decoded.width >= decoded.height ? maxSide : null,
            height: decoded.height > decoded.width ? maxSide : null,
            interpolation: img.Interpolation.average,
          )
        : decoded;

    // PNG لا JPEG: الشعار يحتاج شفافية، وJPEG يملأها أسود.
    return base64Encode(img.encodePng(resized));
  }
}

final settingsServiceProvider =
    Provider<SettingsService>(SettingsService.new);
