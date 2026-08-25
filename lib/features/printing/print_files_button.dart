import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/i18n/i18n.dart';
import '../../core/prefs.dart';
import '../../core/theme/palettes.dart';
import '../../core/widgets/glass.dart';
import 'receipt_printer.dart';

/// ملفات PDF وصور يحمّلها المستخدم من خارج التطبيق ليعيد طباعتها.
///
/// 🔒 **الملف يُنسخ إلى مجلد التطبيق عند إضافته.**
///
/// لماذا؟ لأن المسار الأصلي غالباً ما يكون على مفتاح USB يُنزع، أو ملفاً في
/// «التنزيلات» يُنقل أو يُحذف. الاحتفاظ بالمسار وحده يعني عنصراً يبقى في
/// القائمة ويفشل **بصمت** عند الطباعة بعد أسبوع، والمستخدم يظن الطابعة عطلت.
class PrintFilesRepo {
  static const _imageExts = {'.png', '.jpg', '.jpeg', '.bmp', '.gif', '.webp'};

  static bool isPdf(String path) => p.extension(path).toLowerCase() == '.pdf';
  static bool isImage(String path) =>
      _imageExts.contains(p.extension(path).toLowerCase());

  static Future<Directory> _dir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'print_files'));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// ينسخ الملف إلى مجلد التطبيق ويُرجع المسار الجديد.
  static Future<String> import(String sourcePath) async {
    final dir = await _dir();
    // بادئة زمنية تمنع أن يدهس ملفٌ باسم مكرَّر سابقَه.
    final name = '${DateTime.now().millisecondsSinceEpoch}_'
        '${p.basename(sourcePath)}';
    final target = p.join(dir.path, name);
    await File(sourcePath).copy(target);
    return target;
  }

  static Future<void> deleteFile(String path) async {
    final f = File(path);
    if (f.existsSync()) await f.delete();
  }

  /// يغلّف صورة في صفحة PDF بمقاس A4 محافظاً على نسبتها.
  ///
  /// الطابعة لا تقبل PNG مباشرة عبر `printing`؛ والتغليف هنا يجعل «طباعة
  /// الكل» تعامل الصور والـPDF بنفس الطريقة.
  static Future<List<int>> imageToPdf(String path) async {
    final bytes = await File(path).readAsBytes();
    // فكّ الترميز بـ package:image أولاً: ملف بامتداد .jpg وهو في الحقيقة
    // شيء آخر يُسقط بناء المستند لو مُرّر خامّاً.
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw const FormatException('تعذّر قراءة الصورة');
    }
    final png = img.encodePng(decoded);

    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Center(
          child: pw.Image(
            pw.MemoryImage(png),
            fit: pw.BoxFit.contain,
          ),
        ),
      ),
    );
    return doc.save();
  }
}

/// قائمة الملفات المحفوظة محلياً لهذا الجهاز.
class PrintFilesNotifier extends Notifier<List<String>> {
  @override
  List<String> build() {
    final saved = AppPrefs.instance.printFiles;
    // تنظيف الأشباح: ملف حُذف من خارج التطبيق يجب أن يختفي من القائمة بدل
    // أن يبقى عنصراً يفشل عند الضغط.
    final alive = saved.where((f) => File(f).existsSync()).toList();
    if (alive.length != saved.length) {
      AppPrefs.instance.setPrintFiles(alive);
    }
    return alive;
  }

  Future<void> addFiles() async {
    final picked = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg', 'bmp', 'webp'],
    );
    if (picked == null) return;
    final next = [...state];
    for (final f in picked.files) {
      final path = f.path;
      if (path == null) continue;
      next.add(await PrintFilesRepo.import(path));
    }
    state = next;
    await AppPrefs.instance.setPrintFiles(next);
  }

  Future<void> remove(String path) async {
    await PrintFilesRepo.deleteFile(path);
    state = [...state]..remove(path);
    await AppPrefs.instance.setPrintFiles(state);
  }
}

final printFilesProvider =
    NotifierProvider<PrintFilesNotifier, List<String>>(PrintFilesNotifier.new);

class PrintFilesButton extends ConsumerWidget {
  const PrintFilesButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final files = ref.watch(printFilesProvider);
    return IconButton(
      tooltip: tr('ملفات الطباعة'),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(12),
          child: GlassPanel(
            padding: const EdgeInsets.all(14),
            child: SizedBox(
              height: MediaQuery.sizeOf(ctx).height * 0.65,
              child: const PrintFilesSheet(),
            ),
          ),
        ),
      ),
      icon: files.isEmpty
          ? const Icon(Icons.folder_outlined)
          : Badge(
              label: Text('${files.length}'),
              child: const Icon(Icons.folder_copy_outlined),
            ),
    );
  }
}

class PrintFilesSheet extends ConsumerStatefulWidget {
  const PrintFilesSheet({super.key});

  @override
  ConsumerState<PrintFilesSheet> createState() => _PrintFilesSheetState();
}

class _PrintFilesSheetState extends ConsumerState<PrintFilesSheet> {
  bool _busy = false;
  String _status = '';

  Future<void> _printOne(String path) async {
    setState(() => _busy = true);
    try {
      final printer = ref.read(receiptPrinterProvider);
      final bytes = PrintFilesRepo.isPdf(path)
          ? await File(path).readAsBytes()
          : asBytes(await PrintFilesRepo.imageToPdf(path));
      final out = await printer.printRawPdf(bytes);
      if (!mounted) return;
      setState(() => _status = out.ok ? tr('تم') : out.message);
    } catch (e) {
      if (mounted) setState(() => _status = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// **طباعة الكل** — تسلسلياً لا بالتوازي.
  ///
  /// التوازي يبعث عدّة مهام إلى نفس الطابعة في نفس اللحظة، فتتداخل الصفحات
  /// أو يرفض الدرايفر بعضها. التسلسل أبطأ بثوانٍ ويطبع كل شيء بالترتيب.
  Future<void> _printAll() async {
    final files = ref.read(printFilesProvider);
    setState(() {
      _busy = true;
      _status = '';
    });
    var done = 0;
    for (final f in files) {
      try {
        final printer = ref.read(receiptPrinterProvider);
        final bytes = PrintFilesRepo.isPdf(f)
            ? await File(f).readAsBytes()
            : asBytes(await PrintFilesRepo.imageToPdf(f));
        final out = await printer.printRawPdf(bytes);
        if (out.ok) done++;
      } catch (_) {
        // ملف واحد تالف لا يوقف البقية — يُبلَّغ عنه في العدّاد النهائي.
      }
      if (!mounted) return;
      setState(() => _status = '$done / ${files.length}');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final files = ref.watch(printFilesProvider);
    final notifier = ref.read(printFilesProvider.notifier);

    return Column(
      children: [
        Row(
          children: [
            Text(
              tr('ملفات الطباعة'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            IconButton.filledTonal(
              tooltip: tr('إضافة'),
              onPressed: _busy ? null : notifier.addFiles,
              icon: const Icon(Icons.add),
            ),
            const SizedBox(width: 6),
            ElevatedButton.icon(
              onPressed: (_busy || files.isEmpty) ? null : _printAll,
              icon: const Icon(Icons.print, size: 18),
              label: Text(tr('طباعة الكل')),
            ),
          ],
        ),
        if (_status.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_status,
                style: const TextStyle(color: Sem.inkSoft, fontSize: 12)),
          ),
        const Divider(),
        Expanded(
          child: files.isEmpty
              ? EmptyState(tr('لا توجد ملفات — أضف PDF أو صورة'),
                  icon: Icons.folder_open_outlined)
              : ListView.builder(
                  itemCount: files.length,
                  itemBuilder: (context, i) {
                    final f = files[i];
                    return GlassCard(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Icon(
                            PrintFilesRepo.isPdf(f)
                                ? Icons.picture_as_pdf_outlined
                                : Icons.image_outlined,
                            color: Sem.inkSoft,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              // البادئة الزمنية تُخفى: المستخدم يعرف ملفه
                              // باسمه لا برقم مللي ثانية.
                              _displayName(f),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            tooltip: tr('معاينة'),
                            icon: const Icon(Icons.visibility_outlined),
                            onPressed:
                                _busy ? null : () => OpenFilex.open(f),
                          ),
                          IconButton(
                            tooltip: tr('طباعة'),
                            icon: const Icon(Icons.print_outlined),
                            onPressed: _busy ? null : () => _printOne(f),
                          ),
                          IconButton(
                            tooltip: tr('حذف'),
                            icon: const Icon(Icons.delete_outline,
                                color: Sem.danger),
                            onPressed:
                                _busy ? null : () => notifier.remove(f),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  String _displayName(String path) {
    final base = p.basename(path);
    final underscore = base.indexOf('_');
    if (underscore > 0 && int.tryParse(base.substring(0, underscore)) != null) {
      return base.substring(underscore + 1);
    }
    return base;
  }
}

/// تحويل `List<int>` إلى `Uint8List` بلا نسخ إن أمكن.
Uint8List asBytes(List<int> data) =>
    data is Uint8List ? data : Uint8List.fromList(data);
