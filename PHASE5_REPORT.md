# گزارش فاز ۵ — ظرفیت مبتنی بر قلمرو و شهر تزئینی

پروژه: Domain (بازی استراتژی تسخیر برج، ۲.۵بعدی)
فاز: ۵ — اتصال قلمرو به ظرفیت برج‌ها + شهرک تزئینی ساده
وضعیت: کامل و تست‌شده.

## بخش الف — ظرفیت مبتنی بر قلمرو

### فرمول و پیکربندی
- فرمول: `Capacity = BaseCapacity + floor(PlayerTerritoryArea / AreaPerCapacityBonus) * CapacityBonus`
- مقادیر در `GameConfig` (فایل `resources/configs/game_config.tres`):
  - `base_capacity = 20`
  - `area_per_capacity_bonus = 100`
  - `capacity_bonus = 5`
- ظرفیت محاسبه‌شده به **همه برج‌های همان بازیکن** اعمال می‌شود (قرمز از مجموع مساحت قرمزها، آبی از مجموع مساحت آبی‌ها).
- برج‌های خنثی ظرفیت پایه خود (۲۰) را نگه می‌دارند.
- نرخ تولید مستقل از مساحت است و تغییری نکرده.
- با هر تغییر مالکیت، `_recalculate_capacities()` دوباره از مساحت‌های به‌روزشده محاسبه و اعمال می‌شود.
- کاهش ظرفیت هیچ سربازی را حذف نمی‌کند؛ فقط تولید متوقف می‌شود تا شمارش به سقف جدید برسد (در تست تأیید شد).

## بخش ب — شهرک تزئینی

- `scripts/city/city_builder.gd` داخل هر سلول Voronoi، خانه‌های کوچک و گاهی بازار (مدل جعبه‌ای بزرگ‌تر با سقف) می‌سازد.
- تعداد ساختمان متناسب با مساحت سلول است (`area / 26` با محدوده ۱ تا ۱۶) — سلول کوچک کمتر، سلول بزرگ بیشتر.
- موقعیت‌ها با RNG با seed ثابت بر اساس شناسه برج تولید می‌شوند: تکرارپذیر و مستقل از مالکیت.
- نمونه‌گیری نقاط با آزمون داخل‌بودن چندضلعی + حاشیه ۰٫۶۲ از لبه‌ها انجام می‌شود تا ساختمان‌ها همیشه داخل سلول و دور از برج بمانند (فاصله حداقل ۱٫۹ از هر برج) و با هم هم‌پوشانی نداشته باشند.
- ساختمان‌ها هیچ collider ندارند و حرکت سرباز را مسدود نمی‌کنند.
- رنگ خانه‌ها و بام‌ها با تملک سلول به‌آرامی به ته‌رنگ قرمز/آبی/خاکستری تغییر می‌کند؛ موقعیت‌ها هرگز جابه‌جا نمی‌شوند.
- هیچ شبیه‌سازی اقتصاد/جمعیت/ارتقا وجود ندارد؛ شهر فقط تزئینی است.

## بخش ج — بازخورد بصری

- هنگام تسخیر: فلاش روشن روی متریال سلول قلمرو و سپس محو شدن به رنگ مالک جدید (۰٫۵ ثانیه).
- HUD بلافاصله مساحت، ظرفیت، تعداد برج و مجموع سرباز را به‌روز می‌کند.
- رنگ شهرک همان سلول با کمی تأخیر هم‌راستا با مالک جدید تغییر می‌کند.
- تعداد ساختمان‌ها متناسب با مساحت هر سلول است؛ چون هندسه قلمرو در این نسخه ثابت است، تعداد ساختمان‌ها هم ثابت می‌ماند و فقط رنگ عوض می‌شود (مطابق قواعد فاز).

## نتیجه تست خودکار

```
PASS: player capacity follows the territory formula (25)
PASS: neutral towers keep base capacity 20
PASS: decorative city buildings were generated (42 total)
PASS: small cells still contain at least one building
PASS: all buildings stay inside their cell and away from towers
PASS: building placement is deterministic across rebuilds
PASS: capacity can be lowered by territory loss
PASS: lowering capacity does not delete existing soldiers
PASS: production stops while soldiers are above the new capacity
PASS: captured tower's Voronoi cell changed to player ownership
PASS: player territory area increased after capture (121.6 -> 227.0)
PASS: capacity recalculated from new territory (30)
PASS: capacity increased after territory grew
```

## وضعیت الزامات فاز ۵

| # | الزام | وضعیت |
|---|---|---|
| - | فرمول ظرفیت با مقادیر ۲۰/۱۰۰/۵ | ✅ |
| - | اعمال روی همه برج‌های همان بازیکن | ✅ |
| - | استفاده از مساحت مجموع هر رنگ | ✅ |
| - | ظرفیت پایه برای خنثی‌ها | ✅ |
| - | استقلال نرخ تولید از مساحت | ✅ |
| - | محاسبه مجدد با تغییر مالکیت | ✅ |
| - | حذف نکردن سرباز با کاهش ظرفیت | ✅ |
| - | توقف تولید روی/بالای سقف جدید | ✅ |
| ۱ | سلول کوچک ساختمان کمتر | ✅ |
| ۲ | سلول بزرگ ساختمان بیشتر | ✅ |
| ۳ | ماندن ساختمان داخل چندضلعی | ✅ |
| ۴ | عدم تداخل با برج‌ها | ✅ |
| ۵ | مسدود نکردن حرکت سرباز | ✅ (بدون collider) |
| ۶ | تولید موقعیت قطعی (deterministic) | ✅ |
| ۷ | جابه‌جا نشدن ساختمان‌ها با تغییر مالکیت | ✅ |
| ۸ | رنگ ساختمان هم‌راستا با تملک | ✅ |
| ۹ | بدون شبیه‌سازی پیچیده شهر | ✅ |
| - | بازخورد ظرفیت/قلمرو/شهر | ✅ |
| - | بدون سیستم منابع/اقتصاد | ✅ |

## فایل‌های ایجاد/ویرایش‌شده در این فاز
- `scripts/core/game_config.gd` و `resources/configs/game_config.tres`
- `scripts/city/city_builder.gd`
- `scripts/towers/tower_manager.gd` (`set_owner_capacity`، `max_capacity`، توقف تولید)
- `scripts/ui/level_01.gd` (`_recalculate_capacities`، HUD، اتصال شهر)
- `scenes/levels/level_01.tscn` (نود Buildings و HUD)
