extends "res://tests/beta11_native_visual_qa.gd"
## Focused source/route proof. No screenshots or real user save. The independent
## native two-resolution audit captures the actual views, not this headless test.
const HubSkin:=preload("res://scripts/frontier_activity_skin.gd")
func _run() -> void:
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and xdg.contains("frontier-q04-") and OS.get_user_data_dir().begins_with(xdg+"/"),"isolated QA data only"):quit(2);return
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://frontier_q04_routes.save"
	if not check(game.player.is_empty() and game.create_character("Дозорный",0,"warrior","Рубеж","f2p",928137).get("ok",false),"new seeded F2P world"):quit(2);return
	game.set_speed(0);root.size=Vector2i(1600,900);ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	var pid:=str(game.player.id);var before_jobs:int=game.activity_data.jobs.size()
	var before_energy:int=int(game.player.energy)
	var cycle:Dictionary=game.boss_status()
	if await _nav("city"):
		check(is_instance_valid(ui.city_boss) and ui.city_boss.get_meta("cycle_image").texture!=null,"canonical boss art actually bound")
		var level:int=int(cycle.get("level" if cycle.get("active",false) else "next_level",0))
		check(ui.city_boss.get_meta("cycle_image").get_meta("level")==level,"current displayed event level from canonical clock")
		for pair in [[ui.city_boss,"Событие","boss"],[ui.city_daily,"Посмотреть","vip"],[ui.city_chest,"Открыть","packs"],[ui.city_crystals,"Сражаться","dungeon"]]:
			if ui.current_tab!="city":await _nav("city")
			var name:=str(pair[1]);var action:=find_button(ui.center,name)
			if await press(action,"actual daily journal "+name):check(ui.current_tab==pair[2],"correct journal destination "+name)
	var expected:=["forest","mine","crypt","volcano","dragon"]
	var dims: Array=[Vector2i(1920,1080),Vector2i(1600,900)]
	for mode in ["normal","elite","heroic"]:
		var catalog:Array=ui.Combat.dungeons(mode)
		check(catalog.size()==5,"current authored regions "+mode)
		for index in catalog.size():check(HubSkin.land_scene(catalog[index])==expected[index],"canonical region "+str(index)+" "+mode)
	for res in dims:
		root.size=res;await frames(3)
		if await _nav("dungeon"):
			var catalog:Array=ui.Combat.dungeons()
			for i in catalog.size():
				var land:Dictionary=catalog[i];var land_name:=str(land.name)
				if await press(find_button(ui.center,land_name),"choose true region "+land_name):
					var banners:=metanodes(ui.center,"dungeon_region")
					check(banners.size()==1 and banners[0].get_meta("dungeon_region")==expected[i],"selected actual scene "+land_name)
					var stages:=metanodes(ui.center,"campaign_stage");check(stages.size()==land.stages.size(),"all canonical stages "+land_name)
					var keys:Array=stages.map(func(stage):return stage.get_meta("campaign_stage"))
					check(keys==[1,2,3,4],"ordered actual stage ids "+land_name)
					var combat_buttons:=metanodes(ui.center,"timed_action").filter(func(n):return n is Button and n.get_meta("timed_action")=="player_dungeon")
					check(combat_buttons.size()==4 and combat_buttons.filter(func(n):return not n.disabled).size()==(1 if i==0 else 0),"real level/availability "+land_name)
		if await _nav("tower"):
			var art:=metanodes(ui.center,"tower_encounter_art")
			check(art.size()==1 and art[0].get_meta("tower_encounter_art")==ui.Combat.tower_enemy(1).art_variant,"current true guardian")
			check(find_button(ui.center,"Испытать силу · 15 эн.")!=null and not find_button(ui.center,"Испытать силу · 15 эн.").disabled,"valid next encounter retained")
			check(find_button(ui.center,"Получить")==null,"no unearned milestone actions")
	check(pid==str(game.player.id) and before_jobs==game.activity_data.jobs.size() and before_energy==int(game.player.energy),"inspection changed no jobs, identity or energy")
	print("Q04_HUB_ROUTES checks=",checks," failures=",failures," viewport_clicks=",clicks)
	quit(0 if failures==0 else 1)
