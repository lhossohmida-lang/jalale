import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/platform.dart';
import '../../data/repos.dart';
import '../../data/session.dart';
import '../../models/print_job.dart';
import '../../models/sale.dart';
import 'label_pdf.dart';
import 'receipt_printer.dart';

/// معرّف هذا الجهاز داخل جلسة التشغيل.
///
/// يكفي أن يكون فريداً بين الأجهزة العاملة في نفس اللحظة — وهو شرط حجز الأمر
/// الذرّي. لا حاجة إلى ثباته بين التشغيلات.
final _deviceId = 'dev_${DateTime.now().microsecondsSinceEpoch}';

/// **الطباعة عن بُعد**: الهاتف يضع أمراً، والحاسوب ينفّذه.
///
/// 🔒 ثلاث قواعد، كلٌّ منها عطبٌ وقع:
///
/// 1. **الأمر بلا PDF.** الحاسوب يعيد بناء المستند بإعداداته ومعايرة طابعته
///    هو. PDF مبنيّ على الهاتف يخرج بمقاس ورق الهاتف ومعايرة لا تخصّ الطابعة.
/// 2. **حجز الأمر بمعاملة ذرّية.** حاسوبان في المحل يريان نفس الأمر في نفس
///    اللحظة فيطبعانه مرّتين. `runTransaction` تجعل أوّلهما يفوز والثاني يجد
///    الحالة `claimed` فينسحب.
/// 3. **قراءة الفاتورة بإعادة محاولة.** البيع متفائل: الواجهة لا تنتظر
///    الكتابة، فقد يصل أمرُ الطباعة إلى الحاسوب **قبل** أن تصل الفاتورة نفسها.
///    ستّ محاولات كل 700 مللي ثانية تكفي عملياً، والفشل بعدها يُسجَّل ولا
///    يُعاد إلى الطابور بلا نهاية.
class PrintJobWatcher {
  PrintJobWatcher(this.ref);
  final Ref ref;

  static const _retries = 6;
  static const _retryDelay = Duration(milliseconds: 700);

  bool _busy = false;

  /// يعالج أوّل أمر معلّق. يُنادى عند كل تغيّر في مجموعة الأوامر.
  Future<void> processPending(List<PrintJob> jobs) async {
    // معالجة واحدة في كل مرّة: التوازي يبعث مهامّ متداخلة إلى نفس الطابعة.
    if (_busy || !isWindows) return;
    final pending = jobs.where((j) => j.status == PrintJobStatus.pending);
    if (pending.isEmpty) return;

    _busy = true;
    try {
      for (final job in pending) {
        if (!await _claim(job.id)) continue;
        await _run(job);
      }
    } finally {
      _busy = false;
    }
  }

  /// حجز ذرّي: يُرجع true لمن نجح في تغيير الحالة من `pending`.
  Future<bool> _claim(String jobId) async {
    final refs = ref.read(refsProvider);
    if (refs == null) return false;
    final doc = refs.printJobs.doc(jobId);
    try {
      return await FirebaseFirestore.instance.runTransaction<bool>((tx) async {
        final snap = await tx.get(doc);
        final data = snap.data();
        if (data == null) return false;
        if ('${data['status']}' != 'pending') return false;
        tx.update(doc, {
          'status': 'claimed',
          'claimedBy': _deviceId,
        });
        return true;
      });
    } catch (_) {
      return false;
    }
  }

  Future<void> _run(PrintJob job) async {
    final refs = ref.read(refsProvider);
    if (refs == null) return;
    final doc = refs.printJobs.doc(job.id);
    final printer = ref.read(receiptPrinterProvider);

    try {
      switch (job.kind) {
        case PrintDocKind.receipt:
          final sale = await _readSaleWithRetry(job.refId);
          if (sale == null) {
            await doc.update({
              'status': 'failed',
              'error': 'الفاتورة لم تصل بعد — أعد الطباعة من السجل',
            });
            return;
          }
          await printer.printReceipt(sale);

        case PrintDocKind.label:
          final orders = ref.read(publicOrdersProvider).value ?? const [];
          final o = orders.where((x) => x.id == job.refId).firstOrNull;
          if (o == null) {
            await doc.update({'status': 'failed', 'error': 'الطلب غير موجود'});
            return;
          }
          await printer.printShippingLabel(ShippingLabelData.fromOrder(o));

        case PrintDocKind.barcode:
          final products = ref.read(productsProvider).value ?? const [];
          final p = products.where((x) => x.id == job.refId).firstOrNull;
          if (p == null) {
            await doc.update({'status': 'failed', 'error': 'المنتج غير موجود'});
            return;
          }
          await printer.printBarcodeTicket(
            barcode: p.barcode,
            productName: p.name,
            price: p.salePrice,
            copies: job.copies,
          );
      }
      await doc.update({'status': 'done', 'error': ''});
    } catch (e) {
      await doc.update({'status': 'failed', 'error': '$e'});
    }
  }

  /// يقرأ الفاتورة بإعادة محاولة — البيع المتفائل قد يجعل الأمر يسبقها.
  Future<Sale?> _readSaleWithRetry(String saleId) async {
    final refs = ref.read(refsProvider);
    if (refs == null || saleId.isEmpty) return null;
    for (var i = 0; i < _retries; i++) {
      try {
        final snap = await refs.sales.doc(saleId).get();
        final data = snap.data();
        if (data != null) return Sale.fromMap(snap.id, data);
      } catch (_) {
        // خطأ شبكة عابر: المحاولة التالية قد تنجح.
      }
      await Future<void>.delayed(_retryDelay);
    }
    return null;
  }
}

final printJobWatcherProvider =
    Provider<PrintJobWatcher>(PrintJobWatcher.new);

/// يضع أمر طباعة من الهاتف.
Future<void> queuePrintJob(
  Ref ref, {
  required PrintDocKind kind,
  required String refId,
  int copies = 1,
}) async {
  final refs = ref.read(refsProvider);
  if (refs == null) return;
  final actor = ref.read(actorProvider);
  final doc = refs.printJobs.doc();
  await doc.set(
    PrintJob(
      id: doc.id,
      kind: kind,
      refId: refId,
      createdAt: DateTime.now(),
      copies: copies,
      createdBy: actor.uid,
      createdByName: actor.name,
    ).toMap(),
  );
}

/// يشغّل المراقب على الحاسوب فقط.
///
/// يُركَّب مرّة واحدة قرب جذر التطبيق — تركيبه في كل شاشة يعني مراقبين
/// متعدّدين يتسابقون على نفس الأوامر.
class PrintJobHost extends ConsumerWidget {
  const PrintJobHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (isWindows) {
      ref.listen(printJobsProvider, (_, next) {
        final jobs = next.value;
        if (jobs == null) return;
        unawaited(ref.read(printJobWatcherProvider).processPending(jobs));
      });
    }
    return child;
  }
}
