import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taqsit/models/product.dart';
import 'package:taqsit/models/store_settings.dart';

/// 🚫 **قاعدة التسريب الذهبية.**
///
/// `publicCatalog` يقرؤه أيّ زائر على الإنترنت بلا مصادقة. هذه الاختبارات
/// تحرس ثلاث طبقات معاً حتى لا تكفي غفلةٌ واحدة لتسريب بيانات المحل:
/// 1. أن المرآة لا تحوي حقلاً ممنوعاً.
/// 2. أن قائمة الحقول في الكود مطابقة لما تُخرجه الدالة فعلاً.
/// 3. أن **قواعد الأمان** تحمل نفس القائمة حرفاً بحرف.
void main() {
  const secretFields = [
    'purchasePrice',
    'supplierId',
    'supplierName',
    'barcode',
    'quantity',
  ];

  const product = Product(
    id: 'p1',
    name: 'قميص',
    description: 'قطن',
    purchasePrice: 1500,
    salePrice: 2500,
    quantity: 7,
    type: 'قمصان',
    barcode: '12345678',
    sizes: ['M', 'L'],
    colors: [ProductColor('أزرق', 0xFF2196F3)],
    images: ['https://res.cloudinary.com/x/a.jpg'],
    publishedToStore: true,
    supplierId: 'sup1',
    supplierName: 'مورّد الجملة',
  );

  group('مرآة المنتج', () {
    test('🚫 لا حقل ممنوع في المرآة العامة', () {
      final public = product.toPublicMap();
      for (final f in secretFields) {
        expect(public.containsKey(f), isFalse,
            reason: 'الحقل «$f» يجب ألّا يخرج إلى publicCatalog إطلاقاً');
      }
    });

    test('🚫 لا قيمة سرّية مسرَّبة حتى تحت اسم آخر', () {
      final values = product.toPublicMap().values.map((v) => '$v').join('|');
      expect(values.contains('1500'), isFalse, reason: 'سعر الشراء');
      expect(values.contains('12345678'), isFalse, reason: 'الباركود');
      expect(values.contains('مورّد الجملة'), isFalse, reason: 'اسم المورّد');

      // الكمية تُنشر منطقياً فقط. تُستعمل قيمة مميّزة لا رقماً من خانة
      // واحدة: «7» يظهر صدفةً في طابع `updatedAt` الزمني فيُفشل الاختبار
      // بلا تسريب حقيقي.
      final withQty = product
          .copyWith(quantity: 987654)
          .toPublicMap()
          .values
          .map((v) => '$v')
          .join('|');
      expect(withQty.contains('987654'), isFalse, reason: 'الكمية العددية');
    });

    test('الكمية تُنشر منطقياً: متوفّر أو لا', () {
      expect(product.toPublicMap()['inStock'], isTrue);
      expect(product.copyWith(quantity: 0).toPublicMap()['inStock'], isFalse);
    });

    test('ما يجب أن يصل الموقع موجود فعلاً', () {
      final public = product.toPublicMap();
      expect(public['name'], 'قميص');
      expect(public['salePrice'], 2500);
      expect(public['sizes'], ['M', 'L']);
      expect((public['images'] as List).length, 1);
    });

    test('🔒 قائمة الحقول في الكود مطابقة لمخرجات الدالة', () {
      final keys = product.toPublicMap().keys.toSet();
      expect(keys, publicProductFields.toSet(),
          reason: 'publicProductFields يجب أن تطابق toPublicMap تماماً — '
              'وإلا وصفت القواعدُ شيئاً والكودُ يكتب شيئاً آخر');
    });
  });

  group('مرآة هوية المتجر', () {
    const settings = StoreSettings(
      storeName: 'محل الجلال',
      tagline: 'أحسن الأثواب',
      phone: '0555112233',
      facebookUrl: 'https://facebook.com/x',
      instagramUrl: 'https://instagram.com/x',
      pinHash: 'aabbccddeeff00112233445566778899',
      logoBase64: 'AAAABBBBCCCC',
    );

    test('🚫 تجزئة الرقم السرّي لا تخرج أبداً', () {
      final public = settings.toStorefrontMap();
      expect(public.containsKey('pinHash'), isFalse);
      expect(public.values.map((v) => '$v').join('|').contains('aabbcc'),
          isFalse);
    });

    test('🚫 الشعار لا يخرج — ثقيل والموقع له نسخته', () {
      expect(settings.toStorefrontMap().containsKey('logoBase64'), isFalse);
    });

    test('🚫 لا إعداد داخلي في المرآة', () {
      final public = settings.toStorefrontMap();
      for (final f in [
        'installmentRates',
        'deliveryByWilaya',
        'orphanImages',
        'receipt',
        'label',
      ]) {
        expect(public.containsKey(f), isFalse, reason: f);
      }
    });

    test('🔒 قائمة الحقول في الكود مطابقة لمخرجات الدالة', () {
      expect(settings.toStorefrontMap().keys.toSet(), storefrontFields.toSet());
    });
  });

  group('🔒 قواعد الأمان تطابق الكود', () {
    late String rules;

    setUpAll(() {
      final f = File('firestore.rules');
      expect(f.existsSync(), isTrue,
          reason: 'ملف firestore.rules يجب أن يكون في جذر المشروع');
      rules = f.readAsStringSync();
    });

    /// يستخرج قائمة `hasOnly([...])` التي تلي علامة معيّنة في القواعد.
    List<String> hasOnlyAfter(String marker) {
      final at = rules.indexOf(marker);
      expect(at, greaterThan(-1), reason: 'العلامة «$marker» غير موجودة');
      final start = rules.indexOf('hasOnly([', at);
      expect(start, greaterThan(-1), reason: 'لا hasOnly بعد «$marker»');
      final end = rules.indexOf('])', start);
      final body = rules.substring(start + 'hasOnly(['.length, end);
      return body
          .split(',')
          .map((s) => s.trim().replaceAll("'", '').replaceAll('"', ''))
          .where((s) => s.isNotEmpty)
          .toList();
    }

    test('حقول المنتج العام في القواعد = publicProductFields', () {
      expect(hasOnlyAfter('PUBLIC_PRODUCT_FIELDS').toSet(),
          publicProductFields.toSet());
    });

    test('حقول هوية المتجر في القواعد = storefrontFields', () {
      expect(hasOnlyAfter('STOREFRONT_FIELDS').toSet(),
          storefrontFields.toSet());
    });

    test('🔒 لا تحذير «Invalid variable name: database» ممكن', () {
      // الدوال يجب أن تكون **داخل** كتلة match لا خارجها. وجود تعريف دالة
      // قبل أول `match` يعني أن exists() معطّل و«كل العمال فقدوا صلاحياتهم
      // بصمت» — وهو عطب لا يظهر إلا حين يشتكي عامل أنه لا يرى شيئاً.
      final firstMatch = rules.indexOf('match /databases');
      final firstFunction = rules.indexOf('function ');
      expect(firstMatch, greaterThan(-1));
      expect(firstFunction, greaterThan(firstMatch),
          reason: 'كل دالة يجب أن تُعرَّف داخل كتلة match');
    });

    test('🔒 حذف المرآة مسموح بلا قائمة الحقول', () {
      // العطب: `allow write` تشمل الحذف، وفي الحذف `request.resource` فارغ
      // فتفشل hasOnly حتماً. منتج جديد غير منشور تُحذف مرآته في نفس دفعة
      // إنشائه ⇒ تُرفض الدفعة كلّها ⇒ **المنتج يظهر ثانية ثم يختفي**.
      // الكتلة تُحدَّد بحدّها الحقيقي — أول `match` بعدها — لا بعدد أحرف
      // تقديري: نافذة ثابتة تمتدّ إلى الكتلة التالية فترى قواعدها وتحكم
      // بها على هذه، وهو فشلٌ كاذب يُضيّع وقتاً في تعقّب عطبٍ غير موجود.
      final at = rules.indexOf('match /products/{productId}');
      expect(at, greaterThan(-1));
      final next = rules.indexOf('match /', at + 10);
      final block =
          rules.substring(at, next > at ? next : rules.length);
      expect(block.contains('allow delete:'), isTrue,
          reason: 'الحذف يحتاج قاعدة مستقلّة بلا hasOnly');
      expect(block.contains('allow write:'), isFalse,
          reason: '`write` تبتلع الحذف فتكسره — استعمل create, update');
      expect(block.contains('allow create, update:'), isTrue);
    });

    test('🔒 قاعدة حذف user_store_map موجودة', () {
      // العطب: نسيان قاعدة الحذف جعل حذف العامل يفشل دائماً برسالة
      // permission-denied مضلِّلة توحي بأن القواعد لم تُنشر أصلاً.
      final at = rules.indexOf('match /user_store_map/{uid}');
      expect(at, greaterThan(-1));
      final block = rules.substring(at, rules.indexOf('}', at + 400) + 1);
      expect(block.contains('allow delete'), isTrue,
          reason: 'بلا قاعدة حذف صريحة يفشل حذف العامل إلى الأبد');
      expect(block.contains('resource.data.storeId == request.auth.uid'),
          isTrue,
          reason: 'الحذف لصاحب المحل وحده');
    });
  });
}
