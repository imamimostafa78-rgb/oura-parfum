# أين أضع الصور؟

public/images/
├── logo/            ← اللوغو (موجود: oura-logo.jpeg)
├── hero/            ← الصورة الرئيسية للصفحة الأولى  (مثال: hero.jpg)
└── perfumes/
    ├── homme/       ← صور العطور الرجالية
    └── femme/       ← صور العطور النسائية

قواعد التسمية لصور العطور: اسم العطر بحروف لاتينية صغيرة وشرطات، مثال:
  perfumes/homme/sauvage.jpg
  perfumes/femme/rose-gold.jpg

- الصيغة: JPG أو PNG أو WEBP.
- لا تُعدَّل الصور ولا القنينات ولا الملصقات: أضعها كما هي.
- بعد تشغيل المتجر، يمكنك أيضاً رفع/تغيير أي صورة من لوحة الإدارة (/admin/products)
  فتُحفظ في Supabase Storage (bucket: site-images) وتظهر مباشرة في المتجر.
