# دليل إعداد Firebase السحابي — واجب الأسبوع الثامن

## 1) إنشاء مشروع Firebase
1. افتح [Firebase Console](https://console.firebase.google.com/) واضغط **Add project**.
2. اختر اسماً للمشروع مثل `sms-proxy-week8` ثم أنشئ المشروع.

## 2) تفعيل Authentication (Email/Password) وإضافة حساب المشرف
1. من القائمة الجانبية: **Build → Authentication → Get started**.
2. فعّل مزود **Email/Password** ثم اضغط **Save**.
3. (اختياري موصى به للأجهزة الجديدة والعميل دون كلمة مرور منفصلة) يمكنك أيضاً تفعيل **Anonymous** إن كنت ستستخدم طلب التفعيل الفوري من أجهزة غير مسجلة، أو تسجيل دخولها بحساب مستخدم عادي مخصص بالـ Email/Password.
4. انتقل إلى تبويب **Users → Add user**.
5. أدخل بريد المشرف (مثال: `admin@smsproxy.local`) وكلمة مرور قوية.
6. **انسخ الـ User UID** الناتج (مهم جداً للخطوة التالية).

## 3) تفعيل Realtime Database في وضع Locked Mode
1. من القائمة الجانبية: **Build → Realtime Database → Create Database**.
2. اختر أقرب منطقة جغرافية (مثل `europe-west1` أو `us-central1`).
3. اختر **Start in locked mode** ثم اضغط **Enable**.

## 4) استيراد بيانات البداية (`firebase_rtdb_seed.json`)
1. افتح الملف `firebase/firebase_rtdb_seed.json`.
2. استبدل **كل** ظهور لـ `REPLACE_WITH_ADMIN_UID` بـ **User UID** الخاص بحساب المشرف الذي نسخته.
   - يمكن فعل ذلك سريعاً عبر:
     ```bash
     sed -i 's/REPLACE_WITH_ADMIN_UID/YOUR_ACTUAL_UID/g' firebase/firebase_rtdb_seed.json
     ```
3. عدّل `admin_whatsapp` في `settings` إلى رقم واتساب المشرف بصيغة دولية (مثل `+96777XXXXXXX`).
4. في Firebase Console → **Realtime Database → Data → قائمة النقاط الثلاث (⋮) → Import JSON**.
5. ارفع الملف `firebase/firebase_rtdb_seed.json` وتأكد من ظهور العقد:
   - `admins`, `settings`, `phone_index`, `gateways`, `licenses`, `device_requests`, `sms_queue`, `audit_logs`.

## 5) نشر قواعد الأمان (`firebase_rtdb_rules.json`)
### الطريقة أ: من لوحة Firebase Console
1. انتقل إلى **Realtime Database → Rules**.
2. انسخ محتوى الملف `firebase/firebase_rtdb_rules.json` بالكامل واستبدل الموجود.
3. اضغط **Publish**.

### الطريقة ب: عبر Firebase CLI
```bash
npm install -g firebase-tools
firebase login
cp firebase/.firebaserc.example firebase/.firebaserc
# عدّل YOUR_FIREBASE_PROJECT_ID داخل firebase/.firebaserc
cd firebase
firebase deploy --only database
```

## 6) ملخص ما تفرضه قواعد الأمان (Locked Mode)
- الجذر مغلق بالكامل: `.read: false`, `.write: false`.
- **المشرف** (`admins/$uid === true`): صلاحية كاملة لإدارة الأجهزة، التراخيص، الطلبات، فهرس الأرقام، ومراقبة الطوابير.
- **منع تصعيد الصلاحيات**: لا يمكن لأي عميل أو بوابة تعديل `admins/$uid` أو `licenses/$gatewayId` أو `status` الخاص بجهازه.
- **طلب التفعيل بدون SMS (`/device_requests`)**: يُسمح بإنشاء طلب جديد فقط (`!data.exists()`) وبحالة `pending` فقط.
- **الربط عبر الرقم (`phone_index/$phone`)**: يربط رقم الهاتف بصيغة E.164 بـ `gateway_id` دون كشف جميع البوابات.
- **دورة حياة الرسالة الذرية (`/sms_queue/$gatewayId/$messageId`)**:
  - الإنشاء: فقط بحالة `queued` وبشرط أن تكون البوابة `approved` والترخيص `active` وغير منتهي الصلاحية (`expires_at > now`).
  - الحجز الذري: يُسمح للبوابة المالكة فقط بنقل الرسالة من `queued -> processing` مع تسجيل `claimed_by == device_id`.
  - الإكمال: لا يمكن إنهاء الرسالة إلى `sent` أو `failed` إلا من نفس الجهاز الحاجز (`claimed_by`).
  - عدم التلاعب بالحمولة: يمنع تعديل `to`, `body`, `sender_uid`, `created_at` بعد الإنشاء.

## 7) ربط Flutter عبر `flutterfire configure`
> **هام**: نفّذ الأمر **بعد** إنشاء Realtime Database حتى يتم تضمين `databaseURL` تلقائياً في `lib/firebase_options.dart`!
```bash
dart pub global activate flutterfire_cli
cd sms_proxy_app
flutterfire configure --platforms=android
```
تحقق من أن `lib/firebase_options.dart` يحتوي على حقل `databaseURL` غير فارغ (مثال: `https://<project-id>-default-rtdb.<region>.firebasedatabase.app`).
