# گزارش فاز ۶ — هوش مصنوعی دشمن و آموزش مرحله اول

پروژه: Domain (بازی استراتژی تسخیر برج، ۲.۵بعدی)
فاز: ۶ — هوش مصنوعی پایه دشمن + آموزش زمینه‌ای + برد/باخت
وضعیت: کامل و تست‌شده.

## بخش الف — هوش مصنوعی دشمن

- `scripts/ai/enemy_ai.gd` با تایمر تصمیم‌گیری قابل‌تنظیم (`decision_interval = 4` ثانیه در GameConfig).
- هر تصمیم:
  1. برج‌های خودی (آبی) و برج‌های قابل حمله (خنثی + بازیکن) را جدا می‌کند.
  2. هدف فعلی را معتبر نگه می‌دارد تا تسخیر شود یا واضحاً از توان خارج شود (جلوگیری از تغییر مداوم هدف).
  3. در غیر این صورت هدف با کمترین «قدرت مدافع + فاصله» را انتخاب می‌کند.
  4. فقط از برجی حمله می‌کند که نیروی قابل‌اعزام آن (نصف سربازان، طبق قاعده اعزام) از حداقل نیرو بیشتر و از مدافع هدف با ضریب اطمینان بیشتر باشد.
  5. اعزام را دقیقاً با همان `TowerManager.request_dispatch()` انجام می‌دهد که بازیکن استفاده می‌کند؛ قوانین مالکیت، نبرد، تولید و ظرفیت کاملاً یکسان است.
- بعداً سه پریست سختی Easy/Normal/Hard برای همین پارامترها اضافه شد (جزئیات در `CHANGES_REPORT.md`).
- هوش مصنوعی پیشرفته یا یادگیری ماشین ندارد؛ رفتار ساده و قابل‌پیش‌بینی است.

## بخش ب — آموزش مرحله اول

- `scripts/ui/tutorial.gd` یک پنل شش‌مرحله‌ای غیرمسدودکننده (non-modal) است؛ بازی را pause نمی‌کند و فقط دکمه‌های خودش کلیک را می‌گیرند، بنابراین نبرد فعال قطع نمی‌شود.
- متن مراحل دقیقاً مطابق درخواست:
  1. «Welcome! This is your red tower. It automatically produces soldiers.»
  2. «Drag from your tower to a gray tower to send your soldiers.»
  3. «Defeat the defenders to capture the tower.»
  4. «Captured towers automatically produce soldiers for you.»
  5. «Your territory expands when you capture towers.»
  6. «The larger your territory, the higher your maximum soldier capacity.»
- نمایش تدریجی: مرحله ۲ پس از اولین اعزام، مراحل ۳ و ۴ پس از اولین تسخیر و مرحله ۶ بعد از دومین تسخیر فعال می‌شود.
- هایلایت: مرحله اول حلقه دور برج بازیکن؛ مرحله آخر هایلایت خط ظرفیت HUD.
- دکمه Next برای رد کردن هر پیام، دکمه Skip Tutorial برای حذف کامل آموزش.
- پیشرفت آموزش در همان فایل ذخیره کمپین (`user://campaign_progress.json`) ذخیره می‌شود؛ مراحل کامل‌شده در اجراهای بعدی تکرار نمی‌شوند.

## بخش ج — برد و باخت

- برد: بازیکن مالک هر ۱۰ برج شود → صفحه «VICTORY» + دکمه Retry + دکمه Return to Campaign؛ `CampaignManager.complete_level(1)` فراخوانی و مرحله ۲ باز می‌شود.
- باخت: دشمن مالک هر ۱۰ برج شود → صفحه «DEFEAT» با همان دو دکمه.
- Retry صحنه مرحله را دوباره بارگذاری می‌کند؛ Return to Campaign به صفحه انتخاب مرحله برمی‌گردد.
- ابزار دیباگ موقت فاز ۱ (Simulate Level 1 Complete) حذف شد، چون برد واقعی جای آن را گرفت.

## نتیجه تست خودکار

```
PASS: enemy AI issued a dispatch through the shared command system
PASS: enemy AI captured a tower on its own
PASS: tutorial progress loads from the save data
PASS: tutorial reaches the territory/capacity steps
PASS: tutorial step is persisted to the save file
PASS: defeat screen appears when the enemy owns every tower
PASS: defeat title is correct
PASS: game is not over while the player still owns a tower
PASS: victory screen appears when the player owns every tower
PASS: victory title is correct
PASS: victory unlocks Level 2
PASS: tutorial progress is saved alongside campaign progress
```

## وضعیت الزامات فاز ۶

| # | الزام | وضعیت |
|---|---|---|
| ۱ | شناسایی برج‌های خودی | ✅ |
| ۲ | شناسایی برج‌های خنثی/دشمن | ✅ |
| ۳ | بررسی تعداد سرباز | ✅ |
| ۴ | تخمین معقول بودن حمله | ✅ |
| ۵ | انتخاب هدف | ✅ |
| ۶ | اعزام با همان سیستم فرمان بازیکن | ✅ |
| ۷ | پرهیز از حمله با نیروی ناکافی | ✅ |
| ۸ | پرهیز از تغییر مداوم هدف | ✅ |
| ۹ | بازه تصمیم قابل‌تنظیم | ✅ |
| ۱۰ | رعایت ظرفیت و تولید | ✅ |
| - | آموزش ۶ مرحله‌ای با متن‌های خواسته‌شده | ✅ |
| - | نمایش تدریجی | ✅ |
| - | هایلایت برج/UI مرتبط | ✅ |
| - | عدم قطع نبرد فعال | ✅ |
| - | قابل رد کردن و قابل skip | ✅ |
| - | عدم تکرار مراحل کامل‌شده | ✅ |
| - | برد/باخت + صفحه نتیجه + Retry + بازگشت | ✅ |
| - | ذخیره پیشرفت و باز شدن مرحله ۲ | ✅ |
| - | فقط مرحله ۱ محتوای گیم‌پلی دارد | ✅ (مراحل ۲-۵ پیام «not available yet» می‌دهند) |

## فایل‌های ایجاد/ویرایش‌شده در این فاز
- `scripts/ai/enemy_ai.gd`
- `scripts/ui/tutorial.gd`
- `scripts/ui/level_01.gd` (برد/باخت، اتصال آموزش، به‌روزرسانی HUD)
- `scripts/campaign/campaign_manager.gd` (ذخیره پیشرفت آموزش)
- `scenes/levels/level_01.tscn` (پنل آموزش، صفحه نتیجه، HUD)
- `scripts/ui/campaign_select.gd` و `scenes/menus/campaign_select.tscn` (پیام مرحله بدون محتوا)
