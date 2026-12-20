class_name LevelData
extends Resource
## Static definition for a single campaign level entry.
##
## CampaignManager builds one LevelData per resources/levels/level_NN.tres and
## copies the layout's name, description and reward overrides into it, so
## menu scenes read this data and build their UI dynamically; no menu script
## changes when a level is added.

## Stable level id (the NN in level_NN.tres). Progress is saved by this id.
@export var id: int = 0
## "Level N".
@export var display_name: String = "Level"
## Level name from the layout (e.g. "Twin Fords"); empty when not set.
@export var title: String = ""
## Short description from the layout; may be empty.
@export var description: String = ""
## res:// path to the gameplay scene. Empty for placeholder levels that do
## not have gameplay content yet (shown as "coming soon").
@export var scene_path: String = ""
## res:// path to the LevelLayout resource. Empty for placeholders.
@export var layout_path: String = ""
## Optional reward overrides [Easy, Normal, Hard] copied from the layout.
## Values <= 0 (or missing) use the central RewardConfig.
@export var reward_coins: PackedInt32Array = PackedInt32Array()
@export var reward_gems: PackedInt32Array = PackedInt32Array()
## Crown Hunt mode: capture and hold the Crown Tower for crown_hold_seconds.
@export var is_crown_hunt: bool = false
@export var crown_hold_seconds: float = 0.0
## Ironwall Siege mode: break layered walls and hold the enemy Citadel.
@export var is_ironwall_siege: bool = false
@export var citadel_hold_seconds: float = 0.0

func is_playable() -> bool:
	return not scene_path.is_empty()

## "Twin Fords" when the layout has a name, otherwise "Level N".
func get_title() -> String:
	return title if not title.is_empty() else display_name
