extends Control
## Riverbend village screen.
##
## Layout: a compact two-row HUD (back, title, coins, hourly income, building
## count, free plots) over the top-down SettlementView, plus the parchment
## build/info/land panel and a toast line. Everything is code-built so the
## scene file stays tiny and the screen scales with the window.
##
## Entry comes from the campaign map (village marker or "Village" button) and
## from here the player returns to the world map. The screen owns no economy:
## all state changes go through SettlementManager, which saves through the
## shared campaign file.

## Emitted instead of changing scenes when the village was opened embedded
## over the campaign map (instant return, no map reload/rebake).
signal closed

const Config := preload("res://scripts/settlement/settlement_config.gd")
const SettlementView := preload("res://scripts/settlement/settlement_view.gd")
const PlotPanel := preload("res://scripts/settlement/plot_panel.gd")
const OfflineRewardPopup := preload("res://scripts/settlement/offline_reward_popup.gd")
const UiArt := preload("res://scripts/ui/ui_art.gd")
const GameIcon := preload("res://scripts/ui/game_icon.gd")

const BAR_HEIGHT := 96.0
const CAMPAIGN_SCENE := "res://scenes/menus/campaign_select.tscn"
const BAR_BG := Color(0.98, 0.92, 0.76, 0.97)
const BAR_BORDER := Color(0.45, 0.3, 0.16)
const TEXT_DARK := Color(0.3, 0.2, 0.1)
const TEXT_MUTED := Color(0.52, 0.4, 0.27)
const PILL_BG := Color(0.36, 0.24, 0.14, 0.92)
const PILL_BORDER := Color(0.25, 0.16, 0.08)
const CREAM := Color(0.98, 0.92, 0.78)

var _view: SettlementView
var _panel: PlotPanel
var _bar: PanelContainer
var _coin_label: Label
var _income_label: Label
var _buildings_label: Label
var _plots_label: Label
var _toast: Label
var _toast_tween: Tween
var _fade: ColorRect
var _leaving := false
## True when owned by campaign_select as an embedded overlay (see
## set_embedded()); false when launched as a standalone scene.
var embedded := false

func set_embedded(enabled: bool) -> void:
	embedded = enabled

## Re-enters a cached embedded village without rebuilding its widgets/artwork.
func resume_embedded() -> void:
	_leaving = false
	visible = true
	_update_hud()
	_view.refresh()
	if _panel != null and _panel.is_open():
		_panel.close_panel()
	_play_enter_transition()
	_maybe_show_offline_reward.call_deferred()

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_view.setup(SettlementManager.get_active_village_id())
	_connect_signals()
	_update_hud()
	AudioManager.play_music(&"menu")
	_play_enter_transition()
	_maybe_show_offline_reward.call_deferred()

func _build() -> void:
	var background := ColorRect.new()
	background.color = Color(0.3, 0.48, 0.24)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	_view = SettlementView.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.top_inset = BAR_HEIGHT + 4.0
	add_child(_view)
	_build_bar()
	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_toast.offset_top = -72.0
	_toast.offset_bottom = -36.0
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 19)
	_toast.add_theme_color_override("font_color", Color.WHITE)
	_toast.add_theme_constant_override("outline_size", 7)
	_toast.add_theme_color_override("font_outline_color", Color(0.25, 0.15, 0.08, 0.9))
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.modulate.a = 0.0
	add_child(_toast)
	_panel = PlotPanel.new()
	add_child(_panel)
	_fade = ColorRect.new()
	_fade.color = Color(0.03, 0.06, 0.03, 1.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

func _build_bar() -> void:
	_bar = PanelContainer.new()
	var box := UiArt.panel_style(BAR_BG, BAR_BORDER, 0, 0)
	box.border_width_bottom = 4
	box.set_content_margin_all(8)
	box.content_margin_left = 14
	box.content_margin_right = 14
	_bar.add_theme_stylebox_override("panel", box)
	_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_bar.custom_minimum_size = Vector2(0, BAR_HEIGHT)
	add_child(_bar)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	_bar.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	column.add_child(top)
	var back := Button.new()
	back.text = Loc.t("< World Map")
	back.focus_mode = Control.FOCUS_NONE
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiArt.style_button(back, Color(0.8, 0.3, 0.24), 16)
	back.set_meta(&"ui_sound", &"back")
	back.pressed.connect(_leave)
	top.add_child(back)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", -2)
	top.add_child(titles)
	var title := Label.new()
	title.text = Loc.t(SettlementManager.get_village_name())
	title.add_theme_font_size_override("font_size", 25)
	title.add_theme_color_override("font_color", TEXT_DARK)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	titles.add_child(title)
	var tagline := Label.new()
	tagline.text = Loc.t(str(Config.village(SettlementManager.get_active_village_id()).get("tagline", "")))
	tagline.add_theme_font_size_override("font_size", 12)
	tagline.add_theme_color_override("font_color", TEXT_MUTED)
	tagline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	titles.add_child(tagline)
	var coin_pill := PanelContainer.new()
	var coin_box := UiArt.panel_style(PILL_BG, PILL_BORDER, 16, 2)
	coin_box.shadow_size = 0
	coin_box.content_margin_left = 10
	coin_box.content_margin_right = 14
	coin_box.content_margin_top = 4
	coin_box.content_margin_bottom = 4
	coin_pill.add_theme_stylebox_override("panel", coin_box)
	coin_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(coin_pill)
	var coin_row := HBoxContainer.new()
	coin_row.add_theme_constant_override("separation", 6)
	coin_pill.add_child(coin_row)
	var coin_icon := GameIcon.new()
	coin_icon.custom_minimum_size = Vector2(26, 26)
	coin_row.add_child(coin_icon)
	coin_icon.setup(GameIcon.Kind.COIN, 0, true, true)
	_coin_label = Label.new()
	_coin_label.add_theme_font_size_override("font_size", 19)
	_coin_label.add_theme_color_override("font_color", Color.WHITE)
	_coin_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coin_row.add_child(_coin_label)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 8)
	column.add_child(stats)
	_income_label = _stat_pill(stats, "")
	_buildings_label = _stat_pill(stats, "")
	_plots_label = _stat_pill(stats, "")

func _stat_pill(parent: Control, text: String) -> Label:
	var pill := PanelContainer.new()
	var box := UiArt.panel_style(Color(0.9, 0.82, 0.64, 0.85), Color(0.65, 0.5, 0.3), 12, 1)
	box.shadow_size = 0
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	pill.add_theme_stylebox_override("panel", box)
	parent.add_child(pill)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", TEXT_DARK)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pill.add_child(label)
	return label

func _connect_signals() -> void:
	_view.plot_clicked.connect(_on_plot_clicked)
	_view.future_clicked.connect(_on_future_clicked)
	_panel.build_requested.connect(_on_build_requested)
	_panel.upgrade_requested.connect(_on_upgrade_requested)
	_panel.unlock_requested.connect(_on_unlock_requested)
	CampaignManager.wallet_changed.connect(_on_wallet_changed)
	SettlementManager.settlement_changed.connect(_on_settlement_changed)
	resized.connect(_on_resized)

func _on_resized() -> void:
	_view.top_inset = BAR_HEIGHT + 4.0
	_view.pivot_offset = _view.size * 0.5

func _update_hud() -> void:
	if _coin_label == null:
		return
	var village_id := SettlementManager.get_active_village_id()
	_coin_label.text = str(CampaignManager.get_coins())
	_income_label.text = Loc.t("Income +%d/h" % SettlementManager.get_hourly_income(village_id))
	_buildings_label.text = Loc.t("Buildings %d" % SettlementManager.get_building_count(village_id))
	_plots_label.text = Loc.t("Free plots %d/%d" % [SettlementManager.get_free_plot_count(village_id), SettlementManager.get_plot_count(village_id)])

func _on_wallet_changed(_coins: int, _gems: int) -> void:
	if _coin_label != null:
		_coin_label.text = str(CampaignManager.get_coins())

func _on_settlement_changed() -> void:
	_update_hud()
	_view.refresh()
	if _panel != null and _panel.is_open():
		_panel.refresh()

# --- Plot actions ----------------------------------------------------------

func _on_plot_clicked(plot_id: int) -> void:
	var data := SettlementManager.get_plot(plot_id)
	if data.is_empty():
		return
	AudioManager.play_ui(&"open")
	if not bool(data.get("unlocked", false)):
		_panel.open_unlock(plot_id, SettlementManager.get_active_village_id())
	elif str(data.get("building", "")).is_empty():
		_panel.open_build(plot_id, SettlementManager.get_active_village_id())
	else:
		_panel.open_info(plot_id, SettlementManager.get_active_village_id())

func _on_build_requested(plot_id: int, building_id: String) -> void:
	var village_id := SettlementManager.get_active_village_id()
	var plot := SettlementManager.get_plot(plot_id, village_id)
	if SettlementManager.build(plot_id, building_id, village_id):
		AudioManager.play_sfx(&"city_formed")
		_panel.close_panel()
		_show_toast("%s built in %s!" % [Config.building_name(building_id), str(plot.get("name", "the village"))])
	else:
		AudioManager.play_ui(&"error")
		_show_toast("Not enough coins for %s" % Config.building_name(building_id))

func _on_upgrade_requested(plot_id: int) -> void:
	var village_id := SettlementManager.get_active_village_id()
	var plot := SettlementManager.get_plot(plot_id, village_id)
	var building_id := str(plot.get("building", ""))
	var level := int(plot.get("level", 1))
	if SettlementManager.upgrade(plot_id, village_id):
		AudioManager.play_sfx(&"city_formed")
		_panel.refresh()
		_show_toast("%s upgraded to level %d!" % [Config.building_name(building_id), level + 1])
	else:
		AudioManager.play_ui(&"error")
		_show_toast("Not enough coins to upgrade")

func _on_unlock_requested(plot_id: int) -> void:
	var village_id := SettlementManager.get_active_village_id()
	var plot := SettlementManager.get_plot(plot_id, village_id)
	if SettlementManager.buy_plot(plot_id, village_id):
		AudioManager.play_sfx(&"capture")
		_panel.close_panel()
		_show_toast("%s unlocked for %d coins!" % [str(plot.get("name", "Plot")), int(plot.get("cost", 0))])
	else:
		AudioManager.play_ui(&"error")
		_show_toast("Not enough coins to unlock this plot")

func _on_future_clicked() -> void:
	AudioManager.play_ui(&"select")
	_show_toast(Config.future_village_text())

func _show_toast(text: String) -> void:
	_toast.text = Loc.t(text)
	if _toast_tween != null:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.8)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)

# --- Transitions and offline reward ---------------------------------------

func _play_enter_transition() -> void:
	_view.pivot_offset = _view.size * 0.5
	_view.scale = Vector2(1.1, 1.1)
	_view.modulate.a = 0.0
	_fade.modulate.a = 1.0
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_view, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_view, "modulate:a", 1.0, 0.3)
	tween.tween_property(_fade, "modulate:a", 0.0, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	SettlementManager.note_exit()
	AudioManager.play_ui(&"back")
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_fade, "modulate:a", 1.0, 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_property(_view, "scale", Vector2(1.05, 1.05), 0.26)
	tween.chain().tween_callback(_change_to_campaign)

func _change_to_campaign() -> void:
	if embedded:
		closed.emit()
	else:
		get_tree().change_scene_to_file(CAMPAIGN_SCENE)

func _maybe_show_offline_reward() -> void:
	if not SettlementManager.has_pending_reward():
		return
	if SettlementManager.was_reward_prompted():
		return
	SettlementManager.mark_reward_prompted()
	var popup := OfflineRewardPopup.new()
	add_child(popup)
	popup.collected.connect(_on_reward_collected)

func _on_reward_collected(amount: int) -> void:
	_show_toast("Collected %d coins from the village" % amount)
	_update_hud()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _panel != null and _panel.is_open():
			_panel.close_panel()
		else:
			_leave()
