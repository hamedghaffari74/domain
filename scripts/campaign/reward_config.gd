class_name RewardConfig
extends Resource
## Central campaign reward table (resources/configs/campaign_rewards.tres).
##
## Arrays are indexed by Difficulty.Level: 0 Easy (Bronze), 1 Normal (Silver),
## 2 Hard (Gold). The coin reward grows with the level's position in the
## campaign. A single level can override its reward in its LevelLayout
## (reward_coins / reward_gems). UI scripts never hardcode reward values; they
## ask CampaignManager.get_reward(level_id, difficulty).

## Coins for winning the first level on each difficulty.
@export var base_coins: PackedInt32Array = PackedInt32Array([50, 100, 175])
## Extra coins per campaign step after the first level, per difficulty.
@export var coins_per_level: PackedInt32Array = PackedInt32Array([10, 20, 35])
## Gems (secondary reward) per difficulty (halved from [0, 1, 3]).
@export var gems: PackedInt32Array = PackedInt32Array([0, 0, 1])
## Campaign/Crown map rewarded-video coin reward: minimum base coins plus a
## per-difficulty bonus for every stage already cleared, indexed by
## Difficulty.Level (Easy +20, Normal +30, Hard +40). Tune here without
## touching UI code.
@export var map_ad_base_coins: int = 200
@export var map_ad_coins_per_clear: PackedInt32Array = PackedInt32Array([20, 30, 40])
## Ironwall Siege first-clear rewards. Coins grow with the stage index; gems
## are a per-difficulty first-clear bonus (indexed by Difficulty.Level).
@export var ironwall_base_coins: PackedInt32Array = PackedInt32Array([80, 160, 280])
@export var ironwall_coins_per_level: PackedInt32Array = PackedInt32Array([10, 20, 35])
@export var ironwall_gems: PackedInt32Array = PackedInt32Array([0, 1, 2])

func ironwall_coins_for(stage_index: int, difficulty: int) -> int:
	var d := clampi(difficulty, 0, 2)
	return _at(ironwall_base_coins, d) + _at(ironwall_coins_per_level, d) * maxi(stage_index, 0)

func ironwall_gems_for(difficulty: int) -> int:
	return _at(ironwall_gems, clampi(difficulty, 0, 2))

func coins_for(level_index: int, difficulty: int) -> int:
	var d := clampi(difficulty, 0, 2)
	return _at(base_coins, d) + _at(coins_per_level, d) * maxi(level_index, 0)

## Coin reward for the map video ad from cleared level counts per difficulty.
func map_ad_coins_for(cleared_easy: int, cleared_normal: int, cleared_hard: int) -> int:
	var counts: PackedInt32Array = PackedInt32Array([maxi(cleared_easy, 0), maxi(cleared_normal, 0), maxi(cleared_hard, 0)])
	var total: int = maxi(0, map_ad_base_coins)
	for d in counts.size():
		total += _at(map_ad_coins_per_clear, d) * counts[d]
	return total

func gems_for(difficulty: int) -> int:
	return _at(gems, clampi(difficulty, 0, 2))

static func _at(values: PackedInt32Array, index: int) -> int:
	if index >= 0 and index < values.size():
		return values[index]
	return 0
