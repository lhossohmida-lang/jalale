; مثبّت ويندوز — Inno Setup
;
; ⚠️ **يحزم مجلد Release كاملاً، لا الـ exe وحده.**
;
; العطب الذي يمنعه: `taqsit.exe` وحده **لا يعمل إطلاقاً**. يحتاج:
;   * DLLات Flutter وC++ Runtime بجانبه،
;   * ومجلد `data/` وفيه `flutter_assets` — وهناك **خطوط الطباعة** (Amiri).
; بدون الخطوط تخرج الوصولات فراغات بلا رسالة خطأ، وهو أسوأ من عدم الإقلاع.
;
; البناء أولاً: flutter build windows --release
; ثم: ISCC.exe windows_setup.iss

#define AppName "نقطة البيع بالتقسيط"
#define AppNameLatin "Taqsit POS"
#define AppVersion "1.0.0"
#define Publisher "Taqsit"
#define ExeName "taqsit.exe"
#define BuildDir "build\windows\x64\runner\Release"

[Setup]
AppId={{7F3C1A62-9D44-4E28-B7A1-5C2E8B0D9A11}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#Publisher}
DefaultDirName={autopf}\{#AppNameLatin}
DefaultGroupName={#AppNameLatin}
OutputDir=build\installer
OutputBaseFilename=TaqsitSetup-{#AppVersion}
SetupIconFile=windows\runner\resources\app_icon.ico
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
; واجهة عربية RTL
ShowLanguageDialog=no
; التثبيت لكل المستخدمين يحتاج صلاحيات مدير؛ lowest يجعله لحساب واحد بلا UAC.
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "arabic"; MessagesFile: "compiler:Default.isl"

[Messages]
arabic.WelcomeLabel1=مرحباً بك في مثبّت {#AppName}
arabic.WelcomeLabel2=سيُثبَّت التطبيق على حاسوبك.%n%nأغلق أي نسخة تعمل الآن قبل المتابعة.
arabic.SelectDirLabel3=اختر مجلد التثبيت.
arabic.FinishedHeadingLabel=تم التثبيت بنجاح
arabic.ClickFinish=اضغط «إنهاء» للخروج.

[Tasks]
Name: "desktopicon"; Description: "إنشاء اختصار على سطح المكتب"; \
  GroupDescription: "اختصارات:"

[Files]
; المجلد كاملاً — DLLات وdata وflutter_assets معاً.
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#ExeName}"
Name: "{group}\إزالة التثبيت"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#ExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#ExeName}"; Description: "تشغيل التطبيق الآن"; \
  Flags: nowait postinstall skipifsilent

[UninstallDelete]
; 🔒 **ملفات الإعدادات تُترك عمداً عند إزالة التثبيت.**
;
; فيها **معايرة الطابعة** التي كلّفت وقتاً لضبطها، واسم الوصل المحلّي،
; والثيم واللغة. حذفها عند كل تحديث يعني إعادة المعايرة في كل مرّة.
; ما يُحذف هنا هو مجلد التطبيق نفسه فقط.
Type: filesandordirs; Name: "{app}\data\flutter_assets"
