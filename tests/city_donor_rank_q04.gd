extends "res://tests/beta11_native_visual_qa.gd"
## Real new world and economy commits on a synthetic fixture only. City display
## must never show a potential budget as actual donor spending.
var pixels:=false
func donors()->Array:
	return metanodes(ui.city_donors,"city_donor_actor").map(func(x):return str(x.get_meta("city_donor_actor")))
func refresh_donors()->void:
	ui._refresh_city();await frames(4)
func spend(actor:Dictionary,offer:Dictionary)->bool:
	var before:=int(actor.get("donated",0))
	var paid:=int(offer.price)
	var result:=B11Economy.buy_crystals(actor,str(offer.id),1)
	return check(result.get("ok",false) and int(actor.donated)==before+paid and result.get("virtual_only",false),"canonical actual virtual purchase "+str(actor.id)+" "+str(paid))
func snap(id:String)->void:
	if pixels:await _raw(id)
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
	pixels=not capture_dir.is_empty()
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and xdg.contains("shell-q04-data-") and ProjectSettings.globalize_path("user://").begins_with(xdg+"/"),"isolated test data"):quit(2);return
	if not check(not pixels or DisplayServer.get_name()!="headless" and source_sha.length()==40 and capture_dir.is_absolute_path(),"native source and display guard"):quit(2);return
	if pixels:DirAccess.make_dir_recursive_absolute(capture_dir)
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false;game.save_path="user://q04_city_donors.save"
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and game.create_character("Дозорный",0,"warrior","Рубеж","small",928137).get("ok",false),"actual newly seeded small donor world"):quit(2);return
	game.set_speed(0);root.borderless=true;root.size=Vector2i(1600,900)
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(6);ui._close_modal();await _resize(Vector2i(1600,900))
	check(game.npcs.size()==1000 and game.npcs.all(func(n):return int(n.get("donated",0))==0) and int(game.player.donated)==0,"seed has no actual spend, even actual positive budgets")
	check(donors().is_empty() and metanodes(ui.city_donors,"city_donor_empty").size()==1,"truthful no-spend city instead of zero-wallet leaders")
	await snap("city-zero-actual-spend")
	if await press(find_button(ui.center,"Рейтинг доната"),"actual ranking link when empty"):
		check(ui.current_tab=="ranking" and ui.ranking_by=="donated","ranking still opens correctly")
		await _nav("city")
	var npcs:Array=game.npcs.duplicate()
	npcs.sort_custom(func(a,b):return str(a.id)<str(b.id))
	var a:Dictionary=npcs[0];var b:Dictionary=npcs[1];var c:Dictionary=npcs[2]
	var offers:Array=B11Economy.crystal_offers()
	# Controlled QA wallets deliberately reverse equal contributors' available
	# budget order. The actual Economy purchase function computes every spend.
	a.budget=int(offers[0].price)+20;b.budget=100000;c.budget=100000
	check(spend(a,offers[0]) and spend(b,offers[0]),"same paid amount from two real actors")
	await refresh_donors()
	check(donors()==[str(a.id),str(b.id)] and metanodes(ui.city_donors,"city_donor_empty").is_empty(),"stable canonical ties disregard greater unspent virtual budget")
	a.budget=999999;b.budget=1
	await refresh_donors()
	check(donors()==[str(a.id),str(b.id)],"unspent budget changes cannot reorder widget")
	check(spend(c,offers[1]) and spend(game.player,offers[2]),"two real larger purchases")
	await refresh_donors()
	var expected:Array=game.leaderboard("donated",game.npcs.size()+1).filter(func(x):return int(x.get("donated",0))>0).slice(0,3).map(func(x):return str(x.get("id","")))
	check(expected==["player",str(c.id),str(a.id)] and donors()==expected,"top three equal real canonical spending ranking, excludes zero")
	check(not contains_text(ui.city_donors,"Бюджет"),"city pills communicate actual spend, not potential wallet")
	await snap("city-positive-actual-spend")
	print("Q04_CITY_DONORS source=",source_sha," checks=",checks," failures=",failures," clicks=",clicks," originals=",image_count)
	quit(0 if failures==0 else 1)
