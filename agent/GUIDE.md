# وكيل FORMULA-RACING

وكيل برمجي يشتغل داخل GitHub Actions ويستخدم نموذج ذكاء اصطناعي خارجي عبر API.
ماكو شي يشتغل بالخلفية 24 ساعة: كل تشغيل عبارة عن أجزاء متتابعة، وكل جزء يحفظ تقدمه.

## شلون يشتغل

1. **المدير** (`tasks/team.md`) يقرأ اللعبة ويوظف وكيلاً لكل جزء (40 على الأقل) ويعطي كل واحد مهمة.
2. **الوكلاء** يشتغلون واحد ورا الثاني. كل واحد يعدل على فرع خاص `ai-task/...`.
3. **الفحص**: كل السكربتات تنترجم، اختبارات `game/tests` تنجح، ومحاكاة السباق تخلص بلا أخطاء جديدة.
4. الشغل الناجح فقط ينتقل إلى فرع الفريق `ai-team/team`، وإله Pull Request واحد (مسودة).
5. أنت تراجع وتدمج. الوكيل ما يدمج، وما يگدر يعدل `main` ولا `.github` ولا كوده.

## إعداد لمرة واحدة

حتى يگدر الوكيل يفتح Pull Request بنفسه: **Settings ← Actions ← General ← Workflow permissions**
← فعّل **Allow GitHub Actions to create and approve pull requests** ← Save.
بدونها الشغل ينحفظ على الفرع، ويطبع بالسجل رابطاً تفتح منه الـ PR بيدك.

## التحكم من Safari على الآيفون

كل التعديلات على فرع **`ai-agent-development`** (اختاره من زر الفروع).

| تريد | تسوي |
|---|---|
| مهمة جديدة | `agent/tasks` ← Add file ← `اسم.md` ← اكتب المطلوب ← Commit |
| تشغيل أو استئناف | عدّل `agent/tasks/trigger.txt` (اكتب اسم مهمة، أو أي رقم حتى يكمل الطابور) ← Commit |
| متابعة | تبويب **Actions**، أو ملف `reports/team-team.md` على فرع `agent-state` |
| إيقاف | Actions ← التشغيل ← **Cancel run**، أو `"enabled": false` بملف `agent/config.json` |
| إيقاف الفريق | أضف `status: paused` برأس `tasks/team.md` |
| مراجعة | تبويب **Pull requests** ← Files changed |

## الموافقة على مزود (بدونها ما ينرسل أي طلب)

1. أنشئ مفتاحاً **من حساب ما بيه بطاقة دفع**، حتى يستحيل ينسحب منك شي.
2. أضفه: Settings ← Secrets and variables ← Actions ← New repository secret
   (مثلاً `GEMINI_API_KEY`). لا ترسله بأي محادثة.
3. بملف `agent/config.json` غيّر سطرين. لـ OpenRouter (السر `OPENROUTER_API_KEY`، موديلات مجانية،
   50 طلب باليوم بدون رصيد): `"provider": "openrouter"` و `"approved": "openrouter:openrouter/free"`.
   أو لـ Gemini (السر `GEMINI_API_KEY`):
   `"provider": "gemini"` و `"approved": "gemini:gemini-3.5-flash-lite"`.

الحفظ يشغّل المدير مباشرة.

## تغيير المزود

أي خدمة بصيغة OpenAI chat completions مع tool calling تنضاف بـ `providers` بملف
`config.json` (`base_url`, `model`, `key_env`, الأسعار، الحدود). إذا كان اسم السر جديداً
أضف سطراً إله بملف `.github/workflows/agent-run.yml`.

## الحدود

`config.json` ← `limits`: دورات لكل جزء ولكل مهمة، دقائق، توكنات، مرات الفحص، عدد وحجم
الملفات، و `max_cost_usd: 0` يرفض أي نموذج إله سعر. وكل تشغيل بيه 20 جزءاً كحد أعلى.
حد الطلبات اليومي والدقيقي لكل مزود داخل إعداداته.

## الأمان

- خطوة النموذج إلها مفتاح API فقط، وبلا صلاحية كتابة. خطوة النشر إلها صلاحية كتابة وبلا مفتاح.
- النموذج ما عنده Shell ولا إنترنت ولا حذف؛ أدواته قراءة وتعديل ملفات ضمن `game/` و `docs/`.
- كود اللعبة يتشغل بمعزل (Docker أو unshare) بلا شبكة وبلا أسرار.
- المستودع عام: السجلات والتقارير وفرع الحالة يشوفها أي شخص.
- **راجع قبل الدمج**: دمج الكود بـ `godot-game` يخليه يتشغل داخل بناء اللعبة اللي عنده
  صلاحية كتابة ومفتاح الأصوات.

## حدود ما يقدر عليه

- ما يشوف الشاشة: الشكل والصوت وسلاسة الآيفون ما تنفحص.
- ما يصنع صور أو مجسمات أو أصوات؛ يكتب كود وملفات نصية فقط.
- جودة الشغل بقدر جودة النموذج، وسرعته بقدر حصته المجانية.

## الاختبارات

```
export GODOT_BIN=/path/to/Godot_v4.7.2-stable_linux.x86_64
python3 -m unittest discover -s agent/tests -t . -v
```
