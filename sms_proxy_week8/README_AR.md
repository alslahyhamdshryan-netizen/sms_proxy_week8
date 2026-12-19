# واجب الأسبوع الثامن — نظام بوابة الرسائل والتراخيص المزدوج (Dual-App SMS Proxy & Licensing System)

يحتوي هذا المجلد على حل متكامل وجاهز للتشغيل والاختبار لمتطلبات الأسبوع الثامن، متصلاً عبر **Firebase Authentication** و **Firebase Realtime Database**:

## هيكل المشروع
```text
├── firebase/
│   ├── firebase.json                 # إعداد Firebase CLI
│   ├── .firebaserc.example           # قالب ربط معرّف المشروع
│   ├── firebase_rtdb_seed.json       # بيانات البداية (جاهزة للاستيراد بعد استبدال REPLACE_WITH_ADMIN_UID)
│   ├── firebase_rtdb_rules.json      # قواعد الأمان في وضع Locked Mode
│   └── FIREBASE_SETUP_AR.md          # دليل إعداد Firebase خطوة بخطوة
├── sms_proxy_app/                    # تطبيق البوابة (Flutter Android)
│   ├── pubspec.yaml
│   ├── android/app/
│   │   ├── build.gradle.kts          # compileSdk = 37, minSdk = 24, targetSdk = 36
│   │   └── src/main/
│   │       ├── AndroidManifest.xml   # صلاحيات SMS + Foreground Service + WhatsApp Queries
│   │       └── kotlin/com/sms_proxy/sms_proxy_app/
│   │           ├── MainActivity.kt         # MethodChannel("com.sms_proxy/sms") + SmsManager + BroadcastReceivers
│   │           └── SmsGatewayService.kt    # خدمة الخلفية المستمرة (dataSync)
│   └── lib/
│       ├── main.dart
│       ├── firebase_options.dart     # قالب يستبدله `flutterfire configure`
│       ├── models/models.dart
│       ├── services/
│       │   ├── sms_channel_service.dart
│       │   ├── device_id_service.dart
│       │   ├── whatsapp_activation_service.dart
│       │   └── gateway_rtdb_service.dart   # يشمل runTransaction الذري
│       └── screens/
│           ├── activation_screen.dart      # التفعيل بدون SMS عبر WhatsApp و /device_requests
│           ├── gateway_home_screen.dart    # مراقبة الطابور + الإرسال التلقائي + خدمة الخلفية
│           └── admin_panel_screen.dart     # وضع المشرف المخفي (7 نقرات على الشعار)
├── sms-client/                       # تطبيق العميل (/sms-client)
│   ├── index.html                    # واجهة RTL تعمل بوضعين: محاكاة تفاعلية + ربط Firebase الحقيقي
│   ├── server.js                     # خادم محلي بسيط على المنفذ 3000 (/sms-client)
│   ├── package.json
│   └── README_AR.md
├── tests/
│   ├── validate_firebase_config.py   # فحص العقود والتطابق بين جميع الطبقات
│   └── test_rtdb_lifecycle_sim.js    # اختبارات دورة الحياة والسباق الذري runTransaction
└── docs/
    └── WEEK8_TEST_REPORT_TEMPLATE_AR.md  # قالب تقرير الاختبار النهائي للتسليم
```

## خطوات التشغيل السريعة (بالترتيب الصحيح)
1. **إعداد Firebase السحابي**: اتبع `firebase/FIREBASE_SETUP_AR.md` (إنشاء المشروع، تفعيل Email/Password، إنشاء المشرف ونسخ الـ UID، تفعيل RTDB في وضع Locked Mode، استيراد `firebase_rtdb_seed.json`، ونشر `firebase_rtdb_rules.json`).
2. **تهيئة تطبيق البوابة (`sms_proxy_app`)**:
   ```bash
   cd sms_proxy_app
   flutterfire configure --platforms=android   # نفّذ هذا الأمر بعد إنشاء RTDB!
   flutter pub get
   flutter run
   ```
   > **ملاحظة:** يجب وضع ملف `google-services.json` داخل `sms_proxy_app/android/app/` (يُضاف تلقائياً بواسطة `flutterfire configure`).
3. **تشغيل وربط تطبيق العميل (`/sms-client`)**:
   ```bash
   cd sms-client
   npm start
   # افتح /sms-client واستخدم وضع "ربط Firebase الحقيقي" أو "وضع المحاكاة التفاعلي"
   ```
4. **تشغيل الاختبارات الآلية**:
   ```bash
   python3 tests/validate_firebase_config.py
   node tests/test_rtdb_lifecycle_sim.js
   ```

## قرار تقني مهم حول `compileSdk = 37`
تم ضبط `compileSdk = 37` (Android 17) و `minSdk = 24` (متطلب Firebase Android BoM 35) مع `targetSdk = 36` كخطوة ترحيل آمنة وموصى بها من Android لتجنب قيود API 37 الجديدة على بث `SMS_RECEIVED` لرسائل OTP لمدة 3 ساعات، مع الحفاظ على توافق كامل مع `FOREGROUND_SERVICE_DATA_SYNC` و `RECEIVER_NOT_EXPORTED`.
