import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/i18n/i18n.dart';
import '../../core/utils/platform.dart';

/// زرّ المسح بالكاميرا.
///
/// ⚠️ **`mobile_scanner` لا يعمل على ويندوز** — لا يبني أصلاً على تلك المنصّة
/// بشكل مفيد. لذلك يختفي الزر على الحاسوب: هناك يُستعمل القارئ السلكي الذي
/// يكتب الرقم في حقل البحث ثم يرسل Enter كأنه لوحة مفاتيح، فلا يحتاج زراً.
class ScanButton extends StatelessWidget {
  const ScanButton({super.key, required this.onCode});

  final void Function(String code) onCode;

  @override
  Widget build(BuildContext context) {
    if (!isMobile) return const SizedBox.shrink();
    return IconButton.filledTonal(
      tooltip: tr('مسح بالكاميرا'),
      icon: const Icon(Icons.qr_code_scanner),
      onPressed: () async {
        final code = await scanBarcode(context);
        if (code != null && code.isNotEmpty) onCode(code);
      },
    );
  }
}

/// يفتح الماسح ويُرجع أول رمز مقروء.
Future<String?> scanBarcode(BuildContext context) async {
  if (!isMobile) return null;
  return Navigator.of(context).push<String>(
    MaterialPageRoute(builder: (_) => const _ScannerPage()),
  );
}

class _ScannerPage extends StatefulWidget {
  const _ScannerPage();

  @override
  State<_ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<_ScannerPage> {
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );

  /// حارس ضدّ الإرجاع المزدوج: الكاميرا قد تُطلق الحدث مرّتين قبل أن تُغلق
  /// الصفحة، فتُدفع النتيجة مرّتين وينهار Navigator.
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('مسح بالكاميرا'))),
        body: MobileScanner(
          controller: _controller,
          onDetect: (capture) {
            if (_done) return;
            final code = capture.barcodes
                .map((b) => b.rawValue ?? '')
                .firstWhere((v) => v.isNotEmpty, orElse: () => '');
            if (code.isEmpty) return;
            _done = true;
            Navigator.of(context).pop(code);
          },
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                '${tr('تعذّر فتح الكاميرا')}\n${error.errorCode.name}',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
}
