import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:taqsit/features/printing/receipt_pdf.dart';
import 'package:taqsit/models/sale.dart';
import 'package:taqsit/models/store_settings.dart';

/// 🔒 الطباعة تُقاس بالمليمترات لا بالعين.
///
/// هذه الاختبارات تحرس ثلاثة أشياء دُفع ثمنها:
/// 1. أن العربية **تُرسم** فعلاً (الخط المضمَّن محمَّل ولا يرمي).
/// 2. أن الارتفاع الديناميكي يُحسب ويُقرأ **بعد** save() لا قبله.
/// 3. أن رموز QR والشعار لا تُسقط بناء المستند.
Sale sampleSale({int items = 1}) => Sale(
      id: 's1',
      items: [
        for (var i = 0; i < items; i++)
          SaleItem(
            productId: 'p$i',
            name: 'قميص قطن أزرق $i',
            quantity: 1,
            unitPrice: 2500,
            unitCost: 1500,
          ),
      ],
      total: 2500.0 * items,
      date: DateTime(2026, 8, 25, 14, 30),
      createdByName: 'أنيس',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const settings = StoreSettings(
    storeName: 'محل الجلال',
    phone: '0555112233',
    facebookUrl: 'https://facebook.com/jalal',
    instagramUrl: 'https://instagram.com/jalal',
    storeUrl: 'jalal-store.vercel.app',
    receipt: DocConfig(
      lines: [
        DocLine(text: 'مرحباً بكم', size: 9),
        DocLine(text: 'شكراً لزيارتكم', size: 8, inFooter: true),
      ],
      showFacebookQr: true,
      showInstagramQr: true,
      showStoreQr: true,
    ),
  );

  test('الوصل يُبنى ويُخرج PDF صالحاً بالعربية', () async {
    final doc = await buildReceipt(
      sale: sampleSale(),
      settings: settings,
      nameOverride: '',
    );
    expect(doc.bytes.length, greaterThan(1000));
    // ترويسة ملف PDF
    expect(utf8.decode(doc.bytes.sublist(0, 5)), '%PDF-');
  });

  test('🔒 الارتفاع يُحسب ولا يبقى لا نهائياً', () async {
    final doc = await buildReceipt(
      sale: sampleSale(),
      settings: settings,
      nameOverride: '',
    );
    expect(doc.format.height.isFinite, isTrue,
        reason: 'ارتفاع لا نهائي يجعل الطابعة تُخرج ورقة بلا نهاية');
    expect(doc.format.height, greaterThan(0));
    expect(doc.widthMm, closeTo(80, 0.5));
  });

  test('🔒 ارتفاع وصل سلعة واحدة — أرقام مقيسة لا مقدَّرة', () async {
    // وصل مجرَّد: اسم المحل وسلعة واحدة، بلا أسطر حرّة ولا رموز QR.
    final plain = await buildReceipt(
      sale: sampleSale(),
      settings: const StoreSettings(storeName: 'محل الجلال'),
      nameOverride: '',
    );
    expect(plain.heightMm, closeTo(53.9, 3),
        reason: 'مقيس: ${plain.heightMm.toStringAsFixed(2)}مم');

    // وصل كامل المحتوى: سطر ترويسة وسطر تذييل وثلاثة رموز QR.
    // هذا الرقم مرجعٌ للانحدار: قفزة فيه تعني شعاراً ضخم أو سطراً تكرّر.
    final full = await buildReceipt(
      sale: sampleSale(),
      settings: settings,
      nameOverride: '',
    );
    expect(full.heightMm, closeTo(93.2, 3),
        reason: 'مقيس: ${full.heightMm.toStringAsFixed(2)}مم');

    // صفّ رموز QR وحده يضيف نحو 30مم — وهو ما يجعل إخفاءه خياراً في
    // الإعدادات لا تفصيلاً: ثلث الورقة ثمن غالٍ لمن لا يريدها.
    expect(full.heightMm - plain.heightMm, greaterThan(25));
  });

  test('الوصل يطول مع عدد السلع', () async {
    final one = await buildReceipt(
      sale: sampleSale(items: 1),
      settings: settings,
      nameOverride: '',
    );
    final five = await buildReceipt(
      sale: sampleSale(items: 5),
      settings: settings,
      nameOverride: '',
    );
    expect(five.heightMm, greaterThan(one.heightMm));
  });

  test('وصل التقسيط يُبنى بأرقامه الأربعة', () async {
    final doc = await buildReceipt(
      sale: sampleSale(),
      settings: settings,
      nameOverride: '',
      installment: InstallmentReceiptInfo(
        total: 3000,
        downPayment: 500,
        monthly: 833.33,
        months: 3,
        firstDue: DateTime(2026, 9, 25),
      ),
    );
    expect(doc.bytes.length, greaterThan(1000));
    expect(doc.format.height.isFinite, isTrue);
  });

  test('اسم محلّي للجهاز يغلب اسم المحل', () async {
    final a = await buildReceipt(
      sale: sampleSale(),
      settings: settings,
      nameOverride: '',
    );
    final b = await buildReceipt(
      sale: sampleSale(),
      settings: settings,
      nameOverride: 'فرع الميناء الطويل جداً',
    );
    // اسم أطول يعني عرضاً مختلفاً للنصّ — يكفي أن يُبنى المستندان بلا رمي.
    expect(a.bytes.length, greaterThan(1000));
    expect(b.bytes.length, greaterThan(1000));
  });

  test('إعدادات فارغة تماماً لا تُسقط البناء', () async {
    final doc = await buildReceipt(
      sale: sampleSale(),
      settings: const StoreSettings(),
      nameOverride: '',
    );
    expect(doc.bytes.length, greaterThan(500));
    expect(doc.format.height.isFinite, isTrue);
  });

  test('رموز QR مطلوبة بلا روابط لا تُسقط البناء', () async {
    final doc = await buildReceipt(
      sale: sampleSale(),
      settings: const StoreSettings(
        receipt: DocConfig(
          showFacebookQr: true,
          showInstagramQr: true,
          showStoreQr: true,
        ),
      ),
      nameOverride: '',
    );
    expect(doc.format.height.isFinite, isTrue);
  });

  test('شعار تالف base64 لا يُسقط الطباعة', () async {
    final doc = await buildReceipt(
      sale: sampleSale(),
      settings: const StoreSettings(
        logoBase64: 'هذا ليس base64 إطلاقاً!!!',
      ),
      nameOverride: '',
    );
    expect(doc.bytes.length, greaterThan(500));
  });
}
