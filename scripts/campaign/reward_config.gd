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
@export var base_coins: PackedInt32Array = PackedInt32Array([100, 200, 350])
## Extra coins per campaign step after the first level, per difficulty.
@export var coins_per_level: PackedInt32Array = PackedInt32Array([20, 40, 70])
## Gems (secondary reward) per difficulty.
@export var gems: PackedInt32Array = PackedInt32Array([0, 1, 3])

func coins_for(level_index: int, difficulty: int) -> int:
	var d := clampi(difficulty, 0, 2)
	return _at(base_coins, d) + _at(coins_per_level, d) * maxi(level_index, 0)

func gems_for(difficulty: int) -> int:
	return _at(gems, clampi(difficulty, 0, 2))

static func _at(values: PackedInt32Array, index: int) -> int:
	if index >= 0 and index < values.size():
		return values[index]
	return 0
