import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import '../../data/firestore_refs.dart';
import '../../data/session.dart';
import '../../firebase_options.dart';
import '../../models/product.dart';

class ProductService {
  ProductService(this.ref);
  final Ref ref;

  StoreRefs get _refs {
    final r = ref.read(refsProvider);
    if (r == null) throw StateError('لا يوجد محل — أعد تسجيل الدخول');
    return r;
  }

  /// يحفظ المنتج **ويحدّث مرآته العامة في نفس الدفعة**.
  ///
  /// 🚫 المرآة تُكتب من [Product.toPublicMap] — قائمة بيضاء صريحة لا نسخة
  /// منقوصة من `toMap()`. سعر الشراء والمورّد والباركود والكميات لا تخرج
  /// أبداً إلى `publicCatalog` الذي يقرؤه أيّ زائر بلا مصادقة.
  ///
  /// والدفعة الواحدة تمنع أسوأ الأعطال الصامتة: منتج غير منشور في المتجر
  /// لأن الكتابة الثانية فشلت وحدها ولم ينتبه أحد.
  Future<void> save(Product product) async {
    final refs = _refs;
    final doc = product.id.isEmpty
        ? refs.products.doc()
        : refs.products.doc(product.id);

    final batch = FirebaseFirestore.instance.batch();
    batch.set(doc, product.toMap(), SetOptions(merge: true));
    _mirror(batch, doc.id, product);
    await batch.commit();
  }

  void _mirror(WriteBatch batch, String id, Product product) {
    final mirror = _refs.publicProducts.doc(id);
    if (product.publishedToStore) {
      batch.set(mirror, product.toPublicMap());
    } else {
      // إلغاء النشر يحذف المرآة لا يضع فيها علماً: مستند باقٍ بحقل
      // `publishedToStore: false` يبقى مقروءاً للعلن ويسرّب اسم المنتج وسعره.
      batch.delete(mirror);
    }
  }

  /// حذف آمن: المنتج ومرآته، والصور تُسجَّل **يتيمة** ولا تُحذف.
  ///
  /// 🚫 **لا حذف من Cloudinary من التطبيق.** الحذف يتطلّب `api_secret`،
  /// ووضعه في APK يُوزَّع على الهواتف يعني تسليمه لأول من يفكّ الحزمة —
  /// ومن يملكه يستطيع محو صور المحل كلّها. الثمن: صور تبقى على الخادم،
  /// وهو ثمن مقبول مقابل مفتاح لا يُسرَّب.
  Future<void> delete(Product product) async {
    final refs = _refs;
    final batch = FirebaseFirestore.instance.batch();
    batch.delete(refs.products.doc(product.id));
    batch.delete(refs.publicProducts.doc(product.id));
    if (product.images.isNotEmpty) {
      batch.set(
        refs.settings,
        {'orphanImages': FieldValue.arrayUnion(product.images)},
        SetOptions(merge: true),
      );
    }
    await batch.commit();
  }

  /// تعديل الكمية بـ increment — لا كتابة قيمة محسوبة.
  /// جهازان يعدّلان نفس المنتج في نفس اللحظة يجب أن يتراكم أثرهما لا أن
  /// يدهس أحدهما الآخر.
  Future<void> adjustQuantity(String productId, int delta) =>
      _refs.products.doc(productId).update({
        'quantity': FieldValue.increment(delta),
      });

  /// يرفع صورة إلى Cloudinary ويُرجع رابطها الآمن.
  ///
  /// الرفع **unsigned preset**: لا سرّ في التطبيق. والضغط يتمّ هنا يدوياً
  /// لأن `image_picker` **يتجاهل `maxWidth` و`imageQuality` على ويندوز**
  /// تماماً — فترفع صورة الهاتف 4 ميغابايت كما هي وتستهلك الحصّة في أسبوع.
  Future<String> uploadImage(Uint8List bytes, {String filename = 'p.jpg'}) async {
    if (CloudinaryConfig.isPlaceholder) {
      throw StateError('حساب Cloudinary غير مضبوط بعد');
    }
    final compressed = compressImage(bytes);
    final req = http.MultipartRequest('POST', CloudinaryConfig.uploadUri)
      ..fields['upload_preset'] = CloudinaryConfig.unsignedPreset
      ..files.add(http.MultipartFile.fromBytes(
        'file',
        compressed,
        filename: filename,
      ));
    final res = await http.Response.fromStream(await req.send());
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError('فشل رفع الصورة (${res.statusCode})');
    }
    final map = jsonDecode(res.body) as Map<String, dynamic>;
    final url = '${map['secure_url'] ?? ''}';
    if (url.isEmpty) throw StateError('الرفع نجح بلا رابط');
    return url;
  }

  /// يعيد نشر كل المنتجات المنشورة إلى المرآة — لإصلاح مرآة تخلّفت.
  Future<int> republishAll(List<Product> products) async {
    final batch = FirebaseFirestore.instance.batch();
    var n = 0;
    for (final p in products) {
      _mirror(batch, p.id, p);
      n++;
      // حدّ Firestore للدفعة الواحدة 500 عملية.
      if (n % 400 == 0) await batch.commit();
    }
    await batch.commit();
    return n;
  }
}

/// ضغط يدوي: تصغير إلى 1200 بكسل وجودة 78٪.
///
/// منفصل ومُصدَّر ليختبَر: صورة 4000×3000 يجب أن تخرج أصغر بكثير.
Uint8List compressImage(Uint8List bytes, {int maxSide = 1200, int quality = 78}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return bytes; // ليست صورة معروفة — تُترك كما هي
  final longest = decoded.width > decoded.height ? decoded.width : decoded.height;
  final resized = longest <= maxSide
      ? decoded
      : img.copyResize(
          decoded,
          width: decoded.width >= decoded.height ? maxSide : null,
          height: decoded.height > decoded.width ? maxSide : null,
          interpolation: img.Interpolation.average,
        );
  return img.encodeJpg(resized, quality: quality);
}

/// يصغّر صورة الشعار إلى 512 ويرمّزها PNG/base64 لتُحفظ في إعدادات المحل.
///
/// PNG لا JPEG: الشعار يحتاج **شفافية**، وJPEG لا يدعمها فتصير الخلفية سوداء.
String encodeLogoBase64(Uint8List bytes, {int side = 512}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('تعذّر قراءة الصورة');
  final longest = decoded.width > decoded.height ? decoded.width : decoded.height;
  final resized = longest <= side
      ? decoded
      : img.copyResize(
          decoded,
          width: decoded.width >= decoded.height ? side : null,
          height: decoded.height > decoded.width ? side : null,
          interpolation: img.Interpolation.average,
        );
  return base64Encode(img.encodePng(resized));
}

final productServiceProvider = Provider<ProductService>(ProductService.new);
