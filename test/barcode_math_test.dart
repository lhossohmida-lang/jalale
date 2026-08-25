import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:taqsit/features/printing/barcode_math.dart';

/// 🔒 يثبّت الأرقام التي جعلت الباركود يُقرأ: 8 خانات لا 13.
void main() {
  group('عدد وحدات Code128', () {
    test('8 أرقام = 79 وحدة', () {
      expect(code128ModuleCount(8), 79);
    });

    test('🔒 13 رقماً = 123 وحدة — الطول الفردي يضيف 22', () {
      expect(code128ModuleCount(13), 123);
      expect(code128ModuleCount(13) - code128ModuleCount(12), 22);
    });

    test('الأطوال الزوجية تزيد 11 وحدة لكل رقمين', () {
      expect(code128ModuleCount(10) - code128ModuleCount(8), 11);
      expect(code128ModuleCount(12) - code128ModuleCount(10), 11);
    });

    test('طول صفر لا يرمي', () {
      expect(code128ModuleCount(0), 0);
      expect(totalModules(0), 0);
    });
  });

  group('ملصق 40مم بدقّة 203dpi', () {
    const widthMm = 40.0;
    const dpi = 203;

    test('🔒 8 أرقام = 3 نقاط لكل وحدة — يُقرأ من بعيد', () {
      expect(
        dotsPerModuleFor(digits: 8, widthMm: widthMm, dpi: dpi),
        3,
      );
      expect(isScannable(digits: 8, widthMm: widthMm, dpi: dpi), isTrue);
    });

    test('🔒 13 رقماً لا يعطي 3 نقاط لكل وحدة', () {
      final d = dotsPerModuleFor(digits: 13, widthMm: widthMm, dpi: dpi);
      expect(d, lessThan(3),
          reason: '123+20 وحدة لا تدخل في 40مم بثلاث نقاط لكل وحدة');
    });

    test('الرمز بعرضه المحسوب يبقى داخل الملصق', () {
      final dots = dotsPerModuleFor(digits: 8, widthMm: widthMm, dpi: dpi);
      final w = symbolWidthMm(digits: 8, dotsPerModule: dots, dpi: dpi);
      expect(w, closeTo(29.6, 0.2));
      // مع منطقتين صامتتين 10 وحدات لكل جانب
      final withQuiet = totalModules(8) * dots / dotsPerMm(dpi);
      expect(withQuiet, lessThanOrEqualTo(widthMm));
      expect(withQuiet, closeTo(37.1, 0.3));
    });

    test('المنطقة الصامتة 10 وحدات على كل جانب', () {
      expect(totalModules(8) - code128ModuleCount(8), 20);
    });
  });

  group('توليد الباركود', () {
    test('🔒 ثماني خانات دائماً', () {
      final r = Random(7);
      for (var i = 0; i < 500; i++) {
        expect(generateBarcode8(r).length, 8);
      }
    });

    test('لا يبدأ بصفر — القارئات تُسقط الصفر البادئ', () {
      final r = Random(3);
      for (var i = 0; i < 500; i++) {
        expect(generateBarcode8(r).startsWith('0'), isFalse);
      }
    });

    test('الناتج أرقام فقط', () {
      final r = Random(11);
      for (var i = 0; i < 100; i++) {
        expect(RegExp(r'^[0-9]{8}$').hasMatch(generateBarcode8(r)), isTrue);
      }
    });
  });
}
