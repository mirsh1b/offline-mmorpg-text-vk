extends "res://tests/frontier_market_bag_logic_q01_qa.gd"
## Actual hero/inventory enhancement controls; controlled owned high-rank
## items use canonical stat recompute only in an isolated fixture. Real paid
## upgrades settle through the unchanged scheduler and durable receipt.

func _rank_fixture(slot:String,rarity:int,level:int,rank:int)->Dictionary:
	var item:Dictionary=_add_fixture(game.player,slot,rarity,level)
	if item.is_empty():return {}
	item.upgrade=rank;E._recompute_item(item)
	return item
func _next_copy(item:Dictionary)->Dictionary:
	var next:Dictionary=item.duplicate(true);next.upgrade=int(next.upgrade)+1;E._recompute_item(next);return next
func _item(id:String)->Dictionary:return E.find_item(game.player,id)
func _preview_matches(id:String)->bool:
	var item:Dictionary=_item(id);var expected:Dictionary=_next_copy(item);var quote:Dictionary=E.upgrade_preview(item)
	var panel:Control=tagged(ui.center,"inventory_upgrade_preview",id) as Control
	var gs:Label=tagged(ui.center,"upgrade_gs_preview",id) as Label
	var stat:Label=tagged(ui.center,"upgrade_stat_preview",id) as Label
	if panel==null or gs==null or stat==null:return false
	var exact:bool=contains_text(panel,"Цена %s зол. · шанс %s%%"%[ui._fmt(quote.cost),str(snappedf(float(quote.chance)*100.0,.1))]) and gs.text.contains("%s → %s"%[ui._fmt(E.gear_item_score(item)),ui._fmt(E.gear_item_score(expected))])
	var count:int=0
	for key in E.STAT_KEYS:
		var before:String=ui._stat_value(key,item.stats.get(key,0));var after:String=ui._stat_value(key,expected.stats.get(key,0))
		if before==after:continue
		count+=1
		var line:String=ui._stat_name(key)+" "+before+" → "+after
		exact=exact and stat.tooltip_text.contains(line)
	return exact and count>0
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":resolution=Vector2i(1600,900)
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	label="%dx%d enhancement quote"%[resolution.x,resolution.y]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_user_data_dir().begins_with(xdg+"/") and game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh isolated user data root"):_end();return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):_end();return
	game.save_path="user://rolling_q05_enhance_%d.save"%OS.get_process_id()
	if not check(game.create_character("Кузнец",0,"warrior","QA Enhance","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new seeded solo game"):_end();return
	game.set_speed(0);game.player.level=65
	var worn:Dictionary=_rank_fixture("ring",4,60,8)
	var risky:Dictionary=_rank_fixture("ring",5,65,7)
	var safe:Dictionary=_rank_fixture("weapon",3,60,2)
	var capped:Dictionary=_rank_fixture("helmet",4,60,E.MAX_UPGRADE)
	if not check(not worn.is_empty() and not risky.is_empty() and not safe.is_empty() and not capped.is_empty() and E.equip(game.player,worn.id).get("ok",false),"controlled actual owned high-rank items plus worn ring"):_end();return
	var worn_id:String=worn.id;var risky_id:String=risky.id;var safe_id:String=safe.id;var capped_id:String=capped.id
	var risk_quote:Dictionary=E.upgrade_preview(risky);var worn_quote:Dictionary=E.upgrade_preview(worn)
	game.player.gold=mini(int(risk_quote.cost),int(worn_quote.cost))-1
	game.save_enabled=true
	if not check(game.save_game(),"actual isolated initial commit"):_end();return
	root.borderless=true;root.size=resolution;root.position=Vector2i.ZERO
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	var initial:Dictionary=_journal()
	if not await press(ui.nav_buttons.get("hero"),"enter actual equipped hero"):_end();return
	var worn_button:Button=tagged(ui.center,"upgrade_item_id",worn_id) as Button
	var shortage:Label=tagged(ui.center,"hero_upgrade_shortfall",worn_id) as Label
	var clip:Rect2=ui.center_scroll.get_global_rect()
	if not check(worn_button!=null and worn_button.disabled and shortage!=null and shortage.text.contains(ui._fmt(int(worn_quote.cost)-int(game.player.gold))) and clip.grow(1).encloses(shortage.get_global_rect()) and worn_button.tooltip_text.contains("ГС предмета при успехе") and worn_button.tooltip_text.contains("шанс "+str(snappedf(float(worn_quote.chance)*100.0,.1))+"%"),"visible exact worn gold shortfall plus canonical chance and stat tooltip"):_end();return
	await _raw("01-hero-shortfall")
	if not await press(tagged(ui.center,"hero_bag_slot","ring") as Button,"find actual ring alternatives") or not await press(tagged(ui.center,"inventory_item_id",risky_id) as Button,"inspect risky ring"):_end();return
	var risk_button:Button=tagged(ui.center,"upgrade_item_id",risky_id) as Button
	var wallet:Label=tagged(ui.center,"upgrade_wallet_state",risky_id) as Label
	if not check(risk_button!=null and risk_button.disabled and _preview_matches(risky_id) and wallet!=null and wallet.text.contains("Не хватает "+ui._fmt(int(risk_quote.cost)-int(game.player.gold))) and tagged(ui.center,"upgrade_failure_note",risky_id)!=null and contains_text(ui.center,"предмет и прежняя заточка сохраняются") and contains_text(ui.center,ui._fmt(risk_quote.expected_gold)) and _journal()==initial,"exact risky preview, expected cost and safe failure, no actor/RNG mutation"):_end();return
	await _raw("02-risky-bag-exact-preview")
	if not await press(find_button(ui.center,"Сбросить фильтр"),"clear contextual ring filter") or not await press(tagged(ui.center,"inventory_item_id",capped_id) as Button,"inspect max rank item"):_end();return
	var cap_button:Button=tagged(ui.center,"upgrade_item_id",capped_id) as Button
	if not check(cap_button!=null and cap_button.disabled and tagged(ui.center,"inventory_upgrade_preview",capped_id)==null and contains_text(ui.center,"Максимальное улучшение"),"max rank has no fictitious next quote"):_end();return
	if not await press(tagged(ui.center,"inventory_item_id",safe_id) as Button,"inspect guaranteed rank"):_end();return
	var safe_quote:Dictionary=E.upgrade_preview(_item(safe_id));var expected:Dictionary=_next_copy(_item(safe_id));var before_gold:int=game.player.gold
	var safe_button:Button=tagged(ui.center,"upgrade_item_id",safe_id) as Button
	if not check(_preview_matches(safe_id) and safe_button!=null and not safe_button.disabled and tagged(ui.center,"upgrade_failure_note",safe_id)==null and contains_text(ui.center,"После попытки: "+ui._fmt(before_gold-int(safe_quote.cost))) and _journal()==initial,"guaranteed canonical quote, exact balance after attempt, no fake risk or mutation"):_end();return
	if not await press(safe_button,"perform real guaranteed upgrade"):_end();return
	var safe_job:Dictionary=_job("upgrade")
	if safe_job.is_empty() or not check(safe_job.context.args.item_id==safe_id and int(game.player.gold)==before_gold-int(safe_quote.cost) and int(_item(safe_id).upgrade)==int(safe_quote.rank_before),"exact price reserved, no premature stats") or not _advance(int(safe_job.end_ms)):_end();return
	if not check(_item(safe_id).upgrade==expected.upgrade and _item(safe_id).stats==expected.stats and E.gear_item_score(_item(safe_id))==E.gear_item_score(expected) and _receipt(safe_job.id,"upgrade"),"real guaranteed result matches exact preview stat values and GS"):_end();return
	# Explicit controlled late wallet credit for one affordable high-rank
	# test. The next click and actual stochastic outcome are not simulated.
	game.player.gold=int(risk_quote.cost)+123
	ui._render_center();await frames(3)
	if not await press(tagged(ui.center,"inventory_item_id",risky_id) as Button,"inspect affordable risky item"):_end();return
	var before:Dictionary=_item(risky_id).duplicate(true);expected=_next_copy(before)
	var state:Dictionary=_journal()
	if not check(_preview_matches(risky_id) and contains_text(ui.center,"После попытки: 123") and not (tagged(ui.center,"upgrade_item_id",risky_id) as Button).disabled and _journal()==state,"same exact risky quote becomes affordable; preview remains read-only"):_end();return
	await _raw("03-risky-affordable-quote")
	if not await press(tagged(ui.center,"upgrade_item_id",risky_id) as Button,"perform real risky upgrade"):_end();return
	var risk_job:Dictionary=_job("upgrade")
	if risk_job.is_empty() or not check(risk_job.context.args.item_id==risky_id and int(game.player.gold)==123 and _item(risky_id)==before,"actual paid reservation still preserves item") or not _advance(int(risk_job.end_ms)):_end();return
	var actual:Dictionary=_item(risky_id)
	var success:bool=int(actual.upgrade)==int(expected.upgrade)
	check(not actual.is_empty() and (actual==before or (success and actual.stats==expected.stats)) and _receipt(risk_job.id,"upgrade"),"real risky result either exact improvement or exact retained prior item")
	print("RISKY_OUTCOME success=",success," previous=",before.upgrade," actual=",actual.upgrade," cost=",risk_quote.cost," chance=",risk_quote.chance)
	var snapshot:Dictionary=_journal()
	check(game.save_game() and game.load_game(false) and _journal()==snapshot and _receipt(safe_job.id,"upgrade") and _receipt(risk_job.id,"upgrade"),"exact durable reload, two receipts")
	_end()
