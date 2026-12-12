# RED GAMEPAD — الهاتف كيد تحكم Bluetooth لـ Windows

تطبيق Flutter + Kotlin يجعل هاتف Android يظهر لـ Windows 10/11 كجهاز **Bluetooth HID Gamepad** عبر
`BluetoothHidDevice` (Android 9 / API 28 فما فوق)، دون أي برنامج على الكمبيوتر.

## بناء APK عبر Bynbuilds
1. ارفع ملف `red_gamepad.zip` كما هو (الجذر يحتوي `pubspec.yaml`).
2. الإعدادات المستخدمة: Gradle 8.10.2، AGP 8.7.0، Kotlin 1.9.24، Java 17، `minSdk 28`.
3. إن كان المُنشئ يولّد مجلد `android` بنفسه (`flutter create`)، انسخ فوقه:
   `android/app/src/main/AndroidManifest.xml` و`android/app/src/main/kotlin/com/redgamepad/app/*.kt`
   وغيّر `minSdk` إلى 28 و`namespace`/`applicationId` إلى `com.redgamepad.app`.

## التشغيل والاتصال بالكمبيوتر
1. ثبّت APK وافتح التطبيق ← تبويب «الاتصال» ← **تفعيل وضع يد التحكم** (يطلب صلاحيات Bluetooth ويفحص دعم HID).
2. اضغط **إظهار الهاتف للكمبيوتر**.
3. على Windows: الإعدادات ← Bluetooth والأجهزة ← إضافة جهاز ← Bluetooth ← اختر اسم الهاتف ← وافق على الاقتران.
4. في التطبيق اضغط **اتصال** بجانب اسم الكمبيوتر في «الأجهزة المقترنة» (أو يتصل Windows تلقائياً).
5. اختبر على الكمبيوتر: `Win+R` ← `joy.cpl` ← خصائص ← تتحرك الأزرار والعصي.
6. اضغط **ابدأ اللعب**. زر **اختبار** يعرض قيم التقرير محلياً دون إرسال.

## تنسيق تقرير HID (13 بايت + Report ID 1)
| البايت | المحتوى |
|---|---|
| 0–1 | 16 زراً: A,B,X,Y,LB,RB,BACK,START,L3,R3,GUIDE (بتات 0–10) |
| 2 | Hat (D-PAD): 0 = لا شيء، 1=شمال … 8=شمال غرب |
| 3–10 | X,Y,Rx,Ry — int16 (العصي) |
| 11–12 | Z,Rz — uint8 (LT, RT) |

## القيود الصادقة
- يظهر في Windows كيد **DirectInput عامة**. ألعاب XInput فقط قد تحتاج Steam Input أو x360ce.
- Bluetooth HID Device يعتمد على الهاتف: التطبيق يفحصه ويعرض رسالة واضحة إن لم يُدعم (Galaxy A14 4G: لم يُختبر هنا).
- Wi-Fi يحتاج مستقبلاً على الكمبيوتر، وUSB يحتاج Root — موضّحان في الواجهة وغير مفعّلين.
- **MLO**: البنية غير موثّقة، لذلك يوجد محلل يفتح الملف (حتى لو ZIP) ويستخرج أسماء الأزرار والمواضع من JSON/نص فقط ويعرض تقريراً. للدعم الكامل أرسل ملف MLO نموذجياً.
- ملف التخطيط الأصلي: `.rgpad` (JSON).
