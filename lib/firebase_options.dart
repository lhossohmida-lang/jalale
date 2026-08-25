import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// إعدادات مشروع Firebase الخاص بالمحل: `jalale-e5612`.
///
/// هذا المحل **لا يشارك مشروع KMSAN**: مشروع مستقلّ ببياناته ومستخدميه
/// وقواعده.
///
/// ملاحظة أمنية: هذه المفاتيح **ليست أسراراً**. مفتاح Firebase للعميل معرّفٌ
/// للمشروع لا كلمة مرور؛ الحماية كلّها في `firestore.rules` لا في إخفائه —
/// وهو يظهر أصلاً في أي تطبيق ويب يستعمل Firebase. الأسرار الحقيقية (مفاتيح
/// التوقيع، مفتاح إدارة Cloudinary) لا تدخل هذا الملف ولا أي ملف في المستودع.
abstract final class DefaultFirebaseOptions {
  /// تبقى للتوافق مع شاشة «غير مهيّأ»: صارت false بعد وصول البيانات.
  static bool get isPlaceholder => false;

  static const projectId = 'jalale-e5612';
  static const messagingSenderId = '291163202127';
  static const storageBucket = 'jalale-e5612.firebasestorage.app';
  static const authDomain = 'jalale-e5612.firebaseapp.com';

  /// مفتاح تطبيق أندرويد — من `android/app/google-services.json`.
  /// يجب أن يبقى مطابقاً للملف وإلا فشلت المصادقة على الهاتف وحده.
  static const _androidApiKey = 'AIzaSyCFNGmFtgjTx5Um5YIIyTmIX64kIU8DL3k';
  static const _androidAppId = '1:291163202127:android:1b84681c404186fc7fc03a';

  /// إعدادات الويب — يستعملها **ويندوز** أيضاً.
  ///
  /// لماذا معرّف تطبيق الويب على ويندوز؟ لأن Firebase لا يسجّل «تطبيق ويندوز»
  /// أصلاً؛ حزمة firebase_core لسطح المكتب تستهلك إعدادات الويب. هذا ما تفعله
  /// `flutterfire configure` نفسها.
  static const _webApiKey = 'AIzaSyBsOn2dHSNcyt5ou4rjcXM95KvXX_IWEIw';
  static const _webAppId = '1:291163202127:web:7bf5b8d772c560a07fc03a';
  static const _measurementId = 'G-QFQW2T33JR';

  static FirebaseOptions get currentPlatform => switch (defaultTargetPlatform) {
        TargetPlatform.android => const FirebaseOptions(
            apiKey: _androidApiKey,
            appId: _androidAppId,
            messagingSenderId: messagingSenderId,
            projectId: projectId,
            storageBucket: storageBucket,
          ),
        _ => const FirebaseOptions(
            apiKey: _webApiKey,
            appId: _webAppId,
            messagingSenderId: messagingSenderId,
            projectId: projectId,
            storageBucket: storageBucket,
            authDomain: authDomain,
            measurementId: _measurementId,
          ),
      };
}

/// حساب Cloudinary للمحل — لرفع صور المنتجات.
///
/// لماذا Cloudinary لا Firebase Storage؟ لأن Storage صار يتطلّب بطاقة بنكية
/// لتفعيل الخطّة، وهذا عائق حقيقي لمحل صغير. الرفع بـ **unsigned preset**
/// لا يحتاج سرّاً في التطبيق.
///
/// 🚫 **مفتاح الإدارة (api_secret) لا يدخل الكود أبداً.** بدونه لا يستطيع
/// التطبيق حذف الصور من Cloudinary — ولذلك تُسجَّل الصور اليتيمة في إعدادات
/// المحل بدل حذفها. مفتاحٌ في APK يُوزَّع هو مفتاحٌ مسلَّم لأول من يفكّه،
/// ومن يملكه يستطيع محو صور المحل كلّها.
abstract final class CloudinaryConfig {
  static const cloudName = 'zqmj11pm';
  static const unsignedPreset = 'jalale';

  static bool get isPlaceholder => false;

  static Uri get uploadUri =>
      Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload');
}
