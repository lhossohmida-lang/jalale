import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../branding/logo.dart';
import '../theme/app_theme.dart';
import '../theme/palettes.dart';

/// ⚠️ **قاعدة أداء إلزامية — مثبَّتة في شكل الواجهة لا في تعليق:**
///
/// `BackdropFilter` (الضباب الحقيقي) يُعاد رسمه **كل إطار** ويقرأ ما تحته من
/// الشاشة. داخل قائمة متمرّرة فيها مئة بطاقة يعني ذلك مئة قراءة في الإطار
/// الواحد: الاهتزاز محسوس فوراً على حاسوب محل متواضع.
///
/// لذلك هناك مكوّنان لا واحد بمعامل:
/// * [GlassCard] — بلا ضباب. **هي الافتراضية**، وهي وحدها المسموحة داخل
///   القوائم المتمرّرة (نقطة البيع، المخزون، السجل). التعبئة نصف الشفافة
///   تعطي المظهر الزجاجي نفسه تقريباً.
/// * [GlassPanel] — بضباب حقيقي، **للطبقات الساكنة فقط**: شريط التطبيق،
///   الحوارات، الأشرطة الجانبية. عددها في الشاشة يُعدّ على أصابع اليد.
///
/// فصلهما هكذا يجعل الاختيار الخاطئ مرئياً في مراجعة الكود بدل أن يكون
/// معاملاً منسيّاً.
class GlassCard extends ConsumerWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin = EdgeInsets.zero,
    this.onTap,
    this.onLongPress,
    this.opacity = 0.82,
    this.radius = 18,
    this.borderColor,
    this.width,
    this.height,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double opacity;
  final double radius;

  /// لتلوين الحدّ دلالياً (أحمر لمتأخّر، أخضر لمسدَّد…).
  final Color? borderColor;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(paletteProvider);
    final shape = BorderRadius.circular(radius);
    return Padding(
      padding: margin,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: shape,
          child: Ink(
            width: width,
            height: height,
            decoration: BoxDecoration(
              color: p.card(opacity),
              borderRadius: shape,
              border: Border.all(color: borderColor ?? p.border),
              boxShadow: [
                // ظلّ ناعم منخفض: يفصل البطاقة عن الخلفية بلا أن يُثقلها.
                BoxShadow(
                  color: Sem.ink.withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// لوح زجاجي **بضباب حقيقي** — للطبقات الساكنة وحدها. انظر تحذير [GlassCard].
class GlassPanel extends ConsumerWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 20,
    this.opacity = 0.86,
    this.blur = 14,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double opacity;
  final double blur;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(paletteProvider);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          decoration: BoxDecoration(
            color: p.card(opacity),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: p.border),
          ),
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}

/// خلفية التطبيق: تدرّج قطري + العلامة المائية.
///
/// تُركَّب مرّة واحدة فوق `MaterialApp` لا في كل شاشة — وScaffold شفاف
/// (`scaffoldBackgroundColor: transparent`) حتى تظهر من تحته.
class GlassBackground extends ConsumerWidget {
  const GlassBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(paletteProvider);
    final mark = ref.watch(watermarkProvider);

    return DecoratedBox(
      decoration: BoxDecoration(gradient: p.backgroundGradient),
      child: Stack(
        children: [
          if (mark.image != null)
            Positioned.fill(
              // IgnorePointer إلزامي: بلا هذا تبتلع العلامة المائية نقرات
              // الشاشة كلّها لأنها تغطّيها — وتبدو الأزرار معطّلة بلا سبب.
              child: IgnorePointer(
                child: Center(
                  child: FractionallySizedBox(
                    widthFactor: 0.62,
                    child: Opacity(
                      opacity: mark.opacity,
                      child: Image(
                        image: mark.image!,
                        fit: BoxFit.contain,
                        // صورة تالفة لا تُسقط الشاشة: تختفي العلامة وحدها.
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          child,
        ],
      ),
    );
  }
}

/// شارة اسم الفاعل — **مكوّن واحد يُستعمل في كل مكان** (§9).
///
/// الحركات القديمة بلا اسم **تُخفي الشارة** ولا تطبع «غير معروف»: سطر فارغ
/// أصدق من سطر يدّعي معرفة، وتكرار «غير معروف» في مئة سطر يُغرق السجل.
class SellerBadge extends StatelessWidget {
  const SellerBadge(this.name, {super.key, this.compact = false});

  final String name;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (name.trim().isEmpty) return const SizedBox.shrink();
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: Sem.actor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Sem.actor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.person, size: compact ? 12 : 14, color: Sem.actor),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: compact ? 90 : 140),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Sem.actor,
                fontSize: compact ? 11 : 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة رقم في أعلى الشاشات (نفد، قارب النفاد، رصيد…).
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.color,
    this.icon,
    this.onTap,
    this.selected = false,
  });

  final String label;
  final String value;
  final Color? color;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Sem.ink;
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      borderColor: selected ? c : null,
      opacity: selected ? 0.94 : 0.82,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: c, size: 20),
            const SizedBox(width: 8),
          ],
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: c,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                label,
                style: const TextStyle(color: Sem.inkSoft, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// حالة فارغة موحّدة.
class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key, this.icon = Icons.inbox_outlined});
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 54, color: Sem.inkSoft.withValues(alpha: 0.5)),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Sem.inkSoft, fontSize: 15),
            ),
          ],
        ),
      );
}
