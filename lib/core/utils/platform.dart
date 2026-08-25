import 'dart:io' show Platform;

/// حاسوب المحل أم هاتف البائع.
///
/// الفرق ليس تجميلياً: على الحاسوب توجد اختصارات لوحة المفاتيح والطباعة
/// المباشرة وقارئ الباركود السلكي، وعلى الهاتف توجد الكاميرا. و
/// **`mobile_scanner` لا يعمل على ويندوز إطلاقاً** — الكاميرا للهاتف فقط،
/// وعلى الحاسوب القارئ السلكي (يكتب الرقم ثم Enter كأنه لوحة مفاتيح).
final bool isDesktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;

final bool isMobile = Platform.isAndroid || Platform.isIOS;

/// الطباعة المباشرة وضبط فورم الورق بـ ffi متاحان على ويندوز وحده.
final bool isWindows = Platform.isWindows;
