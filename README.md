# KAWN LIBRARY | مكتبة الكون

منصة عربية للكتب والقراءة والكتابة والمجتمع ولجنة المراجعة.

- Android application ID: `com.kawn.library`
- Flutter package: `kawn_library`
- Backend: `backend/` (Node.js)
- Database: `supabase/migrations/`

## الوظائف الموجودة في هذه النسخة
- تسجيل الدخول وإنشاء الحساب واستعادة كلمة المرور وبدء Google OAuth.
- مكتبة الكتب المنشورة والبحث بالعنوان وقارئ الفصول.
- حفظ تقدم القراءة، الإشارات المرجعية، وتقييم الكتاب.
- مساحة الكاتب: إنشاء مسودة وفصل، إرسال العمل للجنة، ونشر العمل بعد الموافقة.
- المجتمع: نشر المنشورات وعرضها.
- الرسائل: إرسال رسالة إلى مستخدم باستخدام اسم المستخدم وعرض الرسائل.
- الإشعارات الخاصة والعامة وعرضها.
- واجهة لجنة المراجعة: استلام العمل، إصدار الموافقة أو الرفض أو طلب التعديلات.
- لوحة الإدارة: الإحصاءات، المستخدمون والأدوار وحالة الحساب، حالات الكتب، البلاغات، إعدادات المنصة، الإشعارات العامة، ودليل التدقيق.
- Backend للمهام الأدبية عبر Gemini، والتحقق من المستخدم والأدوار، وإرسال FCM عبر webhook.
- GitHub Actions لتوليد ملفات Android وبناء APK وAAB.

## حدود يجب عدم اعتبارها منجزة
- لم يتم تفعيل SDK الخاص بـ Firebase داخل Flutter لتسجيل رموز الأجهزة تلقائياً؛ لذلك دفع FCM يحتاج إعداداً إضافياً واختباراً على جهاز.
- لا توجد بعد فوترة Google Play Billing أو تكامل AdMob فعلي.
- الرسائل تعمل كإرسال/عرض أساسي، وليست محادثات لحظية أو واجهة محادثة متكاملة.
- لم يتم اختبار Google OAuth أو RLS أو SQL على مشروع Supabase حي.
- لم يتم تشغيل Flutter analyze أو Flutter test أو بناء APK/AAB في بيئة إعداد هذا الملف؛ يجب أن ينجح GitHub Actions قبل اعتبار التطبيق قابلاً للإصدار.

## إعداد Flutter

يحتاج البناء إلى Flutter stable وDart 3.4 أو أحدث.

مرّر إعدادات العميل الآمنة عبر:
```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY \
  --dart-define=BACKEND_URL=https://YOUR-BACKEND.onrender.com
```

لا تضع `SUPABASE_SERVICE_ROLE_KEY` أو `GEMINI_API_KEY` داخل تطبيق Flutter أو GitHub artifacts. هذه أسرار خادم Render فقط.

## إعداد Supabase

شغّل ملفات SQL بالترتيب في Supabase SQL Editor (بما فيها الترحيلات الجديدة 0005 و0006):
1. `supabase/migrations/0001_schema.sql`
2. `supabase/migrations/0002_rls.sql`
3. `supabase/migrations/0003_workflow_rpc.sql`
4. `supabase/migrations/0004_auth_profile_trigger.sql`
5. `supabase/migrations/0005_committee_role_sync.sql`
6. `supabase/migrations/0006_book_workflow_protection.sql`

فعّل Email وGoogle من Authentication → Providers. لإعداد Google OAuth، أضف redirect URI التالي في إعدادات Supabase ومزود Google:
`com.kawn.library://login-callback/`

بعد إنشاء حساب المدير، نفّذ يدوياً مرة واحدة:
```sql
select bootstrap_first_admin('your@email.com');
```

## Backend

```bash
cd backend
npm test
npm start
```

متغيرات Render المطلوبة موضحة في `.env.example` و`render.yaml`. احتفظ بمفتاح service role وGemini وWebhook وFirebase في Render Environment فقط.

## GitHub Actions

أضف GitHub repository secrets التالية:
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `BACKEND_URL`

سيتم إنشاء `build.env.json` أثناء CI ثم بناء APK وAAB. لا تضف ملف المفاتيح إلى المستودع.
