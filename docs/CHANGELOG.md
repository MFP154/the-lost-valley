# سجل التطوير

## 27 ديسمبر 2026 - النسخة 0.1 (أول نسخة تلعب)

- مشروع Godot 4.8 كامل يفتح في المحرر ويشتغل.
- آدم: موديل مبدئي، مشي وجري ونط، كاميرا من ورا الكتف بتلف بالماوس أو بالسحب.
- الوادي: تضاريس مولّدة بالكود (تلال + جبال حوالين)، نهر بمياه، غابة 220 شجرة، صخور.
- القرية: 5 بيوت، دكان، مزارع، بير، عمود نور، وطريق ترابي.
- باب بيتفتح بأنيميشن لما تضغط تفاعل.
- ورقة بالعربي تتقرا في البيت القديم + شاشة قراءة بخط عربي (Amiri).
- إلياس: شخصية واقفة قدام الدكان بكلام.
- مهمة من 3 خطوات مع نص مهمة على الشاشة.
- تحكم لمس كامل للموبايل: عصا مشي + سحب للكاميرا + زر تفاعل + زر جري.
- تصدير: APK أندرويد موقّع (arm64 + armv7) و exe ويندوز.
- أوضاع الجرافيكس: GL Compatibility عشان يشتغل على موبايلات قديمة.

### تحديث آخر اليوم (23:20)

- صوت: هوا شغال في الخلفية، خطوات وقت المشي، وصوت للباب.
- حفظ تلقائي: اللعبة بتحفظ مكان آدم ومرحلة المهمة، وترجع تكمل من نفس المكان.
- دانيال: شخصية تانية قدام الدكان بكلام مختلف.
- شاشة تحميل + رسالة خطأ واضحة: لو اللعبة اتأخرت في التشغيل على موبايل، بتطلع شاشة فيها إصدار المحرك وحجم الشاشة بدل شاشة سودا.
- تم إعادة تصدير الـAPK والـexe بعد كل الإضافات دي والتحقق منهم.

## اختبارات الشكل (مش جزء من اللعبة)

- مشروع منفصل فيه نسختين لنفس المكان بنفس الكاميرا: واحدة واقعية بمواد PBR وسماء حقيقية وSSAO، وواحدة ستايل مسطح الألوان.
- الغرض: مدحت يختار اتجاه الشكل بعينه قبل ما نبني عليه.

## 28 ديسمبر 2026 (بداية اتجاه الواقعي) - المنطقة الأولى

- مدحت اختار الاتجاه الواقعي، والمنطقة الأولى (مدخل الوادي والقرية) هي اللي بنشتغل عليها.
- الأرض بقت بمادة حقيقية (خرسانة/تراب/عشب) مع normal map وroughness، مش لون مسطح.
- البيوت: أساس حجري، شبابيك بخشب وزجاج غامق، أسطح قرميد بحواف، أبواب خشب.
- الشجر: تيجان متجمعة بثلاث أشكال مختلفة بدل كورة واحدة، وجذوع بخش حقيقي.
- شجيرات متفرقة في القرية، وصخور بمادة حجر.
- سماء فيزيائية وشمس بظلال ناعمة، ACES tone mapping، SSAO وbloom على نسخة الكمبيوتر.
- آدم بقى جسم مقسّم (جاكيت، بنطلون، جزمة، شنطة) بدل كبسولة، وبيتحرك أطرافه وقت المشي.
- الكمبيوتر بيستخدم Forward+، والموبايل لسه GL Compatibility بنفس المواد والسماء.

## المرحلة 2 — إحساس اللعب والمهمة الكاملة

- الكاميرا بقت بتتحرك بنعومة (easing) بدل ما تنط، وفيها تصادم مع الحيطة.
- صوت خفيف وارتجاج بسيط للكاميرا لما آدم يخبط في حيطة أو حاجة.
- فرملة أبطأ من التسريع، فالمشي بقى له وزن.
- المهمة بقت كاملة: القرية ← الورقة ← إلياس ← المخيم في الغابة ← الدفتر ← رجوع لإلياس.
- طريق ترابي بيطلع من القرية للغابة، ومخيم فيه خيمة ونار وكرتونة والدفتر عليها.
- مؤشر حفظ على الشاشة: "تم الحفظ ✓" و"رجعت لآخر حفظ ✓".
- اختبار داخلي بيمشي المسار كله لوحده ويتأكد إن الحركة والمهمة والحفظ شغالين.

## المرحلة 2ب — إحساس الحركة (تقنيات من ملف خارجي)

- Coyote time ربع ثانية: تقدر تنط بعد ما تسيب الأرض بشوية.
- Jump buffer: لو دوست نط قبل ما تنزل، النطة بتتنفذ أول ما توصل.
- نطة متغيرة الارتفاع: لو سيبت الزر بدري، النطة توقف.
- تسريع 16 وفرملة 20، تحكم في الهوا 35%، ولف الجسم بسرعة 12.
- الجري بيوسّع زاوية الكاميرا من 70 لـ78 بنعومة.
- الجسم بيتمايل مع السرعة ومع اللف، وبيتضغط لما ينزل من نطة عالية.
- floor_snap 0.35 عشان ما يتهزش على المنحدرات.
- إشارة landed(impact_speed) عشان الصوت ورد فعل الكاميرا يتناسبوا مع قوة النزول.
- زر نط جديد على شاشة الموبايل.

## 2026-12-28 00:35 — road visible, forest density, camp reads

- Fixed: every road and path mesh was wound face-down, so the renderer culled it and no road was visible in any build until now. Wound up, raised 0.30 m over the terrain.
- Added village props: barrels and crates by the store, hay by the barn, rail fence along the road, laundry line, hand cart, stones.
- Added a dense forest belt around the camp: 130 trees, 180 undergrowth bushes, path corridor kept clear.
- Camp: ridge pole, blanket at the entrance, bigger fire ring (9 stones), visible flame, stronger fire light, darker canvas.
- Interior of the old house: timber ceiling under the roof, floor raised above the foundation, real shelf with posts and items, fill light on the character.
- Mission: hand the notebook back to Elias closes the mission (stage 6); objectives are correct after load at every stage.
- House windows read as windows: dark panes on the wall face with boards across the lower half and shutters swung open. They were framed blank wall before.
- Bushes no longer block the road corridor or the old house doorway.
- A warm light just inside the old house door so the opening reads from outside.
- River has a real water shader (assets/water.gdshader): shallow pale water at the banks, dark water in the middle, slow ripples. It was a flat blue plane.
- Farm plots follow the ground. They used to float 1-2 m above the terrain at every site, which read as a stack of floating steps on the riverbank.
