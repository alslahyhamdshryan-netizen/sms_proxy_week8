# تقرير اختبار وتوثيق واجب الأسبوع الثامن

- **اسم الطالب:** ..................................
- **الرقم الجامعي:** ..................................
- **تاريخ التنفيذ:** 2026-12-19
- **معرّف مشروع Firebase:** `........................`
- **رابط قاعدة البيانات (RTDB URL):** `https://........................`

---

## 1. إعداد Firebase السحابي
| البند | الحالة | ملاحظات / لقطة شاشة |
| --- | :---: | --- |
| إنشاء مشروع Firebase | ☐ | |
| تفعيل Authentication (Email/Password) | ☐ | |
| إضافة حساب المشرف ونسخ User UID | ☐ | UID: `...` |
| تفعيل Realtime Database بوضع Locked Mode | ☐ | `.read: false, .write: false` |
| استيراد `firebase_rtdb_seed.json` بعد مطابقة UID | ☐ | |
| نشر `firebase_rtdb_rules.json` | ☐ | |

## 2. تطبيق البوابة (`sms_proxy_app` — Android)
| البند | الحالة | ملاحظات |
| --- | :---: | --- |
| تشغيل `flutterfire configure` بعد إنشاء RTDB | ☐ | تم التحقق من وجود `databaseURL` |
| ضبط `compileSdk = 37` وصلاحيات SMS و Foreground Service | ☐ | `build.gradle.kts` + `AndroidManifest.xml` |
| تفعيل `MethodChannel("com.sms_proxy/sms")` و `SmsManager` | ☐ | `MainActivity.kt` |
| إنشاء طلب تفعيل بدون SMS عبر `/device_requests` و WhatsApp | ☐ | Request ID: `...` |
| الدخول لوضع المشرف المخفي (7 نقرات) والموافقة على الجهاز | ☐ | Gateway ID: `...` |
| التحقق من الحجز الذري `runTransaction` وعدم تكرار الإرسال | ☐ | Worker: `...` |

## 3. تطبيق العميل (`/sms-client`) وتوثيق دورة حياة الرسالة
- **رقم هاتف البوابة المستخدم في `connectByPhone`:** `+967..........`
- **رقم المستلم:** `+967..........`
- **معرّف الرسالة (`message_id`):** `msg_...`

| المرحلة | الوقت | التفاصيل |
| --- | :---: | --- |
| `queued` | `HH:MM:SS` | تم إدراج الرسالة في `/sms_queue/{gatewayId}/{messageId}` |
| `processing` | `HH:MM:SS` | تم الحجز الذري عبر `runTransaction` بواسطة `claimed_by = ...` |
| `sent` | `HH:MM:SS` | تم تأكيد الإرسال عبر `SmsManager` (`RESULT_OK`) |
