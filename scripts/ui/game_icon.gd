extends Control
## One vector icon as a Control, for use inside containers. The drawing
## itself lives in ui_art.gd so the campaign map can paint the same icons
## directly on its own canvas.

const UiArt := preload("res://scripts/ui/ui_art.gd")

enum Kind { MEDAL, COIN, GEM, DIFFICULTY, LOCK, CHECK, CROWN, IRONWALL }

## One of Kind (stored as int so callers can pass Kind values directly).
@export_enum("Medal", "Coin", "Gem", "Difficulty", "Lock", "Check", "Crown", "Ironwall") var kind: int = Kind.MEDAL
## Medal tier / difficulty: 0 Easy-Bronze, 1 Normal-Silver, 2 Hard-Gold.
@export_range(0, 2) var tier: int = 0
## false draws a grey silhouette (unearned medal, unavailable badge).
@export var earned: bool = true
## Glow and sparkle animation.
@export var animated: bool = false

const REDRAW_INTERVAL := 1.0 / 20.0
var _time := 0.0
var _redraw_accum := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	set_process(animated)

func setup(new_kind: int, new_tier: int = 0, is_earned: bool = true, is_animated: bool = false) -> void:
	kind = new_kind
	tier = new_tier
	earned = is_earned
	animated = is_animated
	set_process(animated)
	queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_redraw_accum += delta
	if _redraw_accum >= REDRAW_INTERVAL:
		_redraw_accum = 0.0
		queue_redraw()

func _draw() -> void:
	var r: float = minf(size.x, size.y) * 0.5
	var c: Vector2 = size * 0.5
	var t: float = (_time + 0.01) if animated else 0.0
	match kind:
		Kind.MEDAL:
			UiArt.draw_medal(self, c + Vector2(0, -r * 0.22), r * 0.6, tier, earned, t, true)
		Kind.COIN:
			UiArt.draw_coin(self, c, r * 0.85)
		Kind.GEM:
			UiArt.draw_gem(self, c, r * 0.85)
		Kind.DIFFICULTY:
			UiArt.draw_difficulty_badge(self, c, r * 0.9, tier, earned)
		Kind.LOCK:
			UiArt.draw_lock(self, c, r * 0.8)
		Kind.CHECK:
			UiArt.draw_check(self, c, r * 0.85)
		Kind.CROWN:
			UiArt.draw_crown(self, c, r * 0.9, UiArt.COIN_COLOR, earned)
		Kind.IRONWALL:
			UiArt.draw_ironwall_shield(self, c, r * 0.9, Color(0.86, 0.66, 0.34), earned)
