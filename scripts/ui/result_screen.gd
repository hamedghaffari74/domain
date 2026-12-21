extends ColorRect
## Victory/defeat overlay shared by every level. On victory the level
## controller calls show_victory() with the dictionary returned by
## CampaignManager.record_victory(); on defeat show_result(false, ...).
## Rewards shown here were already granted and saved by CampaignManager;
## this screen only displays them. Buttons are reported through signals.

signal retry_pressed
signal campaign_pressed

const TeamColors := preload("res://scripts/core/team_colors.gd")
const DifficultyPresets := preload("res://scripts/core/difficulty.gd")
const UiArt := preload("res://scripts/ui/ui_art.gd")
const GameIcon := preload("res://scripts/ui/game_icon.gd")

var _card: PanelContainer
var _title: Label
var _subtitle: Label
var _difficulty_label: Label
var _medal_holder: Control
var _medal: Control
var _medal_label: Label
var _reward_row: HBoxContainer
var _coin_label: Label
var _gem_label: Label
var _message: Label
var _retry_button: Button
var _campaign_button: Button
var _coins := 0
var _gems := 0

func _ready() -> void:
	hide()
	_build()

func _build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(440, 0)
	center.add_child(_card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_card.add_child(box)
	_title = _label(box, 46, Color.WHITE, 8)
	_subtitle = _label(box, 22, Color(1, 0.95, 0.85), 4)
	_difficulty_label = _label(box, 16, Color.WHITE, 3)
	_medal_holder = CenterContainer.new()
	box.add_child(_medal_holder)
	_medal = GameIcon.new()
	_medal.custom_minimum_size = Vector2(130, 130)
	_medal_holder.add_child(_medal)
	_medal_label = _label(box, 18, Color(1, 0.9, 0.55), 4)
	_reward_row = HBoxContainer.new()
	_reward_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_reward_row.add_theme_constant_override("separation", 22)
	box.add_child(_reward_row)
	_coin_label = _reward_item(GameIcon.Kind.COIN)
	_gem_label = _reward_item(GameIcon.Kind.GEM)
	_message = _label(box, 15, Color(0.92, 0.92, 0.95), 3)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	box.add_child(buttons)
	_retry_button = Button.new()
	_retry_button.custom_minimum_size = Vector2(170, 52)
	UiArt.style_button(_retry_button, Color(0.34, 0.38, 0.47))
	buttons.add_child(_retry_button)
	_campaign_button = Button.new()
	_campaign_button.custom_minimum_size = Vector2(170, 52)
	UiArt.style_button(_campaign_button, Color(0.3, 0.64, 0.3))
	buttons.add_child(_campaign_button)
	_retry_button.pressed.connect(_on_retry_button_pressed)
	_campaign_button.pressed.connect(_on_campaign_button_pressed)
	_campaign_button.set_meta(&"ui_sound", &"confirm")

func _label(parent: Control, font_size: int, color: Color, outline: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if outline > 0:
		label.add_theme_constant_override("outline_size", outline)
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	parent.add_child(label)
	return label

func _reward_item(kind: int) -> Label:
	var item := HBoxContainer.new()
	item.add_theme_constant_override("separation", 6)
	_reward_row.add_child(item)
	var icon := GameIcon.new()
	icon.custom_minimum_size = Vector2(34, 34)
	icon.setup(kind)
	item.add_child(icon)
	return _label(item, 24, Color(1, 0.95, 0.8), 4)

## Victory with medal and reward. result = CampaignManager.record_victory().
func show_victory(level_title: String, result: Dictionary, message: String) -> void:
	var d: int = DifficultyPresets.clamp_level(int(result.get("difficulty", 1)))
	var medal_name := DifficultyPresets.medal_for(d)
	_card.add_theme_stylebox_override("panel", UiArt.panel_style(Color(0.18, 0.13, 0.1, 0.97), UiArt.medal_color(d)))
	_title.text = Loc.t("VICTORY")
	_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
	_subtitle.text = Loc.t(level_title)
	_subtitle.show()
	_difficulty_label.text = Loc.t("%s difficulty" % DifficultyPresets.label_for(d))
	_difficulty_label.add_theme_color_override("font_color", UiArt.difficulty_color(d).lightened(0.3))
	_difficulty_label.show()
	_medal_holder.show()
	_medal.setup(GameIcon.Kind.MEDAL, d, true, true)
	_medal_label.show()
	if bool(result.get("medal_new", false)):
		_medal_label.text = Loc.t("%s medal earned!" % medal_name)
	else:
		_medal_label.text = Loc.t("%s medal (already earned)" % medal_name)
	_coins = int(result.get("coins", 0))
	_gems = int(result.get("gems", 0))
	_reward_row.visible = _coins > 0 or _gems > 0
	_coin_label.get_parent().visible = _coins > 0
	_gem_label.get_parent().visible = _gems > 0
	_coin_label.text = "+0"
	_gem_label.text = "+0"
	if bool(result.get("reward_already_claimed", false)):
		_medal_label.text += Loc.t("\nReward for this difficulty was already claimed.")
	_message.text = Loc.t(message)
	_retry_button.text = Loc.t("Replay")
	_campaign_button.text = Loc.t("Continue")
	_open(true)

## Ironwall Siege victory: bronze shield instead of a medal, plus the
## first-clear coins/gems granted by CampaignManager.record_ironwall_victory().
func show_ironwall_victory(level_title: String, result: Dictionary, message: String) -> void:
	var d: int = DifficultyPresets.clamp_level(int(result.get("difficulty", 1)))
	_card.add_theme_stylebox_override("panel", UiArt.panel_style(Color(0.15, 0.14, 0.12, 0.97), Color(0.86, 0.66, 0.34)))
	_title.text = Loc.t("VICTORY")
	_title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.45))
	_subtitle.text = Loc.t(level_title)
	_subtitle.show()
	_difficulty_label.text = Loc.t("%s difficulty" % DifficultyPresets.label_for(d))
	_difficulty_label.add_theme_color_override("font_color", UiArt.difficulty_color(d).lightened(0.3))
	_difficulty_label.show()
	_medal_holder.show()
	_medal.setup(GameIcon.Kind.IRONWALL, d, true, true)
	_medal_label.show()
	if bool(result.get("first_clear", false)):
		_medal_label.text = Loc.t("Ironwall Citadel secured!")
	else:
		_medal_label.text = Loc.t("Ironwall stage cleared again")
	_coins = int(result.get("coins", 0))
	_gems = int(result.get("gems", 0))
	_reward_row.visible = _coins > 0 or _gems > 0
	_coin_label.get_parent().visible = _coins > 0
	_gem_label.get_parent().visible = _gems > 0
	_coin_label.text = "+0"
	_gem_label.text = "+0"
	if bool(result.get("reward_already_claimed", false)):
		_medal_label.text += Loc.t("\nReward for this difficulty was already claimed.")
	_message.text = Loc.t(message)
	_retry_button.text = Loc.t("Replay")
	_campaign_button.text = Loc.t("Ironwall Siege")
	_open(true)

## Ironwall Siege defeat: no rewards are paid, but the run is over.
func show_ironwall_defeat(message: String) -> void:
	_coins = 0
	_gems = 0
	_title.text = Loc.t("DEFEAT")
	_title.add_theme_color_override("font_color", Color(0.95, 0.48, 0.4))
	_card.add_theme_stylebox_override("panel", UiArt.panel_style(Color(0.1, 0.1, 0.13, 0.97), Color(0.46, 0.48, 0.54)))
	_subtitle.hide()
	_difficulty_label.hide()
	_medal_holder.hide()
	_medal_label.hide()
	_reward_row.hide()
	_message.text = Loc.t(message + "\nNo reward this time. Rebuild and try again!")
	_retry_button.text = Loc.t("Retry")
	_retry_button.visible = true
	_campaign_button.text = Loc.t("Ironwall Siege")
	_open(false)

## Crown Hunt result: no medals or coin/gem rewards, just the objective outcome.
func show_crown_result(victory: bool, title: String, message: String) -> void:
	_coins = 0
	_gems = 0
	if victory:
		_title.text = Loc.t("CROWN CLAIMED")
		_title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.32))
		_card.add_theme_stylebox_override("panel", UiArt.panel_style(Color(0.18, 0.13, 0.1, 0.97), Color(1.0, 0.8, 0.3)))
		if not title.is_empty():
			_subtitle.text = Loc.t(title)
			_subtitle.show()
		else:
			_subtitle.hide()
	else:
		_title.text = Loc.t("DEFEAT")
		_title.add_theme_color_override("font_color", TeamColors.ENEMY.lightened(0.35))
		_card.add_theme_stylebox_override("panel", UiArt.panel_style(Color(0.08, 0.1, 0.16, 0.97), TeamColors.ENEMY))
		_subtitle.hide()
	_difficulty_label.hide()
	_medal_holder.hide()
	_medal_label.hide()
	_reward_row.hide()
	_message.text = Loc.t(message)
	_retry_button.text = Loc.t("Replay")
	_campaign_button.text = Loc.t("Crown Hunt")
	_open(false)

## Online 1v1 result: custom title/subtitle/message, no medals or rewards.
## Rematch is host-only (guest sees only Main Menu and waits for host).
func show_online_result(title_text: String, subtitle_text: String, message: String, accent: Color, allow_rematch: bool) -> void:
	_coins = 0
	_gems = 0
	_title.text = Loc.t(title_text)
	_title.add_theme_color_override("font_color", accent)
	_card.add_theme_stylebox_override("panel", UiArt.panel_style(Color(0.12, 0.11, 0.1, 0.97), accent))
	if subtitle_text.is_empty():
		_subtitle.hide()
	else:
		_subtitle.text = Loc.t(subtitle_text)
		_subtitle.show()
	_difficulty_label.hide()
	_medal_holder.hide()
	_medal_label.hide()
	_reward_row.hide()
	_message.text = Loc.t(message)
	_retry_button.text = Loc.t("Rematch")
	_retry_button.visible = allow_rematch
	_campaign_button.text = Loc.t("Main Menu")
	_open(false)

## Defeat (and the plain legacy result without medal details).
func show_result(victory: bool, message: String) -> void:
	_retry_button.visible = true
	_coins = 0
	_gems = 0
	if victory:
		_title.text = Loc.t("VICTORY")
		_title.add_theme_color_override("font_color", TeamColors.player_primary.lightened(0.3))
		_card.add_theme_stylebox_override("panel", UiArt.panel_style(Color(0.18, 0.13, 0.1, 0.97), Color(1, 0.8, 0.3)))
	else:
		_title.text = Loc.t("DEFEAT")
		_title.add_theme_color_override("font_color", TeamColors.ENEMY.lightened(0.35))
		_card.add_theme_stylebox_override("panel", UiArt.panel_style(Color(0.08, 0.1, 0.16, 0.97), TeamColors.ENEMY))
	_subtitle.hide()
	_difficulty_label.hide()
	_medal_holder.hide()
	_medal_label.hide()
	_reward_row.hide()
	_message.text = Loc.t(message if victory else message + "\nNo medal or reward this time. Try again!")
	_retry_button.text = Loc.t("Retry")
	_campaign_button.text = Loc.t("Return to Campaign")
	_open(false)

func _open(play_medal: bool) -> void:
	modulate.a = 0.0
	_card.scale = Vector2(0.85, 0.85)
	if play_medal:
		_medal.scale = Vector2.ZERO
	show()
	await get_tree().process_frame
	_card.pivot_offset = _card.size * 0.5
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "modulate:a", 1.0, 0.25)
	tween.tween_property(_card, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if not play_medal:
		return
	_medal.pivot_offset = _medal.size * 0.5
	var pop := create_tween()
	pop.tween_interval(0.3)
	pop.tween_property(_medal, "scale", Vector2(1.25, 1.25), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(_medal, "scale", Vector2.ONE, 0.15)
	if _coins > 0:
		pop.tween_method(func(v: float) -> void: _coin_label.text = "+%d" % int(v), 0.0, float(_coins), 0.7)
	if _gems > 0:
		pop.tween_method(func(v: float) -> void: _gem_label.text = "+%d" % int(v), 0.0, float(_gems), 0.35)

func _on_retry_button_pressed() -> void:
	retry_pressed.emit()

func _on_campaign_button_pressed() -> void:
	campaign_pressed.emit()
