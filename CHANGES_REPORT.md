# گزارش تغییرات — اعزام نصف نیرو و سه سطح سختی دشمن

پروژه: Domain (بازی استراتژی تسخیر برج، ۲.۵بعدی)
نوع تغییر: تنظیم گیمپلی پس از فاز ۷ (نه یک فاز جدید)
وضعیت: پیادهسازی و تستشده — ۶۹ بررسی خودکار، همه موفق.

## ۱. اعزام نصف نیرو

- با کشیدن از یک برج به برج دیگر (خودی یا رقیب)، بهجای همه سربازان، **نصف** آنها (گرد به پایین) اعزام میشوند:
  - ۲۰ سرباز → ۱۰ نفر
  - ۲۵ سرباز → ۱۲ نفر
  - ۱۵ سرباز → ۷ نفر
- برج مبدأ همیشه نصف نیروی خود را بهعنوان پادگان نگه میدارد.
- برجی که فقط ۱ سرباز دارد نمیتواند حمله کند (اعزام رد میشود)؛ حداقل ۲ سرباز لازم است.
- این قاعده برای **هر دو طرف** اعمال میشود چون هوش مصنوعی هم از همان سیستم فرمان (`request_dispatch`) استفاده میکند.
- محاسبه توان حمله هوش مصنوعی هم اصلاح شد تا فقط «نیروی قابلاعزام» (نصف) را در نظر بگیرد و با نیروی ناکافی حمله نکند.
- برج مقصد خودی همچنان تقویت میشود و قاعده نبرد/تسخیر تغییری نکرده است.

## ۲. سه سطح سختی رقیب

سختی فقط روی طرف دشمن اثر دارد (سرباز شروع و فاصله تصمیم AI) و قوانین بازیکن تغییر نمیکند. سه پریست در `scripts/core/difficulty.gd`:

| سختی | سرباز شروع دشمن | ضریب تولید دشمن | فاصله تصمیم AI | حداقل نیرو | ضریب احتیاط حمله |
|---|---|---|---|---|---|
| Easy | ۸ | ۱ (همان نرخ بازیکن) | ۶ ثانیه | ۱۲ | ۱٫۸ |
| Normal (پیشفرض) | ۱۲ | ۱ (همان نرخ بازیکن) | ۴٫۵ ثانیه | ۹ | ۱٫۵ |
| Hard | ۱۵ | ۱ (همان نرخ بازیکن) | ۳٫۵ ثانیه | ۶ | ۱٫۲ |

- تولید سربازان دشمن در هر سه سطح سختی **یکسان و برابر با نرخ بازیکن (۱ سرباز بر ثانیه)** است؛ سختی دیگر تولید را تغییر نمیدهد.
- انتخاب سختی در **صفحه انتخاب مرحله** با یک منوی کشویی «Enemy difficulty» انجام میشود و در فایل ذخیره کمپین (`difficulty`) ذخیره میشود.
- سختی فعلی در HUD مرحله (خط «Difficulty: …») نمایش داده میشود.
- ضریب تولید دشمن دیگر وجود ندارد؛ تولید دشمن چه روی برجهای اولیه و چه روی برجهایی که بعداً دشمن تسخیر میکند، با نرخ بازیکن یکسان است.
- پیشفرض Normal است؛ برای بازی راحتتر Easy را انتخاب کنید.

## ۳. فایلهای تغییریافته

- `scripts/core/difficulty.gd` (جدید): پریستهای سهگانه سختی.
- `scripts/towers/tower_manager.gd`: `get_dispatch_count()` و اعزام نصف نیرو.
- `scripts/ai/enemy_ai.gd`: `apply_difficulty()` و محاسبه توان بر اساس نصف نیرو.
- `scripts/ui/level_01.gd`: اعمال سختی، نمایش در HUD، تنظیم تولید دشمن و برجهای تسخیرشده.
- `scripts/campaign/campaign_manager.gd`: ذخیره/بازیابی سختی.
- `scripts/ui/campaign_select.gd` و `scenes/menus/campaign_select.tscn`: منوی انتخاب سختی.
- `scenes/levels/level_01.tscn`: خط Difficulty در HUD.

## ۴. نتیجه تست خودکار (۶۹ بررسی، همه PASS)

موارد کلیدی مرتبط با این تغییر:

```
PASS: dispatching sends half of the soldiers (20 -> 10)
PASS: odd counts round down (25 -> 12)
PASS: a tower with one soldier cannot dispatch
PASS: dispatch is rejected with fewer than 2 soldiers
PASS: drag dispatch sent exactly half the garrison (12 of 25)
PASS: source tower kept its half of the garrison
PASS: surviving attackers garrison the captured tower (4)
PASS: failed attack killed exactly the 2 attackers of a half dispatch (25 -> 23)
PASS: difficulty loaded from campaign settings (Easy)
PASS: Easy starts the enemy with 8 soldiers
PASS: Easy production rate equals the player's rate (1/s)
PASS: Easy configures the AI conservatively
PASS: Hard starts the enemy with 15 soldiers
PASS: Hard production rate equals the player's rate (1/s)
PASS: Hard configures the AI aggressively
PASS: HUD shows the selected difficulty
PASS: difficulty choice is saved
```

همچنین همه بررسیهای قبلی (قلمرو، ظرفیت، شهر، آموزش، برد/باخت، ذخیره، UI) دوباره PASS شدند.

## ۵. نکته درباره تعادل

- چون حالا هر دو طرف نصف نیرو میفرستند، حملات اولیه ضعیفترند؛ قبل از حمله به برج ۸ نفره باید حداقل ۱۸ سرباز ذخیره کنید تا ۹ نفر اعزام شود.
- Easy برای شروع راحت است؛ Normal متعادل؛ Hard فقط برای بازیکن باتجربه.
