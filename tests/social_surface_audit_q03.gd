extends "res://tests/beta9_manual_choice_c02_qa.gd"
## Real isolated Main layout audit; no user saves, no invented rows. Checks
## mounted screens at normal native logical viewport dimensions, including
## horizontally clipped controls (center scroll disables horizontal scroll).
var _strict:bool=false
var _reports:Array[Dictionary]=[]
var _baseline_digest:String=""

func _initialize()->void:
	_strict="--strict" in OS.get_cmdline_user_args()
	super._initialize()

func _cover(node:Node,clip:Rect2,out:Array[Dictionary])->void:
	if node is Control and node.is_visible_in_tree() and (node is BaseButton or node is LineEdit or node is OptionButton):
		var rect:Rect2=node.get_global_rect()
		if rect.position.x<clip.position.x-1.0 or rect.end.x>clip.end.x+1.0:
			out.append({"node":str(node.name),"text":str(node.get("text")) if "text" in node else "","rect":str(rect)})
	for child in node.get_children():_cover(child,clip,out)

func _collect_meta(node:Node,key:String)->Array[Control]:
	var result:Array[Control]=[]
	if node is Control and node.is_visible_in_tree() and node.has_meta(key):result.append(node)
	for child in node.get_children():result.append_array(_collect_meta(child,key))
	return result

func _measure(label:String)->void:
	await frames(4)
	var bounds:Rect2=ui.center_scroll.get_global_rect()
	var rect:Rect2=ui.center.get_global_rect()
	var min_width:float=ui.center.get_combined_minimum_size().x
	var overflow:Array[Dictionary]=[]
	_cover(ui.center,bounds,overflow)
	var valid:bool=rect.end.x<=bounds.end.x+1.0 and min_width<=bounds.size.x+1.0 and overflow.is_empty()
	var detail:Dictionary={"screen":label,"size":str(root.size),"logical":str(root.get_visible_rect().size),"scroll":str(bounds),"center":str(rect),"min_width":min_width,"buttons_outside":overflow,"ok":valid}
	_reports.append(detail)
	print("Q03_SOCIAL ",JSON.stringify(detail))
	if _strict:ck(valid,"actual no-horizontal-scroll screen "+label)

func _rank_expected(a:Dictionary,key:String)->String:
	match key:
		"season_rating":return ui._fmt(a.get("season",{}).get("rating",1000))
		"gear_score":return ui._fmt(ui._gear_score(a))
		"power":return ui._fmt(ui._stat_power(a))
		"donated":return ui._fmt(a.get("donated",0))+" ₽"
		"rating":return ui._fmt(a.get("rating",1000))
		_:return ui._fmt(a.get(key,0))

func _rank_checks()->bool:
	var before:String=Worker.digest([game.player,game.guilds,game.parties,game.chat,game.rng.state])
	for spec in [["rating","Арена"],["season_rating","Сезон"],["gear_score","ГС"],["power","Мощь"],["level","Уровень"],["donated","Донат"],["vip","VIP"],["wins","Победы"]]:
		var key:String=spec[0]
		if not await pointer(find_button(ui.center,spec[1])):return false
		var board:Array=game.leaderboard(key,game.npcs.size()+1)
		var rows:Array[Control]=_collect_meta(ui.center,"rank_actor_id")
		if not ck(ui.ranking_by==key and rows.size()==ui.RANK_PAGE_SIZE,"real selected metric and first-page count "+key):return false
		for i in rows.size():
			var actor:Dictionary=board[i];var row:Control=rows[i]
			var values:Array[Control]=_collect_meta(row,"rank_metric_key")
			var id:String=str(actor.id)
			if not ck(row.get_meta("rank_actor_id")==id and row.get_meta("rank_place")==i+1 and values.size()==1 and values[0].get_meta("rank_metric_key")==key and values[0].text==_rank_expected(actor,key) and find_meta(row,"rank_history_id",id)!=null and find_button(row,"Профиль")!=null,"exact canonical row metric/rank/identity "+key+" #"+str(i+1)):return false
		await _measure("ranking-metric-"+key)
	if not await pointer(find_button(ui.center,"Арена")):return false
	var npc:Dictionary=game.npcs[0]
	var search:LineEdit=null
	for child in ui.center.find_children("*","LineEdit",true,false):
		if child.placeholder_text=="Поиск по нику":search=child;break
	if not ck(is_instance_valid(search),"native rank search"):return false
	search.text=str(npc.nick)
	if not await pointer(find_button(ui.center,"Найти")):return false
	var row:Control=find_meta(ui.center,"rank_actor_id",str(npc.id))
	if not ck(is_instance_valid(row),"actual filtered rank row"):return false
	if not await pointer(find_meta(row,"rank_history_id",str(npc.id))):return false
	if not ck(ui.current_tab=="history" and ui.history_actor_id==str(npc.id) and ui.history_filter=="arena","direct real ranking history exact actor and arena filter"):return false
	if not await pointer(find_button(ui.center,"Профиль")):return false
	if not ck(ui.current_tab=="profile" and ui.selected_profile==str(npc.id) and ui.profile_return=="ranking","history owner is exact actor and ranking return preserved"):return false
	if not await pointer(find_button(ui.center,"‹ Рейтинг")):return false
	if not ck(ui.current_tab=="ranking" and ui.ranking_query==str(npc.nick) and find_meta(ui.center,"rank_actor_id",str(npc.id))!=null,"real return to original ranking search"):return false
	if not await pointer(find_button(ui.center,"Сброс")):return false
	return ck(Worker.digest([game.player,game.guilds,game.parties,game.chat,game.rng.state])==before,"rank metric/filter/profile/history routes read-only")

func _actual_nav(tab:String)->bool:
	var b:Button=ui.nav_buttons.get(tab)
	if is_instance_valid(b):return await pointer(b)
	if tab=="calendar":
		var calendar:Control=ui.header_labels.get("calendar")
		if is_instance_valid(calendar):return await pointer(calendar)
		ui._go(tab);await frames(3);return ck(ui.current_tab==tab,"actual Main route "+tab)
	return false

func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(xdg.is_absolute_path() and OS.get_environment("RUBEZH_SOLO_QA_XDG")==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated test data namespace"):stop();return
	Engine.max_fps=60
	root.size=Vector2i(1920,1080)
	game=root.get_node_or_null("Game")
	if not ck(game!=null and game.player.is_empty() and root.get_node_or_null("CoopSession")==null,"fresh standalone Game"):stop();return
	game.set_process(false);game.activity_worker_count=1;game.save_enabled=false;game.save_path="user://q03-social-audit.save"
	if not ck(not FileAccess.file_exists(game.save_path) and game.create_character("QA Социальный Рубеж",0,"warrior","QA Social World","f2p",809217).get("ok",false) and game.npcs.size()==1000,"actual new isolated 1000 NPC world"):stop();return
	game.set_speed(0)
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):stop();return
	await frames(8);ui=current_scene
	if not ck(is_instance_valid(ui) and is_instance_valid(ui.center),"actual Main controls"):stop();return
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:
		root.size=size;await frames(5)
		for tab in ["guilds","party","chat","calendar","ranking","seasons"]:
			if not await _actual_nav(tab):stop();return
			await _measure(tab+"-default")
			if tab=="ranking":
				if _strict and not await _rank_checks():stop();return
				if not await pointer(find_button(ui.center,"Портреты")):stop();return
				await _measure("ranking-portraits")
				if not await pointer(find_button(ui.center,"Таблица")):stop();return
	# Existing actual Game creates real leadership/party state, for sections
	# that aren't reachable in a character's empty guild/party view.
	fixture(game.player);game.player.gold=maxi(1000,int(game.player.gold));game.player.level=12
	if not await social(game.guild_create("QA Guild Social",true)):stop();return
	if not await social(game.party_create("QA Party Social",true,4)):stop();return
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:
		root.size=size;await frames(5)
		if not await _actual_nav("party"):stop();return
		await _measure("own-party-leader")
		if not await _actual_nav("guilds"):stop();return
		for title in ["Состав","Карьера","Набор и заявки","Тактика","Боссы и рейды","Войны","Казна и трофеи","Календарь","Хроника и отчёты"]:
			var b:Button=find_button(ui.center,title)
			if not is_instance_valid(b):continue
			if not await pointer(b):stop();return
			await _measure("own-guild-"+title)
	if not ck(not FileAccess.file_exists(game.save_path),"no QA/user save written"):stop();return
	var bad:int=_reports.filter(func(r):return not r.ok).size()
	print("Q03_SOCIAL_AUDIT screens=",_reports.size()," overflow=",bad," checks=",checks," errors=",failures)
	stop()
