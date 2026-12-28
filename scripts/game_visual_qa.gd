extends RefCounted
## Isolated visual QA orchestration. Godot production export excludes this
## file; the dedicated Visual QA executable loads it only after feature check.
## All gameplay still uses the canonical Game API and existing NPC actors.
const Economy=preload("res://scripts/economy.gd")
const Guild=preload("res://scripts/guilds.gd")
const Art=preload("res://scripts/art.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const SaveLease=preload("res://scripts/save_lease.gd")
var game: Variant
func _init(host: Variant)->void:game=host

func _qa_finish(ticket:Dictionary,manual:bool=false)->Dictionary:
	# In the exported QA fixture, use the actual default canonical clock and
	# real pending ticket. Never enable the source-only legacy bypass.
	if not bool(ticket.get("ok",false)) or not game.activity_scheduler_enabled() or not ticket.has("job_id"):return ticket
	var id:String=str(ticket["job_id"]);var output:Array=[]
	var handler:Callable=func(outcome:Dictionary):
		if str(outcome.get("job_id",""))==id:output.append(outcome.get("result",{}).duplicate(true))
	game.activity_completed.connect(handler)
	for _i in range(8):
		var job:Dictionary=Scheduler.job(game,id)
		if job.is_empty():break
		var event_ms:int=int(job.get("due_ms",Scheduler.now_ms(game)))
		var before:int=Scheduler.now_ms(game)
		if event_ms>before:game._advance_world(Scheduler.to_minutes(event_ms-before),false)
		else:game.activity_process_due_until(before)
		if not str(game.activity_status().get("clock_error","")).is_empty():break
		job=Scheduler.job(game,id)
		if manual and job.get("status")=="manual_wait":
			game.activity_completed.disconnect(handler)
			return {"ok":true,"manual":true,"snapshot":game.manual_state()}
	game.activity_completed.disconnect(handler)
	if not Scheduler.job(game,id).is_empty():return {"ok":false,"error":"QA: реальное действие не завершилось."}
	if not output.is_empty():return output[-1]
	if str(game.last_battle.get("canonical_job_id",""))==id:return game.last_battle
	# NPC-only successful scheduling does not emit a human presentation;
	# callers below check the actual resulting guild/member state.
	return {"ok":true,"settled":true,"job_id":id}

func _qa_percentile(values:Array,p:float)->float:
	if values.is_empty():return 0.0
	var sorted:=values.duplicate();sorted.sort()
	return float(sorted[clampi(ceili(float(sorted.size()-1)*p),0,sorted.size()-1)])

func _qa_perf_sample(label:String,mult:int,real_seconds:float=12.0)->Dictionary:
	# Actual native rendered process; monotonic frame deltas, real world time,
	# OS logical processors and Godot memory, not a headless FPS estimate.
	game.set_speed(mult)
	var start_time:float=game.time_min;var start:int=Time.get_ticks_usec();var last:int=start;var frames:Array=[]
	while Time.get_ticks_usec()-start<int(real_seconds*1000000.0):
		await game.get_tree().process_frame
		var now:int=Time.get_ticks_usec();frames.append(float(now-last)/1000.0);last=now
	var elapsed:float=float(Time.get_ticks_usec()-start)/1000000.0
	var status:Dictionary=game.activity_status()
	var result:Dictionary={"label":label,"speed":mult,"elapsed_s":elapsed,"fps":float(frames.size())/maxf(.001,elapsed),"frame_p50_ms":_qa_percentile(frames,.5),"frame_p95_ms":_qa_percentile(frames,.95),"frame_p99_ms":_qa_percentile(frames,.99),"world_minutes":float(game.time_min)-start_time,"logical_cpus":OS.get_processor_count(),"worker_count":game.activity_worker_count,"godot_static_mib":float(Performance.get_monitor(Performance.MEMORY_STATIC))/1048576.0,"godot_peak_static_mib":float(Performance.get_monitor(Performance.MEMORY_STATIC_MAX))/1048576.0,"npc":game.npcs.size(),"clock_error":status.get("clock_error","")}
	print("QA_NATIVE_PERFORMANCE ",JSON.stringify(result));return result

func _qa_native_lease(mode:String)->void:
	# Explicit exported QA mode. Only a fresh path next to this isolated
	# QA executable is used, never a user's production or beta save slot.
	var folder:=OS.get_executable_path().get_base_dir()
	var slot:=folder.path_join("qa_native_shared_lease.save")
	var lease:=SaveLease.new()
	var acquired:=lease.acquire(slot)
	var expected:=mode!="lease_peer"
	print("QA_NATIVE_SAVE_LEASE ",JSON.stringify({"mode":mode,"acquired":acquired,"expected":expected,"pid":OS.get_process_id(),"ok":acquired==expected}))
	if acquired and mode=="lease_host":
		var marker:=FileAccess.open(folder.path_join("qa_lease_host.ready"),FileAccess.WRITE)
		if marker==null:lease.release();game.get_tree().quit(1);return
		marker.store_string(str(OS.get_process_id()));marker.flush();marker=null
		var deadline:=Time.get_ticks_msec()+30000
		while Time.get_ticks_msec()<deadline and not FileAccess.file_exists(folder.path_join("qa_lease_host.stop")):
			await game.get_tree().create_timer(.05).timeout
	lease.release()
	game.get_tree().quit(0 if acquired==expected else 1)

func run(mode: String) -> void:
	game.save_enabled = false
	game.save_path = OS.get_executable_path().get_base_dir().path_join("rubezh_qa_%d.save" % OS.get_process_id())
	if mode in ["lease_host","lease_peer","lease_recover"]:
		await _qa_native_lease(mode);return
	_qa_configure_capture_window()
	await game.get_tree().process_frame
	if mode == "creation":
		await _qa_capture_visual(mode)
		return
	var qa_class = "berserker" if mode in ["berserker_hero", "berserker_battle", "berserker_manual"] else "warrior"
	var qa_tier = -1
	var gallery_mode = mode.begins_with("gallery_")
	var strike_mode: bool = mode.begins_with("prestige_strike_")
	if strike_mode:
		var strike_parts := mode.split("_")
		if strike_parts.size()!=4 or not strike_parts[2] in game.CLASSES or not strike_parts[3].is_valid_int() or int(strike_parts[3])<0 or int(strike_parts[3])>6:return
		qa_class=strike_parts[2];qa_tier=int(strike_parts[3])
	if gallery_mode:
		qa_class = mode.trim_prefix("gallery_")
		if not qa_class in game.CLASSES:
			push_warning("QA: expected gallery_<class>")
			return
	if mode.begins_with("prestige_") and not strike_mode:
		var parts = mode.split("_")
		if parts.size() != 3 or not parts[1] in game.CLASSES or not parts[2].is_valid_int() or int(parts[2]) < 0 or int(parts[2]) > 6:
			push_warning("QA: expected prestige_<class>_<0..6>")
			return
		qa_class = parts[1]
		qa_tier = int(parts[2])
	var qa_nick = "QA облик T%d" % qa_tier if qa_tier >= 0 else "Странник"
	var qa_world = "Рубеж · визуальные фикстуры QA" if qa_tier >= 0 or mode == "guilds_mass" else "Рубеж · тестовый мир"
	game.create_character(qa_nick, 2, qa_class, qa_world, "whale" if mode in ["packs", "cosmetics"] else "f2p", 5193781)
	game.set_speed(0)
	_qa_finish(game.claim_daily())
	_qa_finish(game.open_pack("free",1))
	for _i in range(3):
		_qa_finish(game.do_dungeon(game.player, 0, 1, false))
	_qa_finish(game.quick_equip())
	game.advance_minutes(30, false)
	game.changed.emit()
	await game.get_tree().process_frame
	if mode == "savecheck":
		game.save_enabled = true
		var first = game.save_game()
		var old_gold = int(game.player["gold"])
		var battle = _qa_finish(game.do_dungeon(game.player, 0, 1, false))
		var second = game.save_game()
		var expected = game.player.duplicate(true)
		game.player = {}
		game.npcs.clear()
		var loaded = game.load_game(false)
		print("QA_WINDOWS_SAVE ", first, " ", second, " ", loaded, " ", game.player == expected, " ", game.npcs.size(), " gold delta ", int(game.player.get("gold", 0)) - old_gold, " battle ", battle.get("ok", false))
		game.reset_game()
		game.save_enabled = false
		return
	if mode == "async_savecheck":
		game.save_enabled = true
		var first = game.save_game()
		game.advance_minutes(1, false)
		var queue_one = game.request_save()
		game.advance_minutes(1, false)
		var queue_two = game.request_save()
		var expected_clock = game.time_min
		var expected_rng = game.rng.state
		var limit = Time.get_ticks_msec() + 30000
		while game._autosave_thread != null and Time.get_ticks_msec() < limit:
			game._poll_autosave()
			await game.get_tree().process_frame
		var stored: Variant = game._read_save_data(game.save_path)
		var coalesced: bool = stored is Dictionary and float(stored.get("time_min", -1.0)) == expected_clock and int(stored.get("rng_state", 0)) == expected_rng
		game.advance_minutes(1, false)
		game.request_save()
		game.advance_minutes(1, false)
		var sync_ok = game.save_game()
		expected_clock = game.time_min
		expected_rng = game.rng.state
		while game._autosave_thread != null and Time.get_ticks_msec() < limit:
			game._poll_autosave()
			await game.get_tree().process_frame
		stored = game._read_save_data(game.save_path)
		var precedence: bool = stored is Dictionary and float(stored.get("time_min", -1.0)) == expected_clock and int(stored.get("rng_state", 0)) == expected_rng
		print("QA_WINDOWS_ASYNC ", first, " ", queue_one, " ", queue_two, " ", coalesced, " ", sync_ok, " ", precedence, " NPC=", game.npcs.size())
		game.reset_game()
		game.save_enabled = false
		return
	var ui = game.get_tree().current_scene
	if ui == null or not ui.has_method("_go"):
		push_warning("QA UI not ready")
		return
	if mode in ["canonical_perf","canonical_perf_mass"]:
		if not game.activity_scheduler_enabled():
			push_warning("QA: production canonical timing is disabled");game.get_tree().quit(1);return
		if mode=="canonical_perf":
			ui.call("_go","city")
			await _qa_perf_sample("x1 actual city",1)
			await _qa_perf_sample("x20 actual city",20)
		else:
			ui.call("_go","guilds")
			var battle:=_qa_mass_match(false)
			if not bool(battle.get("ok",false)) or battle.get("initial_units",[]).size()!=60:
				push_warning("QA: actual 60-participant replay unavailable "+str(battle.get("error","")));game.get_tree().quit(1);return
			await _qa_perf_sample("actual mass replay",0)
		game.set_speed(0)
		game.get_tree().quit(1 if not str(game.activity_status().get("clock_error","")).is_empty() else 0)
		return
	if qa_tier >= 0:
		if not _qa_prepare_prestige_fixture(qa_tier):
			push_warning("QA: prestige fixture did not meet the requested tier")
			return
		if strike_mode:
			ui.call("_go", "dungeon")
			game.player["energy"]=float(game.ENERGY_MAX);game.player["energy_time"]=game.time_min
			var actual:Dictionary=_qa_finish(game.player_dungeon(0,1))
			if not bool(actual.get("ok",false)):return
			# Wait for the real replay to display the actual strike pose. No
			# arbitrary pose override, no fabricated action, no screenshot mock.
			var deadline:int=Time.get_ticks_msec()+12000;var found:bool=false
			while Time.get_ticks_msec()<deadline:
				await game.get_tree().process_frame
				var battle:Variant=ui.get("active_battle")
				if not is_instance_valid(battle):continue
				var field:TeamBattleView=battle.team_view as TeamBattleView
				if not is_instance_valid(field) or not field.bodies.has(0):continue
				var sp:Sprite2D=field.bodies[0].get_node("BaseSprite")
				var pose_size:int=roundi(float(field.sizes[0])*2)
				var row:Dictionary=field.rows[0]
				if Art.has_pose(row,"attack",int(row.get("avatar",0))) and sp.texture==Art.sprite_pose(row,"attack",pose_size,int(row.get("avatar",0))):found=true;break
			if not found:
				push_warning("QA: no actual same-tier attack pose was displayed")
				if OS.get_cmdline_user_args().has("--rubezh-capture-quit"):game.get_tree().quit(1)
				return
			print("QA_ACTUAL_STRIKE class=",qa_class," tier=",qa_tier," exact pose displayed")
		else:ui.call("_go", "hero")
		print("QA_PRESTIGE_FIXTURE class=", game.player["class_id"], " requested=", qa_tier, " actual=", Economy.gear_visual_tier(game.player), " GS=", Economy.gear_score(game.player), " XP/gear/proof inputs are isolated QA fixtures")
	elif gallery_mode:
		ui.call("_go", "hero")
		await game.get_tree().process_frame
		await game.get_tree().process_frame
		if is_instance_valid(ui.get("tier_gallery_view")) and is_instance_valid(ui.get("center_scroll")):
			ui.get("center_scroll").ensure_control_visible(ui.get("tier_gallery_view"))
	elif mode == "berserker_hero":
		ui.call("_go", "hero")
	elif mode in ["berserker_battle", "berserker_manual"]:
		ui.call("_go", "dungeon")
		var berserker_result = _qa_finish(game.player_dungeon(0, 1, mode == "berserker_manual"),mode == "berserker_manual")
		print("QA_BERSERKER actual battle=", berserker_result.get("ok", false), " class=", game.player.get("class_id"), " error=", berserker_result.get("error", ""))
	elif mode in ["guild_public", "guild_public_history"]:
		ui.call("_go", "guilds")
		var largest: Dictionary = {}
		for g in game.guilds:
			if g.get("members", []).size() > largest.get("members", []).size(): largest = g
		var guild_ui: Variant = ui.get("guild_ui")
		if guild_ui == null or largest.is_empty(): return
		guild_ui.call("_open_public", str(largest["id"]))
		if mode == "guild_public_history": guild_ui.public_section = "history"; ui.call("_render_center")
		print("QA_GUILD_PUBLIC actual roster=", largest.get("members", []).size())
	elif mode.begins_with("weapon_glow_"):
		var n = clampi(int(mode.get_slice("_", mode.get_slice_count("_")-1)), 0, Economy.MAX_UPGRADE)
		# QA-only explicit resource fixture; only the real paid enhancement path
		# sets item rank. No renderer override or arbitrary metadata.
		game.player["gold"] = 1000000000
		var item_id = str(game.player.get("equipment", {}).get("weapon", {}).get("id", ""))
		for _attempt in 500:
			if int(game.player["equipment"]["weapon"].get("upgrade", 0)) >= n: break
			var attempt = _qa_finish(game.upgrade(item_id))
			if not bool(attempt.get("ok", false)): break
		if int(game.player.get("equipment", {}).get("weapon", {}).get("upgrade", 0)) != n:
			push_warning("QA: actual weapon rank not reached")
			return
		print("QA_WEAPON_GLOW fixture actual equipped +", n)
		if mode.contains("battle"):
			ui.call("_go", "dungeon")
			game.player["energy"] = float(game.ENERGY_MAX);game.player["energy_time"] = game.time_min
			var outcome = _qa_finish(game.player_dungeon(0, 1))
			if not bool(outcome.get("ok", false)): return
			await game.get_tree().create_timer(.12).timeout
		else: ui.call("_go", "hero")
	elif mode.begins_with("guilds_"):
		var requested = mode.trim_prefix("guilds_")
		var section = "war" if requested == "mass" else "members" if requested == "member" else requested
		if not section in ["members", "recruit", "raid", "war", "treasury", "log"] or not _qa_prepare_guild_screen(section, requested == "mass"):
			push_warning("QA: could not prepare real guild screen")
			return
		var guild_ui: Variant = ui.get("guild_ui")
		if guild_ui == null:return
		guild_ui.section = section
		guild_ui.mass_mode = requested == "mass"
		ui.call("_go", "guilds")
		print("QA_GUILD_SCREEN section=", section, " mass_fixture=", requested == "mass", " actual_members=", Guild.guild_of(game, game.player).get("members", []).size())
	elif mode == "tour":
		ui.call("_go", "city")
		print("QA_VISUAL_READY city NPC=", game.npcs.size(), " time=", game.time_min)
		await game.get_tree().create_timer(1.0).timeout
		ui.call("_go", "arena")
		print("QA_VISUAL_READY arena")
		await game.get_tree().create_timer(1.0).timeout
		ui.call("_go", "ranking")
		print("QA_VISUAL_READY ranking")
		await game.get_tree().create_timer(1.0).timeout
		ui.call("_go", "dungeon")
		_qa_finish(game.player_dungeon(0, 1))
		print("QA_VISUAL_READY battle")
		await game.get_tree().create_timer(2.0).timeout
		if ui.has_method("_go"):
			ui.call("_go", "packs")
		_qa_finish(game.buy_pack("normal", 1))
		_qa_finish(game.open_pack("normal", 1))
		print("QA_VISUAL_READY F2P normal pack actual spending=", game.player.get("donated"))
	elif mode == "team" or mode == "manual_team":
		ui.call("_go", "guilds")
		var real_battle = _qa_find_team_match(mode == "manual_team")
		print("QA_TEAM actual outcome/start=", real_battle.get("ok", false), " ", real_battle.get("error", ""), " context=", game.manual_pending.get("context", {}).get("kind", real_battle.get("kind", "")), " units=", real_battle.get("initial_units", real_battle.get("snapshot", {}).get("units", [])).size())
	elif mode == "mass" or mode == "manual_mass" or mode == "mass_scoreboard":
		ui.call("_go", "guilds")
		var actual = _qa_mass_match(mode == "manual_mass")
		print("QA_MASS fixture endgame actual outcome/start=", actual.get("ok", false), " ", actual.get("error", ""), " units=", actual.get("initial_units", actual.get("snapshot", {}).get("units", [])).size())
		if mode == "mass_scoreboard" and bool(actual.get("ok", false)) and ui.has_method("_show_scoreboard"):
			await game.get_tree().process_frame
			ui.call("_show_scoreboard", actual)
	elif mode == "party" or mode == "party_battle" or mode == "manual_party":
		ui.call("_go", "party")
		var module: Variant = game._party_script()
		var created = _qa_finish(game.party_create("Искатели Рассвета", true, 3))
		var roster: Array = ["player"]
		if bool(created.get("ok", false)) and module != null:
			_qa_finish(game.party_set_goal(0, 1, "normal", 3, true))
			var pid = str(game.player.get("party_id", ""))
			for npc in game.npcs:
				if roster.size() >= 3: break
				if not bool(npc.get("online", false)) or game.energy_of(npc) < 15 or not str(npc.get("party_id", "")).is_empty() or game.activity_busy(str(npc["id"])): continue
				var invite = _qa_finish(game.party_invite(str(npc["id"])))
				if bool(invite.get("ok", false)) and bool(_qa_finish(module.respond_invite(game, npc, pid, true)).get("ok", false)) and str(npc.get("party_id",""))==pid:
					roster.append(str(npc["id"]))
			game.changed.emit()
			if mode != "party" and roster.size() >= 2:
				var outcome = _qa_finish(game.party_dungeon(0, 1, mode == "manual_party", "normal", roster),mode == "manual_party")
				print("QA_PARTY real result/start=", outcome.get("ok", false), " members=", roster.size(), " error=", outcome.get("error", ""), " units=", outcome.get("initial_units", outcome.get("snapshot", {}).get("units", [])).size())
	elif mode == "battle" or mode == "manual":
		ui.call("_go", "dungeon")
		_qa_finish(game.player_dungeon(0, 1, mode == "manual"),mode == "manual")
	elif mode == "packs":
		ui.call("_go", "packs")
		_qa_finish(game.buy_crystals("whale", 5))
		_qa_finish(game.buy_pack("mythic", 10))
		_qa_finish(game.open_pack("mythic", 10))
	elif mode == "cosmetics":
		_qa_finish(game.buy_crystals("whale", 5))
		_qa_finish(game.equip_cosmetic("wing", "wing_vip8"))
		_qa_finish(game.equip_cosmetic("aura", "aura_vip8"))
		_qa_finish(game.equip_cosmetic("weapon_skin", "weapon_vip6"))
		ui.call("_go", "hero")
		print("QA_COSMETICS real spent=", game.player.get("donated"), " actual equipped=", game.player.get("cosmetic_equipped"))
	else:
		ui.call("_go", mode)
	print("QA_VISUAL_READY ", mode, " NPC=", game.npcs.size(), " time=", game.time_min)
	await _qa_capture_visual(mode)

func _qa_configure_capture_window() -> void:
	# Capture is only reachable in the dedicated Visual QA export. Never
	# resize/reskin a production player's window or inspect their save.
	if not OS.has_feature("rubezh_qa") or not OS.get_cmdline_user_args().has("--rubezh-capture") or DisplayServer.get_name() == "headless":
		return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--rubezh-size="):
			continue
		var parts = arg.trim_prefix("--rubezh-size=").split("x")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			push_warning("QA: expected --rubezh-size=1920x1080")
			return
		var target = Vector2i(int(parts[0]), int(parts[1]))
		if target.x < 640 or target.y < 480 or target.x > 3840 or target.y > 2160:
			push_warning("QA: capture window outside supported bounds")
			return
		game.get_window().borderless = true
		game.get_window().size = target
		return

func _qa_capture_visual(mode: String) -> void:
	# This is a raw frame from the actual running renderer, not a mockup.
	# Only the QA export may write a PNG beside its own executable.
	var args = OS.get_cmdline_user_args()
	if not OS.has_feature("rubezh_qa") or not args.has("--rubezh-capture"):
		return
	if DisplayServer.get_name() == "headless":
		push_warning("QA: visual capture requires a live renderer")
		if args.has("--rubezh-capture-quit"): game.get_tree().quit(1)
		return
	await game.get_tree().process_frame
	await game.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var frame = game.get_viewport().get_texture().get_image()
	if frame == null or frame.is_empty():
		push_warning("QA: live renderer returned no frame")
		if args.has("--rubezh-capture-quit"): game.get_tree().quit(1)
		return
	var safe_mode = mode.validate_filename().left(64)
	var size = frame.get_size()
	var path = OS.get_executable_path().get_base_dir().path_join("rubezh_qa_frame_%s_%dx%d_%d.png" % [safe_mode, size.x, size.y, OS.get_process_id()])
	var result = frame.save_png(path)
	print("QA_RAW_FRAME mode=", mode, " size=", size, " file=", path, " result=", result)
	if args.has("--rubezh-capture-quit"):
		game.get_tree().quit(0 if result == OK else 1)

func _qa_prepare_prestige_fixture(tier: int) -> bool:
	# Explicit isolated visual fixture, never a production progression path.
	# Populate prerequisites and real equipped owned items; do not set a visual tier.
	if not OS.has_feature("rubezh_qa") or game.save_enabled or tier < 0 or tier > 6:
		return false
	if tier == 0:
		return Economy.gear_visual_tier(game.player) == 0
	var counts = [0, 3, 4, 5, 5, 6, 7]
	var item_levels = [1, 20, 75, 40, 65, 80, 95]
	var rarities = [0, 2, 3, 3, 4, 4, 4]
	var ranks = [0, 0, 0, 0, 0, 5, 8]
	game.player["level"] = item_levels[tier] if tier < 4 else [75, 90, 100][tier - 4]
	game.player["xp"] = 0
	game.player["gold"] = 1000000000 # QA-only upgrade budget; actual upgrade prices are still debited.
	if tier >= 4:
		for i in range(5):
			game.player["progress"][str(i)] = 4
			game.player["progress"]["elite_%d" % i] = 4
	if tier >= 5:
		game.player["progress"]["heroic_0"] = 4
	if tier >= 6:
		for i in range(5):
			game.player["progress"]["heroic_%d" % i] = 4
		game.player["tower"] = 100
	for i in range(counts[tier]):
		var slot: String = Economy.SLOTS[i]
		var rarity: int = 5 if tier == 6 and i < 2 else rarities[tier]
		var weights = [0, 0, 0, 0, 0, 0]
		weights[rarity] = 100
		var item = Economy.generate_item(item_levels[tier], weights, game.rng, "Визуальная фикстура QA", slot, str(game.player["class_id"]))
		var receipt = "qa_prestige:%d:%s" % [tier, slot]
		if not bool(Economy.assign_reward_item(game.player, item, receipt).get("ok", false)):
			return false
		if not bool(Economy.equip(game.player, str(item["id"])).get("ok", false)):
			return false
		var actual_id: String = str(item["id"])
		for j in range(500):
			if int(Economy.find_item(game.player, actual_id).get("upgrade", 0)) >= int(ranks[tier]): break
			if not bool(Economy.upgrade(game.player, actual_id, game.rng).get("ok", false)):return false
		if int(Economy.find_item(game.player, actual_id).get("upgrade", 0)) != int(ranks[tier]):return false
	game.changed.emit()
	return Economy.gear_visual_tier(game.player) == tier

func _qa_prepare_guild_screen(section: String, mass_fixture: bool = false) -> bool:
	# Screen-only QA uses actual actor IDs, actual guild founding and the
	# shared membership API. Only the explicitly labeled mass fixture skips
	# the long guild-level prerequisites; no production save is touched.
	if not OS.has_feature("rubezh_qa") or game.save_enabled:return false
	if Guild.guild_of(game, game.player).is_empty():
		if not bool(_qa_finish(game.guild_create("QA Стражи Рассвета", true)).get("ok", false)):return false
	var guild: Dictionary = Guild.guild_of(game, game.player)
	if guild.is_empty():return false
	if mass_fixture:guild["level"] = 9
	var cap: int = Guild.capacity(guild)
	_qa_finish(game.guild_set_recruit_policy(cap, "mass" if mass_fixture else "balanced", true, 1))
	var target: int = mini(cap, 30) if mass_fixture else mini(cap, 5 if section == "recruit" else 8)
	for npc in game.npcs:
		if guild["members"].size() >= target:break
		if not str(npc.get("guild_id", "")).is_empty():continue
		_qa_finish(Guild.apply(game, npc, str(guild["id"])))
	if section == "recruit":
		# Real pending applications, via the same closed-guild route as play.
		_qa_finish(game.guild_set_recruit_policy(cap, "balanced", false, 1))
		for npc in game.npcs:
			if guild.get("applications", []).size() >= 3:break
			if str(npc.get("guild_id", "")).is_empty():_qa_finish(Guild.apply(game, npc, str(guild["id"])))
	if section in ["treasury", "log"] and int(game.player.get("gold",0)) >= 25:
		_qa_finish(game.guild_contribute(25))
	game.changed.emit()
	return guild["members"].size() >= target

func _qa_ready_guild_members(guild: Dictionary, include_player: bool) -> Array:
	var result: Array = []
	if include_player and str(game.player.get("guild_id", "")) == str(guild.get("id", "")) and game.energy_of() >= 15:
		result.append(str(game.player["id"]))
	for actor: Dictionary in Guild.members(game, str(guild.get("id", ""))):
		if actor.get("id") != "player" and bool(actor.get("online", false)) and game.energy_of(actor) >= 15 and not game.activity_busy(str(actor["id"])):
			result.append(str(actor["id"]))
	return result

func _qa_war_ready(guild: Dictionary) -> bool:
	return not guild.is_empty() and float(guild.get("next_war_at", 0.0)) <= game.time_min and str(guild.get("pending_war", "")).is_empty() and str(guild.get("pending_raid", "")).is_empty() and str(guild.get("pending_action"," ")).strip_edges().is_empty()

func _qa_gear_candidates(require_online: bool = true, energy_floor: int = 15) -> Array:
	# Visual QA selects existing genuinely equipped heroes; sorting their
	# actual owned gear lets screenshots show progression without assigning
	# a visual tier or item that this actor has not really earned.
	var eligible: Array = []
	for a in game.npcs:
		if not str(a.get("guild_id", "")).is_empty() or (game.activity_scheduler_enabled() and game.activity_busy(str(a["id"]))): continue
		if require_online and (not bool(a.get("online", false)) or game.energy_of(a) < energy_floor): continue
		eligible.append({"actor": a, "gear": Economy.gear_score(a), "tier": Economy.gear_visual_tier(a)})
	eligible.sort_custom(func(a, b): return int(a["tier"]) > int(b["tier"]) if int(a["tier"]) != int(b["tier"]) else int(a["gear"]) > int(b["gear"]))
	return eligible

func _qa_find_team_match(manual: bool) -> Dictionary:
	# Isolated visual QA: found real guilds using actual virtual gold and
	# existing persistent NPC actors; let actual creation cooldown elapse,
	# select online rested heroes and call the normal battle transaction.
	# No synthetic actors, altered stats, forced online flags or fake outcome.
	if Guild.guild_of(game, game.player).is_empty():
		var founded = _qa_finish(game.guild_create("Орден Странника", true))
		if not bool(founded.get("ok", false)):
			return founded
	var own: Dictionary = Guild.guild_of(game, game.player)
	var own_id = str(own["id"])
	_qa_finish(game.guild_set_recruit_policy(Guild.capacity(own), "mass", true, 1))
	var enemy: Dictionary = {}
	var chief: Dictionary = {}
	for npc in game.npcs:
		if not bool(npc.get("online", false)) or not str(npc.get("guild_id", "")).is_empty(): continue
		if int(npc.get("gold", 0)) < 200: continue
		var created: Dictionary = _qa_finish(Guild.create(game, npc, "Союз Лазури", true))
		if bool(created.get("ok", false)) and not Guild.guild_of(game,npc).is_empty():
			chief = npc
			enemy = Guild.guild_of(game, chief)
			_qa_finish(Guild.set_recruit_policy(game, chief, Guild.capacity(enemy), "mass", true, 1))
			break
	if enemy.is_empty():
		return {"ok": false, "error": "Не удалось основать гильдию для визуального теста."}
	for window in range(24):
		if not _qa_war_ready(own) or not _qa_war_ready(enemy):
			game.advance_minutes(5, false)
			continue
		# Fill both real rosters from currently online and rested members. The
		# enemy needs five ready defenders; the initiator's roster includes him.
		for record in [{"guild": own, "leader": game.player, "human": true}, {"guild": enemy, "leader": chief, "human": false}]:
			var g: Dictionary = record["guild"]
			var leader: Dictionary = record["leader"]
			var human = bool(record["human"])
			for item: Dictionary in Guild.members(game, str(g["id"])):
				if str(item["id"]) != str(leader["id"]):
					_qa_finish(Guild.kick(game, leader, str(item["id"])))
			var chosen = _qa_ready_guild_members(g, human)
			for candidate in _qa_gear_candidates():
				if chosen.size() >= 5: break
				var npc: Dictionary = candidate["actor"]
				var joined: Dictionary = _qa_finish(Guild.apply(game, npc, str(g["id"])))
				if bool(joined.get("ok",false)) and str(npc.get("guild_id",""))==str(g["id"]):
					chosen.append(str(npc["id"]))
		var left = _qa_ready_guild_members(own, true)
		var right = _qa_ready_guild_members(enemy, false)
		if left.size() >= 5 and right.size() >= 5:
			var result = _qa_finish(game.guild_war(str(enemy["id"]), left.slice(0, 5), manual),manual)
			if bool(result.get("ok", false)):
				return result
		game.advance_minutes(5, false)
	return {"ok": false, "error": "Не удалось собрать две реальные готовые команды по 5."}

# Isolated visual fixture readiness only. Never change a real game's
# presence or bypass the authoritative guild reservation/membership APIs.
func _qa_mass_presence(actor:Dictionary,allow_stage:bool)->bool:
	if game.save_enabled or actor.is_empty():return false
	var id:String=str(actor.get("id",""))
	if id.is_empty() or game.activity_busy(id):return false
	if id=="player":return true
	var was_online:bool=bool(actor.get("online",false))
	if not was_online:
		if not allow_stage:return false
		actor["online"]=true
		var presence:Dictionary=Scheduler.transition_presence(game,id,true)
		if not bool(presence.get("ok",false)):
			actor["online"]=false
			return false
	# These actors still use ordinary real job reservation and settlement;
	# defer autonomous fixture decisions/logouts during the minute of roster
	# assembly so a chief or applicant cannot be reoccupied between actions.
	actor["session_end"]=maxf(float(actor.get("session_end",0)),game.time_min+60.0)
	actor["next_action"]=maxf(float(actor.get("next_action",0)),game.time_min+60.0)
	return true

func _qa_mass_roster(guild:Dictionary,leader_id:String)->Array:
	var roster:Array=[]
	var ordered:Array=[leader_id]
	for id in guild.get("members",[]):
		if not id in ordered:ordered.append(id)
	for id in ordered:
		if not id in guild.get("members",[]):continue
		var actor:Dictionary=game.get_actor(str(id))
		if actor.is_empty() or Guild.guild_of(game,actor).get("id","")!=guild.get("id",""):continue
		if _qa_mass_presence(actor,true):roster.append(str(id))
		if roster.size()==30:break
	return roster

# Normal fixture-only wait for an actual guild's exact pending canonical
# noncombat reservation. Never clear a marker, assign the clock, invent
# a receipt, replace a job, or settle at a future time out of order.
func _qa_mass_drain(guild_id:String)->bool:
	if game.save_enabled or not game.activity_scheduler_enabled():return false
	var begin:int=Scheduler.now_ms(game)
	for _attempt in 32:
		var guild:Dictionary=Guild.get_guild(game,guild_id)
		if guild.is_empty():return false
		var lock_id:String=str(guild.get("pending_action",""))
		if lock_id.is_empty():return true
		var job:Dictionary=Scheduler.job(game,lock_id)
		var ctx:Dictionary=job.get("context",{})
		var owner_id:String=str(ctx.get("actor_id",""))
		var owner:Dictionary=game.get_actor(owner_id)
		var kind:String=str(job.get("kind",""))
		var due:int=int(job.get("due_ms",-1))
		var now:int=Scheduler.now_ms(game)
		var valid:bool=not job.is_empty() and job.get("id")==lock_id and job.get("status")=="timed" and job.get("category")=="noncombat" and kind in Guild.ACTION_KINDS and ctx.get("kind")==kind and guild_id in ctx.get("guild_ids",[]) and job.get("real_ids")==[owner_id] and not owner.is_empty() and owner.get("guild_pending_action")=={"job_id":lock_id,"digest":Worker.digest(ctx)} and job.get("duration_ms")==1000 and job.get("end_ms")==due and job.get("result")=={"interaction_units":1} and job.get("digest")==Worker.digest(job.get("result",{})) and due>=now and due-begin<=60000
		if not valid:
			printerr("QA_MASS_DRAIN_INVALID guild=",guild_id," job=",lock_id," owner=",owner_id," kind=",kind," status=",job.get("status")," due=",due," now=",now)
			return false
		var expected:Dictionary={"id":lock_id,"seq":job["seq"],"kind":kind,"end_ms":due,"digest":job["digest"]}
		if due>now:game._advance_world(Scheduler.to_minutes(due-now),false)
		else:
			var process:Dictionary=game.activity_process_due_until(now)
			if not process.get("ok",false):return false
		var receipts:int=0
		for receipt in Scheduler.ensure_data(game).get("receipts",[]):
			if receipt==expected:receipts+=1
		var actual_guild:Dictionary=Guild.get_guild(game,guild_id)
		var current_owner:Dictionary=game.get_actor(owner_id)
		var owner_marker:Dictionary=current_owner.get("guild_pending_action",{})
		var released:bool=not actual_guild.is_empty() and str(actual_guild.get("pending_action",""))!=lock_id and str(owner_marker.get("job_id",""))!=lock_id
		var complete:bool=receipts==1 and Scheduler.job(game,lock_id).is_empty() and Scheduler.now_ms(game)==due and released and str(game.activity_status().get("clock_error","")).is_empty()
		print("QA_MASS_DRAIN guild=",guild_id," job=",lock_id," owner=",owner_id," kind=",kind," due=",due," receipt=",receipts," released=",released," complete=",complete)
		if not complete:return false
	printerr("QA_MASS_DRAIN_LIMIT guild=",guild_id," start=",begin," now=",Scheduler.now_ms(game))
	return false

func _qa_mass_match(manual: bool) -> Dictionary:
	# Endgame-only QA fixture, not a naturally elapsed server outcome. The 60
	# units are distinct persistent real actors; level/energy prerequisites
	# are prepared for testing. The normal shared battle, damage, results,
	# guild roster and reward transaction run unchanged.
	if game.save_enabled or not game.activity_scheduler_enabled():
		return {"ok":false,"error":"QA: нужен изолированный канонический мир без сохранения."}
	# A deliberately bounded setup schedule in this disposable visual fixture.
	# Defer only *new* unrelated NPC decisions during roster assembly; retain
	# all current jobs, their exact due times, income and the guild services.
	# World._tick_timed rebuilds the actual decision queue from these fields;
	# existing reservations still settle through the normal canonical clock.
	var fixture_deadline:float=game.time_min+60.0
	for actual_npc in game.npcs:
		actual_npc["next_action"]=maxf(float(actual_npc.get("next_action",0.0)),fixture_deadline)
	print("QA_MASS_FIXTURE_SCHEDULE existing_npcs=",game.npcs.size()," new_decisions_after=",fixture_deadline," pending_jobs=",Scheduler.ensure_data(game).get("jobs",{}).size())
	if not bool(_qa_finish(game.guild_create("Стражи Рассвета", true)).get("ok", false)):
		return {"ok": false, "error": "Не создана тестовая гильдия."}
	var own: Dictionary = Guild.guild_of(game, game.player)
	var chief: Dictionary = {}
	for a in game.npcs:
		if str(a.get("guild_id", "")).is_empty() and int(a.get("gold", 0)) >= 200 and _qa_mass_presence(a,false):
			if bool(_qa_finish(Guild.create(game, a, "Легион Сумерек", true)).get("ok", false)) and not Guild.guild_of(game,a).is_empty():
				chief = a
				break
	if chief.is_empty(): return {"ok": false, "error": "Не создана вторая тестовая гильдия."}
	var enemy: Dictionary = Guild.guild_of(game, chief)
	for g in [own, enemy]: g["level"] = 9
	# A successful canonical schedule is not in itself proof of a policy:
	# require the settled actual guild state before attempting applications.
	if not _qa_mass_drain(str(own["id"])) or not _qa_mass_drain(str(enemy["id"])):
		return {"ok":false,"error":"QA: не завершена реальная гильдейская резервация перед политикой набора."}
	var enemy_policy:Dictionary=_qa_finish(Guild.set_recruit_policy(game, chief, 32, "mass", true, 1))
	var own_policy:Dictionary=_qa_finish(game.guild_set_recruit_policy(32, "mass", true, 1))
	for pair in [[own,own_policy],[enemy,enemy_policy]]:
		var actual_guild:Dictionary=pair[0]
		var policy:Dictionary=pair[1]
		var valid:bool=bool(policy.get("ok",false)) and Guild.capacity(actual_guild)>=32 and int(actual_guild.get("recruit_target",0))==32 and bool(actual_guild.get("open",false)) and str(actual_guild.get("strategy",""))=="mass"
		print("QA_MASS_POLICY guild=",actual_guild.get("id","")," valid=",valid," target=",actual_guild.get("recruit_target",-1)," open=",actual_guild.get("open",false)," reason=",policy.get("error",""))
		if not valid:return {"ok":false,"error":"QA: каноническая политика набора не подтверждена: "+str(policy.get("error",""))}
	var left:Array=_qa_mass_roster(own,"player")
	var right:Array=_qa_mass_roster(enemy,str(chief["id"]))
	var accepted:int=0
	var failures:Dictionary={}
	var attempted:Dictionary={}
	# Prefer genuinely online, unoccupied candidates. If those are
	# insufficient, the existing explicit fixture presence preparation
	# occurs BEFORE—not after—the real membership reservation.
	for online_only in [true,false]:
		for candidate in _qa_gear_candidates(online_only,0):
			if left.size()==30 and right.size()==30:break
			var npc:Dictionary=candidate["actor"]
			var id:String=str(npc.get("id",""))
			if attempted.has(id) or not Guild.guild_of(game,npc).is_empty():continue
			# A natural pending guild action owns its normal one-second
			# reservation; drain it before consuming another candidate.
			# Recompute both actual rosters after every legitimate settlement.
			if not _qa_mass_drain(str(own["id"])) or not _qa_mass_drain(str(enemy["id"])):
				return {"ok":false,"error":"QA: не завершена реальная резервация набора."}
			left=_qa_mass_roster(own,"player")
			right=_qa_mass_roster(enemy,str(chief["id"]))
			if left.size()==30 and right.size()==30:break
			var destination:Dictionary=own if left.size()<30 and (left.size()<=right.size() or right.size()==30) else enemy
			if not str(destination.get("pending_action","")).is_empty():
				if not _qa_mass_drain(str(destination["id"])):return {"ok":false,"error":"QA: не освобождена целевая гильдия."}
				left=_qa_mass_roster(own,"player")
				right=_qa_mass_roster(enemy,str(chief["id"]))
				if left.size()==30 and right.size()==30:break
				destination=own if left.size()<30 and (left.size()<=right.size() or right.size()==30) else enemy
				# A changed destination may have received a new legitimate
				# holder concurrently; leave candidate unconsumed.
				if not str(destination.get("pending_action","")).is_empty():continue
			# Revalidate the actual actor after advancing the real clock.
			if not Guild.guild_of(game,npc).is_empty() or not _qa_mass_presence(npc,not online_only):continue
			if int(destination.get("recruit_target",0))!=32 or not bool(destination.get("open",false)) or str(destination.get("strategy",""))!="mass":
				return {"ok":false,"error":"QA: каноническая политика набора изменилась."}
			if destination.get("members",[]).size()>=Guild.capacity(destination):continue
			attempted[id]=true
			var joined:Dictionary=_qa_finish(Guild.apply(game,npc,str(destination["id"])))
			if bool(joined.get("ok",false)) and str(npc.get("guild_id",""))==str(destination["id"]) and id in destination.get("members",[]):
				accepted+=1
			else:
				var reason:String=str(joined.get("error","no committed membership"))
				failures[reason]=int(failures.get(reason,0))+1
			left=_qa_mass_roster(own,"player")
			right=_qa_mass_roster(enemy,str(chief["id"]))
		if left.size()==30 and right.size()==30:break
		if not str(game.activity_status().get("clock_error","")).is_empty():break
	if not _qa_mass_drain(str(own["id"])) or not _qa_mass_drain(str(enemy["id"])):
		return {"ok":false,"error":"QA: не завершена реальная резервация перед массовым боем."}
	left=_qa_mass_roster(own,"player")
	right=_qa_mass_roster(enemy,str(chief["id"]))
	for actual_guild in [own,enemy]:
		if not str(actual_guild.get("pending_action","")).is_empty() or not str(actual_guild.get("pending_war","")).is_empty() or not str(actual_guild.get("pending_raid","")).is_empty():
			return {"ok":false,"error":"QA: перед боем осталась настоящая резервация гильдии."}
	var unique:Dictionary={}
	for id in left+right:unique[id]=true
	print("QA_MASS_RECRUIT actual_left=",left.size()," actual_right=",right.size()," unique=",unique.size()," committed_applications=",accepted," failures=",failures," clock=",game.activity_status().get("clock_error",""))
	if left.size()!=30 or right.size()!=30 or unique.size()!=60 or not "player" in left or not str(chief["id"]) in right:
		return {"ok":false,"error":"Не удалось собрать 60 постоянных акторов: %d+%d; %s"%[left.size(),right.size(),str(failures)]}
	# Explicit isolated endgame readiness fixture. Do not jump the live
	# canonical clock past other real pending jobs; only QA cooldown setup.
	for g in [own,enemy]:g["next_mass_war_at"]=game.time_min
	for id in left + right:
		var actor:Dictionary=game.get_actor(str(id))
		actor["level"]=20
		actor["energy"]=100.0
		actor["energy_time"]=game.time_min
		if not _qa_mass_presence(actor,true):return {"ok":false,"error":"QA: участник занят до начала боевого резерва: "+str(id)}
	# A durable manual test hero can survive multiple actual turns.
	if manual:game.player["level"]=40
	return _qa_finish(game.guild_mass_war(str(enemy["id"]),left,manual),manual)

