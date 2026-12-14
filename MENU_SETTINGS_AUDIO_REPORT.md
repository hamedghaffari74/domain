# گزارش فاز: بازطراحی منوی اصلی، صفحه تنظیمات و سیستم صوتی مرکزی

تاریخ: 2026-12-14
وضعیت: تکمیل‌شده

## خلاصه

در این فاز منوی اصلی از یک صفحه ساده به یک منوی سینمایی و حرفه‌ای تبدیل شد، صفحه تنظیمات کامل
(Audio / Display / Gameplay) ساخته شد و یک سرویس صوتی مرکزی (`AudioManager`) روی کل بازی اضافه شد.
هیچ قانون گیم‌پلی تغییر نکرد و لِوِل‌های ۱ تا ۲۰ دست‌نخورده ماندند. تمام تنظیمات روی
`user://settings.cfg` ذخیره می‌شوند و در اجرای بعدی بازی برمی‌گردند؛ فایل پیشرفت کمپین جدا مانده است.

## فایل‌های جدید

| فایل | نقش |
| --- | --- |
| `scripts/audio/audio_manager.gd` | اتولود سرویس صدا: باس‌ها، موسیقی با fade، استخر UI/SFX، cooldown، سیم‌کشی خودکار دکمه‌ها |
| `scripts/core/game_settings.gd` | اتولود تنظیمات: مقادیر، ذخیره/بازیابی، اعمال صدا/نمایش/تولتیپ، ریست |
| `scripts/ui/menu_background.gd` | پس‌زمینه سینمایی تمام‌کد: گرادیان، ستاره، کوه، مه، ذرات، ویگنت |
| `scripts/ui/menu_emblem.gd` | نشان طلایی بالای لوگو، با پالس آرام |
| `scripts/ui/settings_panel.gd` | پنل تنظیمات سه‌تبی، ساخته‌شده در کد |
| `scenes/menus/settings_panel.tscn` | صحنه پوسته پنل تنظیمات (Control + اسکریپت) |
| `default_bus_layout.tres` | باس‌های Master / Music / SFX / UI |
| `assets/audio/CREDITS.md` | منبع و لایسنس همه فایل‌های صوتی |

## فایل‌های تغییرکرده

- `scenes/menus/main_menu.tscn` و `scripts/ui/main_menu.gd`: منوی جدید با پس‌زمینه، لوگو، سه دکمه و
  نمونه پنل تنظیمات.
- `scripts/ui/ui_art.gd`: دو helper مشترک `focus_ring()` و `animate_hover()` برای فوکوس کیبورد و
  انیمیشن hover یکسان در منو و تنظیمات.
- `project.godot`: ثبت اتولودها به ترتیب `AudioManager`، `GameSettings`، `CampaignManager`.
- `scripts/ui/campaign_select.gd`: موسیقی منو، صداهای Back/Shop/Level، صدای error برای قفل، و
  اعمال حساسیت اسکرول موس از تنظیمات.
- `scripts/ui/level_panel.gd` / `shop_panel.gd`: صداهای open/close/select/confirm/error و
  جلوگیری از صدای تکراری دکمه‌ها.
- `scripts/ui/result_screen.gd` / `hud.gd`: صدای confirm/back.
- `scripts/levels/level_controller.gd`: موسیقی گیم‌پلی و صداهای dispatch، combat، capture،
  tower_lost، city_formed و جینگل victory/defeat (فقط با رویدادهای واقعی).
- `agent.md`: مستندات فنی به‌روز شد.

## منوی اصلی

- **پس‌زمینه:** گرادیان سرمه‌ای تیره، ستاره‌های چشمک‌زن، دو نور گرم/سرد، دو خط کوه کم‌پلی، مه
  متحرک، ذرات طلایی و ویگنت. همه با `_draw` رسم می‌شوند؛ هیچ تصویری اضافه نشد و برای رندرر
  موبایل با بازترسیم ۳۰ فریمی سبک نگه داشته شد.
- **لوگو و نشان:** نشان طلایی پالس‌دار + تیتر `DOMAIN` با سایه/outline و تگ‌لاین
  `A STRATEGY CAMPAIGN`.
- **دکمه‌ها:** `Play / Campaign`، `Settings`، `Exit`. هر سه state عادی، hover، pressed و
  focus دارند؛ hover یک scale ملایم ۱.۵٪ و صدا دارد. فوکوس با حلقه طلایی دیده می‌شود.
- **ترنزیشن‌ها:** ورود با fade از سیاه و fade-in پله‌ای دکمه‌ها؛ خروج Play/Exit با fade به سیاه.
- **دکمه Settings:** دیگر disabled نیست؛ پنل تنظیمات را به‌صورت overlay باز می‌کند.
- **Play:** به `res://scenes/menus/campaign_select.tscn` می‌رود. **Exit:** ابتدا صدا را متوقف
  می‌کند و بعد از دو فریم خارج می‌شود.

## صفحه تنظیمات

پنل با سه تب `Audio` / `Display` / `Gameplay`، دکمه واضح `Back` در پایین و پشتیبانی از `Esc`.
کلیک روی پس‌زمینه تیره هم پنل را می‌بندد. تب فعال با طلایی مشخص می‌شود و فوکوس کیبورد با آن
همراه می‌شود؛ تغییر تب با fade محتوا انجام می‌شود.

### Audio

- اسلایدرهای `Master`، `Music`، `SFX`، `UI` با درصد زنده (0–100٪).
- تغییرات بلافاصله روی `AudioServer` اعمال می‌شوند؛ ذخیره دیسک هنگام درگ با debounce ۰.۴ ثانیه و
  هنگام بستن پنل انجام می‌شود (نه برای هر فریم درگ).
- `Mute all sound` با حفظ سطح‌های قبلی.
- `Test SFX` یک صدای گیم‌پلی واقعی روی باس SFX پخش می‌کند (بدون صدای UI اضافه).
- `Reset to Default` فقط تنظیمات همین تب را برمی‌گرداند.

### Display

- `Resolution` از لیست ۱۱۵۲×۶۴۸ تا ۳۸۴۰×۲۱۶۰، فیلترشده بر اساس اندازه صفحه؛ رزولوشن ذخیره‌شده
  همیشه در لیست می‌ماند.
- `Fullscreen` (خاموش = Windowed) و `VSync`.
- `Apply` هر سه مقدار را با هم ذخیره و اعمال می‌کند؛ پنجره در حالت windowed وسط صفحه قرار می‌گیرد
  و اندازه به ناحیه قابل‌استفاده صفحه محدود می‌شود.
- روی headless / موبایل / وب گزینه‌ها disabled می‌شوند و یادداشت توضیحی نشان داده می‌شود، چون
  مدیریت پنجره در اختیار سیستم است.
- `Reset to Default` همین تب را به ۱۱۵۲×۶۴۸ / windowed / VSync روشن برمی‌گرداند.

### Gameplay

- `Show tooltips`: همه Tooltipهای بازی را زنده مخفی/بازیابی می‌کند (متن اصلی در meta نگه داشته
  می‌شود).
- `Scroll sensitivity` برای اسکرول چرخ موس روی نقشه کمپین، بازه ۰.۲۵x تا ۲.۰x. درگ نقشه تغییری
  نمی‌کند.
- چون دوربین نبرد به‌صورت خودکار fit می‌شود، تنظیم «حساسیت دوربین» وجود ندارد و همین موضوع در
  پنل به‌صورت شفاف توضیح داده شده است.
- زبان عمداً اضافه نشد (پروژه فعلاً localization ندارد).

## سیستم صوتی

- **باس‌ها:** `Master`، `Music`، `SFX`، `UI`؛ سه باس آخر به Master می‌فرستند.
- **موسیقی:** `menu` و `gameplay`. `play_music()` اگر همان ترک در حال پخش باشد کاری نمی‌کند؛
  ترک قبلی کامل fade-out می‌شود و بعد ترک جدید fade-in می‌شود (دو ترک هم‌زمان audible نیستند).
  `stop_music()` برای صفحه نتیجه و جینگل برد/باخت.
- **UI:** hover, click, open, close, select, confirm, error, toggle, back. هر صدا cooldown دارد،
  صدای hover بعد از یک صدای قوی‌تر ۱۲۰ms سرکوب می‌شود و همان صدا restart می‌شود نه stack.
- **Gameplay:** dispatch, combat, capture, tower_lost, city_formed, test, victory, defeat؛ با
  cooldown، سقف voice و pitch تصادفی کوچک. combat روی همان فریمی که capture رخ می‌دهد تکرار نمی‌شود.
- **سیم‌کشی خودکار:** هر `BaseButton` هنگام ورود به درخت صداهای hover/focus/press را می‌گیرد.
  override با `set_meta(&"ui_sound", &"confirm"/&"back"/&"select")`؛ مقدار `&""` یعنی خود اسکریپت
  صدای نتیجه را پخش می‌کند؛ `set_meta(&"ui_silent", true)` دکمه را کامل بی‌صدا می‌کند.
  CheckButton/CheckBox به‌صورت پیش‌فرض `toggle` می‌زنند.
- **خروج تمیز:** `AudioManager.shutdown()` همه voiceها را متوقف و کش stream را آزاد می‌کند.

## ذخیره‌سازی تنظیمات

فایل: `user://settings.cfg` (ConfigFile، جدا از `user://campaign_progress.json`).

| بخش | کلیدها | پیش‌فرض |
| --- | --- | --- |
| audio | master, music, sfx, ui, mute_all | 0.8, 0.6, 0.8, 0.7, false |
| display | fullscreen, resolution, vsync | false, 1152×648, true |
| gameplay | show_tooltips, map_scroll_sensitivity | true, 1.0 |

- صدا بلافاصله اعمال می‌شود؛ Display با Apply؛ Gameplay بلافاصله.
- `reset_to_defaults(section)` فقط بخش مربوطه را اعمال می‌کند (مثلاً ریست صدا پنجره را جابه‌جا
  نمی‌کند) و سیگنال `settings_reset` می‌دهد.
- `setting_changed(section, key, value)` برای همگام‌سازی هر صفحه‌ای که باز باشد.
- در تست‌ها `save_path` به `user://settings_test.cfg` تغییر کرد و فایل واقعی دست نخورد.

## دارایی‌های صوتی

همه CC0 هستند و در `assets/audio/` با فایل `CREDITS.md` قرار دارند:

- **موسیقی:** `menu_theme.ogg` («The Field Of Dreams» از pauliuw)، `gameplay_theme.ogg`
  («Insistent: background loop» از yd) — هر دو با ffmpeg به -18 LUFS نرمال و به Ogg تبدیل شدند.
- **UI:** ۹ فایل از Kenney Interface Sounds (CC0).
- **SFX:** ۸ فایل از Kenney Impact Sounds و Music Jingles (CC0)، شامل جینگل برد/باخت.
- هیچ فایل سکوت یا placeholder جعلی استفاده نشد.

## تست‌ها

- **سوئیت اصلی (headless، 53/53 PASS):**
  - وجود و اتصال چهار باس و اعمال زنده/dB حجم‌ها.
  - ذخیره و بازخوانی همه کلیدهای audio/display/gameplay، ریست بخش audio، و `set_display`.
  - موسیقی: شروع، سوییچ، no-op برای ترک تکراری، توقف با fade، حداکثر یک ترک فعال.
  - UI: عدم stack شدن صدای تکراری، سرکوب hover بعد از صدای قوی، cooldown مستقل hover.
  - SFX: cooldown و جلوگیری از spam.
  - Tooltip: مخفی و بازیابی زنده.
  - منو: لود صحنه، دکمه Settings فعال، باز/بسته شدن پنل، سه تب، اسلایدر زنده + درصد + باس،
    Mute، Reset، Back و در نهایت Play → Campaign.
- **سوئیت صدای گیم‌پلی (headless، 8/8 PASS):** شروع موسیقی gameplay، سکوت هنگام idle،
  combat فقط با رویداد combat، capture فقط با capture، عدم تکرار combat در فریم capture،
  توقف موسیقی در صفحه نتیجه و پخش جینگل defeat.
- **سوئیت Display (پنجره واقعی، 4/4 PASS):** اعمال ۱۲۸۰×۷۲۰، windowed، fullscreen و بازگشت به
  ۱۱۵۲×۶۴۸.
- **بازبینی بصری:** تصویر PNG از منو و هر سه تب تنظیمات گرفته و بررسی شد (کدها/اسکرین‌شات‌های موقت
  بعداً حذف شدند).
- **اجرای واقعی:** خروجی stderr در اجرای پنجره‌ای خالی بود؛ هیچ خطای اسکریپت یا warning جدید در
  زمان اجرا دیده نشد.
- **حفظ پیشرفت:** هش فایل واقعی `campaign_progress.json` قبل و بعد از تست‌ها یکسان ماند
  (`26568BA0…8C68F`). هیچ تستی روی فایل پیشرفت یا `settings.cfg` واقعی ننوشت.

نکته فنی: در اجرای headless با خروج اجباری (`--quit-after`) ممکن است موتور درباره آزاد نشدن
پلی‌بک Ogg در درایور Dummy هشدار بدهد؛ این محدودیت خود موتور در هدلس است، نه خطای بازی. در
اجرای واقعی پنجره‌ای این هشدار دیده نشد و مسیر Exit هم صدا را قبل از خروج متوقف می‌کند.

## نتیجه

منوی اصلی، صفحه تنظیمات و سیستم صوتی کامل و قابل استفاده‌اند. تنظیمات در زمان اجرا اعمال
می‌شوند، بعد از ری‌استارت باقی می‌مانند، Reset هر بخش کار می‌کند و موسیقی/UI/SFX از یک مسیر
مرکزی با کنترل overlap و cooldown پخش می‌شوند. گیم‌پلی و فایل پیشرفت کمپین بدون تغییر ماندند.
