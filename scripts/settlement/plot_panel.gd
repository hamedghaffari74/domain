extends Control
## Parchment overlay used by the settlement screen for three jobs:
##   * build menu for an empty, owned plot (all five buildings, prices, income)
##   * building info / upgrade view for a finished plot
##   * one-time land purchase view for a locked plot
##
## The panel only emits intent (build_requested / upgrade_requested /
## unlock_requested); SettlementManager performs and validates every action.
## It rebuilds its body after each open/refresh, so prices, affordability and
## the new level are always read fresh from the manager.

signal closed
signal build_requested(plot_id: int, building_id: String)
signal upgrade_requested(plot_id: int)
signal unlock_requested(plot_id: int)

const Config := preload("res://scripts/settlement/settlement_config.gd")
const UiArt := preload("res://scripts/ui/ui_art.gd")
const GameIcon := preload("res://scripts/ui/game_icon.gd")

const CARD_BG := Color(1.0, 0.95, 0.84)
const CARD_BORDER := Color(0.45, 0.3, 0.16)
const TEXT_DARK := Color(0.3, 0.2, 0.1)
const TEXT_MUTED := Color(0.52, 0.4, 0.27)
const ROW_BG := Color(0.93, 0.86, 0.7)
const GREEN := Color(0.32, 0.62, 0.28)
const GOLD := Color(0.9, 0.6, 0.16)
const RED := Color(0.72, 0.24, 0.18)

enum Mode { BUILD, INFO, UNLOCK }

var _mode := Mode.BUILD
var _plot_id := -1
var _village_id := ""
var _dim: ColorRect
var _card: PanelContainer
var _center: CenterContainer
var _title: Label
var _subtitle: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _tween: Tween
var _last_scroll_msec: int = -10000

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_shell()

func is_open() -> bool:
	return visible

func _build_shell() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.08, 0.1, 0.05, 0.55)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.gui_input.connect(_on_dim_input)
	add_child(_dim)
	_center = CenterContainer.new()
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)
	_card = PanelContainer.new()
	var box := UiArt.panel_style(CARD_BG, CARD_BORDER, 22, 4)
	box.set_content_margin_all(18)
	_card.add_theme_stylebox_override("panel", box)
	_card.resized.connect(_on_card_resized)
	_center.add_child(_card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_card.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	head.add_child(titles)
	_subtitle = _label(titles, 14, Color(0.6, 0.4, 0.2))
	_title = _label(titles, 27, TEXT_DARK)
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(48, 42)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiArt.style_button(close, Color(0.8, 0.3, 0.24), 18)
	close.set_meta(&"ui_sound", &"")
	close.pressed.connect(close_panel)
	head.add_child(close)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_scroll.get_v_scroll_bar().value_changed.connect(_on_scroll_value_changed)
	column.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.mouse_filter = Control.MOUSE_FILTER_PASS
	_body.add_theme_constant_override("separation", 8)
	_body.minimum_size_changed.connect(_fit_scroll_height)
	_scroll.add_child(_body)

func _label(parent: Control, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _icon(parent: Control, size: float) -> Control:
	var icon := GameIcon.new()
	icon.custom_minimum_size = Vector2(size, size)
	parent.add_child(icon)
	icon.setup(GameIcon.Kind.COIN, 0, true, false)
	return icon

func _open(mode: int, plot_id: int, village_id: String) -> void:
	_mode = mode
	_plot_id = plot_id
	_village_id = village_id
	var plot := SettlementManager.get_plot(plot_id, village_id)
	if plot.is_empty():
		return
	var viewport_width := get_viewport_rect().size.x
	_card.custom_minimum_size = Vector2(clampf(viewport_width - 48.0, 290.0, 640.0), 0)
	match _mode:
		Mode.BUILD:
			_title.text = Loc.t("Build in %s" % str(plot.get("name", "the village")))
			_subtitle.text = Loc.t("CHOOSE A BUILDING")
		Mode.INFO:
			var building_id := str(plot.get("building", ""))
			_title.text = Loc.t(Config.building_name(building_id))
			_subtitle.text = Loc.t("%s  ·  LEVEL %d OF %d" % [str(plot.get("name", "Plot")), int(plot.get("level", 1)), Config.MAX_LEVEL])
		Mode.UNLOCK:
			_title.text = Loc.t("Unlock %s" % str(plot.get("name", "this plot")))
			_subtitle.text = Loc.t("EXPAND THE VILLAGE")
	_fill_body(plot)
	_scroll.scroll_vertical = 0
	_last_scroll_msec = -10000
	UiArt.allow_touch_scroll(_body)
	_fit_scroll_height.call_deferred()
	visible = true
	_animate(true)

func open_build(plot_id: int, village_id: String) -> void:
	_open(Mode.BUILD, plot_id, village_id)

func open_info(plot_id: int, village_id: String) -> void:
	_open(Mode.INFO, plot_id, village_id)

func open_unlock(plot_id: int, village_id: String) -> void:
	_open(Mode.UNLOCK, plot_id, village_id)

## Rebuilds the current body without replaying the opening animation.
func refresh() -> void:
	if not visible or _plot_id < 0:
		return
	var plot := SettlementManager.get_plot(_plot_id, _village_id)
	if plot.is_empty():
		close_panel()
		return
	_fill_body(plot)
	UiArt.allow_touch_scroll(_body)
	_fit_scroll_height.call_deferred()

func _fit_scroll_height() -> void:
	if not visible or _scroll == null or _body == null:
		return
	var vp: Vector2 = get_viewport_rect().size
	var content_h: float = _body.get_combined_minimum_size().y
	var max_h: float = maxf(140.0, vp.y - 210.0)
	_scroll.custom_minimum_size = Vector2(0.0, clampf(content_h, 0.0, max_h))

func _on_scroll_value_changed(_value: float) -> void:
	_last_scroll_msec = Time.get_ticks_msec()

func _was_recently_scrolled() -> bool:
	return Time.get_ticks_msec() - _last_scroll_msec < 220

func close_panel() -> void:
	if not visible:
		return
	AudioManager.play_ui(&"close")
	_animate(false)

# --- Body construction -----------------------------------------------------

func _clear_body() -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()

func _fill_body(plot: Dictionary) -> void:
	_clear_body()
	match _mode:
		Mode.BUILD:
			_fill_build(plot)
		Mode.INFO:
			_fill_info(plot)
		Mode.UNLOCK:
			_fill_unlock(plot)

func _fill_build(plot: Dictionary) -> void:
	var hint := _label(_body, 14, TEXT_MUTED)
	hint.text = Loc.t("Every building earns coins while you are away. Upgrades stay on this plot forever.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for building_id in Config.BUILDING_ORDER:
		_body.add_child(_building_row(building_id))

func _building_row(building_id: String) -> PanelContainer:
	var row := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = ROW_BG
	box.border_color = Color(0.72, 0.6, 0.4)
	box.set_border_width_all(2)
	box.set_corner_radius_all(12)
	box.set_content_margin_all(10)
	row.add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	row.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	column.add_child(top)
	var name_label := _label(top, 19, TEXT_DARK)
	name_label.text = Loc.t(Config.building_name(building_id))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var income := _label(top, 15, GREEN)
	income.text = Loc.t("+%d/h" % Config.income_at(building_id, Config.MIN_LEVEL))
	income.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	column.add_child(bottom)
	var blurb := _label(bottom, 13, TEXT_MUTED)
	blurb.text = Loc.t(Config.building_blurb(building_id))
	blurb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var cost := Config.build_cost(building_id)
	var coins_row := HBoxContainer.new()
	coins_row.add_theme_constant_override("separation", 4)
	coins_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(coins_row)
	_icon(coins_row, 20)
	var price := _label(coins_row, 15, TEXT_DARK if CampaignManager.get_coins() >= cost else RED)
	price.text = str(cost)
	price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var build_button := Button.new()
	build_button.text = Loc.t("Build")
	build_button.focus_mode = Control.FOCUS_NONE
	build_button.custom_minimum_size = Vector2(88, 38)
	build_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	build_button.disabled = CampaignManager.get_coins() < cost
	UiArt.style_button(build_button, GREEN if not build_button.disabled else Color(0.5, 0.5, 0.5), 15)
	build_button.set_meta(&"ui_sound", &"")
	build_button.pressed.connect(_on_build_pressed.bind(building_id))
	bottom.add_child(build_button)
	return row

func _fill_info(plot: Dictionary) -> void:
	var building_id := str(plot.get("building", ""))
	var level := int(plot.get("level", 1))
	var info := Config.building(building_id)
	var level_row := HBoxContainer.new()
	level_row.alignment = BoxContainer.ALIGNMENT_CENTER
	level_row.add_theme_constant_override("separation", 8)
	_body.add_child(level_row)
	for i in Config.MAX_LEVEL:
		var pip := PanelContainer.new()
		var pip_box := StyleBoxFlat.new()
		var reached := i < level
		pip_box.bg_color = GREEN if reached else Color(0.82, 0.78, 0.68)
		pip_box.border_color = GREEN.darkened(0.25) if reached else Color(0.62, 0.57, 0.48)
		pip_box.set_border_width_all(2)
		pip_box.set_corner_radius_all(10)
		pip_box.content_margin_left = 18
		pip_box.content_margin_right = 18
		pip_box.content_margin_top = 4
		pip_box.content_margin_bottom = 4
		pip.add_theme_stylebox_override("panel", pip_box)
		level_row.add_child(pip)
		var pip_label := _label(pip, 15, Color.WHITE if reached else TEXT_MUTED)
		pip_label.text = Loc.t("Level %d" % (i + 1))
	var earning := HBoxContainer.new()
	earning.alignment = BoxContainer.ALIGNMENT_CENTER
	earning.add_theme_constant_override("separation", 6)
	_body.add_child(earning)
	_icon(earning, 24)
	var current := _label(earning, 19, GREEN)
	current.text = Loc.t("+%d coins per hour" % Config.income_at(building_id, level))
	current.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var blurb := _label(_body, 14, TEXT_MUTED)
	blurb.text = Loc.t(str(info.get("blurb", "")))
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if level < Config.MAX_LEVEL:
		var next_income := Config.income_at(building_id, level + 1)
		var preview := _label(_body, 15, TEXT_DARK)
		preview.text = Loc.t("Upgrade to level %d: +%d coins per hour" % [level + 1, next_income])
		preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var cost := Config.upgrade_cost(building_id, level)
		var afford := CampaignManager.get_coins() >= cost
		var cost_row := HBoxContainer.new()
		cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
		cost_row.add_theme_constant_override("separation", 6)
		_body.add_child(cost_row)
		var cost_label := _label(cost_row, 16, TEXT_DARK if afford else RED)
		cost_label.text = Loc.t("Upgrade cost:")
		cost_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_icon(cost_row, 22)
		var price := _label(cost_row, 18, TEXT_DARK if afford else RED)
		price.text = str(cost)
		price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var upgrade := Button.new()
		upgrade.text = Loc.t("Upgrade")
		upgrade.focus_mode = Control.FOCUS_NONE
		upgrade.custom_minimum_size = Vector2(220, 54)
		upgrade.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		upgrade.disabled = not afford
		UiArt.style_button(upgrade, GOLD if not upgrade.disabled else Color(0.5, 0.5, 0.5), 20)
		upgrade.set_meta(&"ui_sound", &"")
		upgrade.pressed.connect(_on_upgrade_pressed)
		_body.add_child(upgrade)
	else:
		var max_label := _label(_body, 18, GREEN)
		max_label.text = Loc.t("Maximum level reached")
		max_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var done := Button.new()
		done.text = Loc.t("Fully upgraded")
		done.focus_mode = Control.FOCUS_NONE
		done.custom_minimum_size = Vector2(220, 48)
		done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		done.disabled = true
		UiArt.style_button(done, GREEN, 18)
		_body.add_child(done)

func _fill_unlock(plot: Dictionary) -> void:
	var cost := int(plot.get("cost", 0))
	var description := _label(_body, 15, TEXT_DARK)
	description.text = Loc.t("Buy this land once and it is yours forever. Build any of the five buildings on it, then upgrade them up to level %d." % Config.MAX_LEVEL)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var stats := _label(_body, 14, TEXT_MUTED)
	stats.text = Loc.t("You own %d of %d plots in %s." % [
		SettlementManager.get_unlocked_plot_count(_village_id),
		SettlementManager.get_plot_count(_village_id),
		SettlementManager.get_village_name(_village_id),
	])
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	_body.add_child(row)
	var price_label := _label(row, 26, TEXT_DARK)
	price_label.text = Loc.t("Price:")
	price_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon(row, 32)
	var price := _label(row, 30, TEXT_DARK if CampaignManager.get_coins() >= cost else RED)
	price.text = str(cost)
	price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var afford := CampaignManager.get_coins() >= cost
	var unlock := Button.new()
	unlock.text = Loc.t("Unlock land" if afford else "Not enough coins")
	unlock.focus_mode = Control.FOCUS_NONE
	unlock.custom_minimum_size = Vector2(260, 56)
	unlock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	unlock.disabled = not afford
	UiArt.style_button(unlock, GREEN if afford else Color(0.5, 0.5, 0.5), 20)
	unlock.set_meta(&"ui_sound", &"")
	unlock.pressed.connect(_on_unlock_pressed)
	_body.add_child(unlock)

# --- Actions ---------------------------------------------------------------

func _on_build_pressed(building_id: String) -> void:
	if _was_recently_scrolled():
		return
	build_requested.emit(_plot_id, building_id)

func _on_upgrade_pressed() -> void:
	if _was_recently_scrolled():
		return
	upgrade_requested.emit(_plot_id)

func _on_unlock_pressed() -> void:
	if _was_recently_scrolled():
		return
	unlock_requested.emit(_plot_id)

func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		close_panel()

func _on_card_resized() -> void:
	_card.pivot_offset = _card.size * 0.5

func _animate(opening: bool) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	if opening:
		_dim.modulate.a = 0.0
		_card.modulate.a = 0.0
		_card.scale = Vector2(0.86, 0.86)
		_tween.tween_property(_dim, "modulate:a", 1.0, 0.2)
		_tween.tween_property(_card, "modulate:a", 1.0, 0.18)
		_tween.tween_property(_card, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_tween.tween_property(_dim, "modulate:a", 0.0, 0.16)
		_tween.tween_property(_card, "modulate:a", 0.0, 0.16)
		_tween.tween_property(_card, "scale", Vector2(0.88, 0.88), 0.16)
		_tween.chain().tween_callback(_finish_close)

func _finish_close() -> void:
	visible = false
	closed.emit()
