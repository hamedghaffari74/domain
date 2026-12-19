extends Resource
class_name AdsConfig

## Tapsell Plus app key (Android). Keep real values out of git; override
## locally or inject via secure build config.
@export var tapsell_app_key: String = ""
## Rewarded video zone id.
@export var rewarded_zone_id: String = ""
## Enable ads in release Android builds.
@export var enabled: bool = true
## Allow mock provider in editor/PC for testing.
@export var use_mock_in_editor: bool = true
## Simulated delay (seconds) for mock provider.
@export var mock_load_delay_sec: float = 0.6
@export var mock_show_delay_sec: float = 1.0
## If true, mock completes reward successfully; if false, mock simulates close.
@export var mock_reward_success: bool = true
