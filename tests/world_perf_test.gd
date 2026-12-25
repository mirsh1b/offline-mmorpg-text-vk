extends SceneTree

const GameScript = preload("res://scripts/game.gd")
const World = preload("res://scripts/world.gd")

func _initialize() -> void:
	var game = GameScript.new()
	game.save_enabled = false
	game.create_character("PerfTester",0,"warrior","Тест скорости","f2p",5193781)
	var slices: Array[float] = []
	var start = Time.get_ticks_usec()
	for i in 600:
		var t = Time.get_ticks_usec()
		game._advance_world(0.05, false)
		slices.append(float(Time.get_ticks_usec()-t)/1000.0)
	var total = float(Time.get_ticks_usec()-start)/1000.0
	slices.sort()
	# x20 is 20 world minutes per real minute, so 30 world minutes correspond
	# to 90 real seconds. Actual live updates use these 0.05-min slices.
	print("LIVE_X20_1000 elapsed_game_minutes=",game.time_min," online=",World.online_count(game)," slices=",slices.size()," total_cpu_ms=",total," avg_slice_ms=",total/slices.size()," p50=",slices[300]," p95=",slices[570]," p99=",slices[594]," max=",slices[-1]," estimated_cpu_percent=",total/90000.0*100.0)
	game.free()
	quit()
