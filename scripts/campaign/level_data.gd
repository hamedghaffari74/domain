class_name LevelData
extends Resource
## Static definition for a single campaign level entry.
##
## Adding a new level to the campaign only requires one more LevelData
## instance appended to CampaignManager's level list — menu scenes read
## this data and build their UI dynamically, so no menu script needs to
## change when a level is added (Phase 1 requirement 12).

@export var id: int = 0
@export var display_name: String = "Level"
## res:// path to the gameplay scene. May be empty for levels that do not
## have gameplay content yet (they can still appear locked in the menu).
@export var scene_path: String = ""
## res:// path to the LevelLayout resource (towers, map size...). Empty for
## placeholder levels without gameplay yet.
@export var layout_path: String = ""
