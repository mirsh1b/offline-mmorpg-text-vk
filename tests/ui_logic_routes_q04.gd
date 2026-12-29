extends "res://tests/beta11_native_visual_qa.gd"
## Focused real Main route audit. --mode=f2p|small; optional native --capture-dir
## Never run on an existing save. All membership transitions use real rules.
var fixture_mode:="f2p"
var use_pixels:=false
const GuildRules=preload("res://scripts/guilds.gd")
const PartyRules=preload("res://scripts/parties.gd")
const LockRules=preload("res://scripts/group_activity_lock.gd")
const NAV_ROUTES=["city","hero","inventory","dungeon","tower","arena","boss","shop","auction","packs","donation","vip","ranking","guilds","seasons","party","chat"]

func _capture(id:String)->void:
	if use_pixels:await _raw(fixture_mode+"_"+id)

func route_buttons(method:String)->Array:
	return metanodes(ui.center,"timed_action").filter(func(n):return n is Button and n.get_meta("timed_action")==method)

func stage_button(stage:int)->Button:
	for n in metanodes(ui.center,"dungeon_party_stage"):
		if n.get_meta("dungeon_party_stage")==stage:return n
	return null

func _nav_layout()->void:
	var bounds:=root.get_visible_rect()
	var shell_rect:Rect2=ui.shell_nav.get_global_rect()
	check(bounds.grow(1).encloses(shell_rect),"navigation fits actual logical viewport "+str(shell_rect)+" / "+str(bounds))
	check(ui.nav_buttons.size()==NAV_ROUTES.size(),"all 17 actual routes available")
	var prior:Array[Rect2]=[]
	for key in NAV_ROUTES:
		var b:Button=ui.nav_buttons.get(key)
		if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"reachable navigation "+key):continue
		var r:=b.get_global_rect()
		check(shell_rect.grow(1).encloses(r) and prior.all(func(x):return not x.intersects(r)),"non-overlapping tab "+key)
		var font:Font=b.get_theme_font("font")
		var txt_width:=font.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x
		check(txt_width<=r.size.x-4,"tab text fits "+key+" "+str(txt_width)+"/"+str(r.size.x))
		prior.append(r)

func _trade()->void:
	check(ui.nav_buttons.shop.text=="Лавка" and ui.nav_buttons.donation.text=="Донат","separate labelled routes")
	if await _nav("city"):
		var tiles:=metanodes(ui.center,"city_activity_route").filter(func(x):return x.get_meta("city_activity_route")=="shop")
		if check(tiles.size()==1,"one specific city gold shop tile"):
			await press(tiles[0],"actual city gold-shop tile")
			check(ui.current_tab=="shop","city opens gold-only shop")
	if await _nav("shop"):
		check(metanodes(ui.center,"premium_shop_gear").size()==B11Economy.shop_catalog(game.player).size() and route_buttons("buy_gear").size()==7,"all actual seven canonical gold slots")
		check(metanodes(ui.center,"premium_crystal_offer").is_empty() and route_buttons("buy_crystals").is_empty(),"none of donor catalogue/actions in gold shop")
		await _capture("shop")
		var a:=find_button(ui.center,"Открыть аукцион")
		if await press(a,"actual gold-shop auction link"):check(ui.current_tab=="auction","gold player link is auction")
	if await _nav("donation"):
		check(metanodes(ui.center,"premium_crystal_offer").size()==B11Economy.crystal_offers().size() and route_buttons("buy_crystals").size()==16,"complete exact eight virtual crystal offers")
		check(metanodes(ui.center,"premium_shop_gear").is_empty() and route_buttons("buy_gear").is_empty(),"no gold gear or purchase in donation")
		var options:=route_buttons("buy_crystals")
		var enabled:int=options.filter(func(x):return not x.disabled).size()
		check(enabled==0 if fixture_mode=="f2p" else enabled>0 and enabled<options.size(),"actual virtual wallet controls "+str(enabled)+"/16 "+fixture_mode)
		await _capture("donation")
		if await press(find_button(ui.center,"Зал VIP"),"actual donation VIP link"):
			check(ui.current_tab=="vip","VIP opens separate page")
			await _capture("vip")
			if await press(find_button(ui.center,"Донат · наборы кристаллов"),"actual VIP donation link"):check(ui.current_tab=="donation","VIP returns to crystal-only route")

func _before_digest()->String:
	return W.digest([game.player,game.parties,game.guilds,game.rng.state,game.activity_data.jobs])

func _home_context()->void:
	if await _nav("city"):
		check(ui.city_party_button.text=="Найти отряд" and ui.city_guild_button.text=="Найти гильдию","new hero true find shortcuts")
		if await press(find_button(ui.center,"Рейтинг доната"),"actual city donor rank"):
			check(ui.ranking_by=="donated","donor ranking context")
			if await _nav("city") and await press(find_button(ui,"Топ"),"actual city Elo top after donor rank"):
				check(ui.current_tab=="ranking" and ui.ranking_by=="rating" and ui.ranking_query.is_empty(),"city Elo top selects matching metric")
	if await _nav("guilds"):
		var rows:=metanodes(ui.center,"guild_directory_row")
		if not rows.is_empty() and await press(find_button(rows[0],"Открыть состав"),"actual public roster"):
			check(not ui.guild_ui.public_guild_id.is_empty(),"public roster actually opened")
			if await _nav("city") and await press(ui.city_guild_button,"actual find-guild from city"):
				check(ui.current_tab=="guilds" and ui.guild_ui.public_guild_id.is_empty(),"city guild shortcut returns true directory, not last roster")
	if await _nav("arena") and await press(find_button(ui.center,"Все сражения арены"),"actual arena history"):
		check(ui.current_tab=="history" and ui.history_filter=="arena" and ui.nav_buttons.arena.button_pressed,"arena history stays selected")
		if await press(find_button(ui.center,"‹ К арене"),"actual arena history back"):check(ui.current_tab=="arena" and ui.arena_ui.mode==1,"returns same arena view")

func _read_only_dungeon()->void:
	if not await _nav("dungeon"):return
	var before:=_before_digest()
	var first:=stage_button(1);var blocked:=stage_button(2)
	check(first!=null and not first.disabled and blocked!=null and blocked.disabled,"actual only available beginner stage/group CTA, next stage locked")
	if blocked!=null:
		var fired:=[0];blocked.pressed.connect(func():fired[0]+=1,CONNECT_ONE_SHOT)
		await _pointer_at(blocked)
		check(fired[0]==0 and ui.current_tab=="dungeon","actual click on locked group cannot open/mutate")
	if await press(first,"actual first unlocked stage group"):
		check(ui.current_tab=="party","actual route opened; no stale goal_id error")
		var pick:OptionButton=_control_meta(ui.center,"party_create_goal") as OptionButton
		check(is_instance_valid(pick) and pick.get_item_metadata(pick.selected)==[0,1,"normal"] and ui.party_ui.create_goal==[0,1,"normal"],"true explicit target on fresh party draft")
		check(before==_before_digest(),"no party created/energy/job/RNG changed from navigation")
		await _capture("party-draft")

func _settle_ticket(ticket:Dictionary)->bool:
	if not check(ticket.get("ok",false),"canonical membership action: "+str(ticket.get("error",""))):return false
	if not ticket.has("job_id"):return true
	var id:String=str(ticket.job_id)
	for i in 16:
		if S.job(game,id).is_empty():return true
		var due:int=S.next_due_ms(game)
		if due<0 or not game.activity_process_due_until(due).get("ok",false):break
		await frames(2)
	return check(false,"real group reservation settles "+id)

func _membership()->void:
	# Bounded synthetic progression fixture to select a genuinely different,
	# rules-allowed goal. Membership itself is canonical, not injected.
	game.player["level"]=5;game.player["progress"][ui.Combat.progress_key("normal",0)]=1
	if not await _settle_ticket(game.party_create("Проверка отряда",true,3)):return
	var actual_party:=PartyRules.party_of(game,game.player)
	if not check(not actual_party.is_empty() and actual_party.get("leader_id")=="player","actual settled self-led party exists"):return
	var pid:=str(actual_party.id)
	if await _nav("city"):
		check(ui.city_party_button.text=="Мой отряд","true leader city shortcut")
		if await press(ui.city_party_button,"actual my-party city"):
			check(ui.current_tab=="party","opens real own group")
	if await _nav("dungeon"):
		var before:=_before_digest()
		var old_goal:=[int(actual_party.dungeon_id),int(actual_party.stage),str(actual_party.difficulty)]
		var wanted:int=2 if old_goal==[0,1,"normal"] else 1
		var button:=stage_button(wanted)
		if await press(button,"leader route to genuine different unlocked stage"):
			var edit:OptionButton=_control_meta(ui.center,"party_edit_goal") as OptionButton
			check(ui.current_tab=="party" and edit!=null and edit.get_item_metadata(edit.selected)==[0,wanted,"normal"],"selected real leader edit draft")
			check(ui.party_ui.edit_dirty and _before_digest()==before,"no implicit application: exact party/actor/jobs/RNG unchanged")
			await _capture("party-leader-draft")
	# Canonical helper join and player leave transfer leadership naturally.
	var npc:Dictionary={}
	for a in game.npcs:
		if str(a.get("party_id","")).is_empty() and PartyRules._gate(a,str(actual_party.difficulty),int(actual_party.dungeon_id),int(actual_party.stage)).is_empty():
			npc=a;break
	if npc.is_empty():
		# Explicit eligibility fixture; the real join checks still control admission.
		npc=game.npcs[0];npc["level"]=5;npc["progress"]=game.player["progress"].duplicate(true)
	npc["online"]=true;npc["session_end"]=float(game.time_min)+180.0;npc["break_until"]=0.0;npc["energy"]=100.0;npc["energy_time"]=float(game.time_min)
	S.transition_presence(game,str(npc.id),true)
	if not await _settle_ticket(PartyRules.join(game,npc,pid)):return
	if not await _settle_ticket(game.party_leave()):return
	if not await _settle_ticket(game.party_join(pid)):return
	actual_party=PartyRules.party_of(game,game.player)
	if not check(actual_party.get("leader_id","")!= "player" and actual_party.get("id","")==pid,"canonical remaining NPC genuinely leads"):return
	if await _nav("dungeon"):
		var before:=_before_digest()
		var b:=stage_button(1)
		check(b!=null and b.text=="Мой отряд","member CTA doesn't falsely offer target editing")
		if await press(b,"actual member dungeon shortcut"):
			check(ui.current_tab=="party" and _control_meta(ui.center,"party_edit_goal")==null and _before_digest()==before,"member route does not change others' target or queue job")
			await _capture("party-member")

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):fixture_mode=arg.trim_prefix("--mode=")
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
	use_pixels=not capture_dir.is_empty()
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and xdg.contains("shell-q04-data-") and ProjectSettings.globalize_path("user://").begins_with(xdg+"/"),"isolated test data"):quit(2);return
	if not check(fixture_mode in ["f2p","small"] and (not use_pixels or DisplayServer.get_name()!="headless" and source_sha.length()==40 and capture_dir.is_absolute_path()),"native evidence guard"):quit(2);return
	if use_pixels:DirAccess.make_dir_recursive_absolute(capture_dir)
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false;game.save_path="user://q04_ui_logic_routes.save"
	root.borderless=true;root.size=Vector2i(1920,1080)
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and game.create_character("Дозорный" if fixture_mode=="f2p" else "Странник",0,"warrior","Рубеж",fixture_mode,928137).get("ok",false),"actual newly seeded world"):quit(2);return
	game.set_speed(0);ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(6);ui._close_modal()
	if fixture_mode=="f2p":
		await _resize(Vector2i(1920,1080));await _read_only_dungeon();await _home_context()
	for size in [Vector2i(1920,1080),Vector2i(1600,900),Vector2i(1024,768)]:
		await _resize(size);await _nav_layout()
		var before:=_before_digest()
		await _trade()
		check(_before_digest()==before,"trade navigation only, no real spending/side effects")
		if fixture_mode=="f2p":
			for tab in NAV_ROUTES:
				if await _nav(tab):
					check(ui.center.get_child_count()>0,"nonempty real page "+tab)
					if tab in ["city","dungeon"]:await _capture(tab)
	if fixture_mode=="f2p":
		await _resize(Vector2i(1600,900));await _membership()
	print("Q04_LOGIC_ROUTES mode=",fixture_mode," source=",source_sha," checks=",checks," failures=",failures," clicks=",clicks," original_pngs=",image_count)
	quit(0 if failures==0 else 1)
