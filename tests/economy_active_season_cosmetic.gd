extends SceneTree
const Economy=preload("res://scripts/economy.gd")
func _initialize()->void:
	assert(Economy._season_cosmetic_earned({"season_history":[{"rank":10,"wins":20}]},10,20))
	assert(not Economy._season_cosmetic_earned({"season_history":[{"rank":10,"wins":99,"active_arena_wins":0}]},10,20))
	assert(not Economy._season_cosmetic_earned({"season_history":[{"rank":10,"wins":99,"active_arena_wins":19}]},10,20))
	assert(Economy._season_cosmetic_earned({"season_history":[{"rank":10,"wins":99,"active_arena_wins":20}]},10,20))
	assert(not Economy._season_cosmetic_earned({"season_history":[{"rank":11,"wins":99,"active_arena_wins":20}]},10,20))
	assert(Economy._season_cosmetic_earned({"cosmetic_achievements":{"season_receipts":{"0":{"rank":10,"wins":20}}}},10,20))
	print("ACTIVE SEASON COSMETIC: 6 exact checks PASS")
	quit()
