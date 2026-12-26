extends SceneTree
# Real Godot layout and interaction QA. Run using an isolated XDG/user
# data directory; optional captures require a live renderer and are never
# manufactured from a headless viewport.
const Guild=preload("res://scripts/guilds.gd")
const VISITS=["city","calendar","hero","inventory","dungeon","tower","arena","boss","packs","shop","vip","ranking","guilds","auction","seasons","party","chat","chronicle","collection","wardrobe","profile","history","stats"]
var ui
var game
var failures:int=0
var checks:int=0
var capture_dir=""
var capture_size=""

func _initialize()->void:
	call_deferred("run")

func check(condition:bool,message:String)->void:
	checks+=1
	if not condition:
		failures+=1
		push_error(message)

func frames()->void:
	for i in range(3):await process_frame

func nodes_with_meta(node:Node,key:String)->Array:
	var out:Array=[]
	if node.has_meta(key):out.append(node)
	for child in node.get_children():out.append_array(nodes_with_meta(child,key))
	return out

func find_button(node:Node,title:String)->Button:
	if node is Button and node.text==title:return node
	for child in node.get_children():
		var found=find_button(child,title)
		if found!=null:return found
	return null

func find_input(node:Node,hint:String)->LineEdit:
	if node is LineEdit and node.placeholder_text==hint:return node
	for child in node.get_children():
		var found=find_input(child,hint)
		if found!=null:return found
	return null

func find_option(node:Node,item_text:String="")->OptionButton:
	if node is OptionButton and (item_text.is_empty() or (node.item_count>0 and node.get_item_text(0)==item_text)):return node
	for child in node.get_children():
		var found=find_option(child,item_text)
		if found!=null:return found
	return null

func visible_rows(key:String)->int:
	var count:int=0
	var clip:Rect2=ui.center_scroll.get_global_rect()
	for row in nodes_with_meta(ui.center,key):
		if not row is Control:continue
		var rect:Rect2=row.get_global_rect()
		if rect.position.y>=clip.position.y-2.0 and rect.end.y<=clip.end.y+2.0 and rect.position.x>=clip.position.x-2.0 and rect.end.x<=clip.end.x+2.0:count+=1
	return count

func layout(label:String)->void:
	await frames()
	var available:Vector2=ui.center_scroll.size
	var content:Vector2=ui.center.get_combined_minimum_size()
	check(content.x<=available.x+4,"horizontal overflow "+label+" "+str(content)+" / "+str(available))
	check(ui.center.get_child_count()>0,"empty UI "+label)
	for surface in [ui.shell_top,ui.shell_nav,ui.shell_chat]:
		if surface.visible:
			var r:Rect2=surface.get_global_rect()
			check(r.position.x>=-1 and r.end.x<=ui.size.x+1 and r.end.y<=ui.size.y+1,"shell overflows "+label)
	print("DENSE ",capture_size," ",label," width ",content.x,"/",available.x," height ",content.y,"/",available.y)
	await capture(label)

func capture(label:String)->void:
	if capture_dir.is_empty():return
	if DisplayServer.get_name()=="headless":
		check(false,"raw screenshot requires a live renderer")
		return
	await RenderingServer.frame_post_draw
	var image:Image=root.get_texture().get_image()
	check(image!=null and not image.is_empty(),"live frame unavailable")
	if image!=null and not image.is_empty():
		var path=capture_dir.path_join("rubezh_"+capture_size+"_"+label.validate_filename()+".png")
		check(image.save_png(path)==OK,"save raw live frame")
		print("DENSE_RAW_FRAME ",path," size=",image.get_size())

func check_heralds()->void:
	var art=load("res://scripts/ui_heraldry.gd")
	var hashes:Dictionary={}
	for g in game.guilds:
		var id=str(g.get("id",""));var tx=art.crest(id)
		check(tx!=null and not tx.get_image().is_empty(),"real crest raster for "+id)
		if tx!=null:
			hashes[hash(tx.get_image().get_data())]=true
			check(art.crest(id)==tx,"stable cached crest "+id)
	check(hashes.size()>=mini(8,game.guilds.size()),"actual diverse guild heraldry")
	for icon in ["vip","power","energy","online","clock"]:
		check(art.symbol(icon)!=null,"header icon "+icon)

func check_catalog()->void:
	ui._go("guilds")
	await layout("guild_directory")
	var rows=nodes_with_meta(ui.center,"guild_directory_row")
	var shown=visible_rows("guild_directory_row")
	print("GUILD_ROWS default=",rows.size()," visible=",shown," world=",game.guilds.size())
	check(rows.size()==mini(game.guilds.size(),16),"directory page shows real 16 rows")
	check(shown>=mini(game.guilds.size(),13),"must expose at least 13 actual registry rows")
	for i in range(1,rows.size()):
		var first:Dictionary=Guild.get_guild(game,str(rows[i-1].get_meta("guild_directory_row")))
		var second:Dictionary=Guild.get_guild(game,str(rows[i].get_meta("guild_directory_row")))
		check(int(first.get("rating",1000))>=int(second.get("rating",1000)),"default rating sort")
	var search=find_input(ui.center,"Поиск: гильдия или глава")
	check(search!=null,"search field exists")
	var selected:Dictionary=game.guilds.back()
	if search!=null:
		search.text=str(selected.get("name",""));search.text_submitted.emit(search.text)
		await frames()
		var hits=nodes_with_meta(ui.center,"guild_directory_row")
		check(hits.any(func(r):return str(r.get_meta("guild_directory_row"))==str(selected.get("id",""))),"search reaches actual guild beyond visible page")
		var reset=find_button(ui.center,"Сброс")
		check(reset!=null,"clear filter exists")
		if reset!=null:reset.pressed.emit();await frames()
	var filter=find_option(ui.center,"Все гильдии")
	check(filter!=null,"admission filter")
	if filter!=null:
		filter.select(1);filter.item_selected.emit(1);await frames()
		for r in nodes_with_meta(ui.center,"guild_directory_row"):
			check(bool(Guild.get_guild(game,str(r.get_meta("guild_directory_row"))).get("open",false)),"open filter respects real state")
		filter=find_option(ui.center,"Все гильдии");filter.select(0);filter.item_selected.emit(0);await frames()
	var sort=find_option(ui.center,"По рейтингу")
	check(sort!=null,"directory sort")
	if sort!=null:
		sort.select(1);sort.item_selected.emit(1);await frames()
		var ordered=nodes_with_meta(ui.center,"guild_directory_row")
		for i in range(1,ordered.size()):
			check(int(Guild.get_guild(game,str(ordered[i-1].get_meta("guild_directory_row"))).get("level",1))>=int(Guild.get_guild(game,str(ordered[i].get_meta("guild_directory_row"))).get("level",1)),"actual guild level order")
		sort=find_option(ui.center,"По рейтингу");sort.select(0);sort.item_selected.emit(0);await frames()
	# Public guild browsing validates actual member identities/gear and privacy.
	var profile_buttons=nodes_with_meta(ui.center,"guild_profile_id")
	check(not profile_buttons.is_empty(),"every directory row links to public profile")
	if not profile_buttons.is_empty():
		var button=profile_buttons.front();var public_id=str(button.get_meta("guild_profile_id"))
		var actual=Guild.members(game,public_id)
		button.pressed.emit();await layout("guild_public_roster")
		check(ui.guild_ui.public_guild_id==public_id,"public profile opens selected real guild")
		var public_rows=nodes_with_meta(ui.center,"guild_public_member_row")
		check(public_rows.size()==mini(actual.size(),16),"public roster exposes actual members")
		check(visible_rows("guild_public_member_row")>=mini(actual.size(),13),"at least thirteen actual public roster rows visible if available")
		check(public_rows.all(func(r):return actual.any(func(a):return str(a.get("id",""))==str(r.get_meta("guild_public_member_row")))),"no invented roster entries")
		for private_action in ["Казна и трофеи","Набор и заявки","Выйти","Исключить","Ранг"]:
			check(find_button(ui.center,private_action)==null,"no private action on public profile: "+private_action)
		var search_member=find_input(ui.center,"Ник, класс, звание, роль")
		if search_member!=null and not actual.is_empty():
			var selected_actor=actual.back()
			search_member.text=str(selected_actor.get("nick",""));search_member.text_submitted.emit(search_member.text);await frames()
			check(nodes_with_meta(ui.center,"guild_public_member_row").any(func(r):return str(r.get_meta("guild_public_member_row"))==str(selected_actor.get("id",""))),"member search finds exact real actor")
			var equipment=nodes_with_meta(ui.center,"guild_public_actor_id")
			if not equipment.is_empty():
				var actor_id=str(equipment.front().get_meta("guild_public_actor_id"));equipment.front().pressed.emit();await frames()
				check(ui.current_tab=="profile" and ui.selected_profile==actor_id and ui.profile_section=="gear","public member opens actual equipped hero")
				var back_to_guild=find_button(ui.center,"‹ Гильдии")
				check(back_to_guild!=null,"real return to originating guild")
				if back_to_guild!=null:back_to_guild.pressed.emit();await frames()
				else:ui._go("guilds");await frames()
				check(ui.guild_ui.public_guild_id==public_id,"origin guild public page retained")
		var history=find_button(ui.center,"Войны, рейды и достижения")
		check(history!=null,"public history section available")
		if history!=null:
			history.pressed.emit();await layout("guild_public_history")
			for event in nodes_with_meta(ui.center,"guild_public_event"):
				check(str(event.get_meta("guild_public_event")) in ["Рейд","Война гильдий","Война 30×30","Уровень"],"public history category whitelist")
		var back=find_button(ui.center,"‹ Реестр")
		check(back!=null,"return to catalog")
		if back!=null:back.pressed.emit();await frames()
		ui.guild_ui.browse_mode=false
	# User preference lives in its UI-only file, not the player save.
	if not ui.chat_expanded:ui.chat_toggle.pressed.emit();await frames()
	check(ui.chat_expanded and ui.chat_detail.visible,"chat opens")
	check(ui.shell_chat.size.y<=170,"compact chat remains small")
	var config=ConfigFile.new()
	check(config.load(ui.UI_PREFS_PATH)==OK and bool(config.get_value("layout","compact_chat",false)),"chat setting persisted")
	var open_rows=visible_rows("guild_directory_row")
	print("GUILD_ROWS expanded_chat=",open_rows," footer=",ui.shell_chat.size.y)
	check(open_rows>=mini(game.guilds.size(),12),"opened compact chat still permits 12 directory rows")
	ui.chat_toggle.pressed.emit();await frames()
	check(not ui.chat_expanded and not ui.chat_detail.visible,"chat collapses")
	check(ui.shell_chat.size.y<=42,"collapsed footer height")
	check(config.load(ui.UI_PREFS_PATH)==OK and not bool(config.get_value("layout","compact_chat",true)),"collapsed setting persisted")

func check_rank()->void:
	ui._go("ranking");ui.ranking_portraits=false;ui.ranking_query="";ui.ranking_page=0;ui._render_center()
	await layout("ranking_table")
	check(nodes_with_meta(ui.center,"rank_actor_id").size()==16,"dense ranking shows sixteen actual actors")
	check(visible_rows("rank_actor_id")>=15,"dense ranking rows visible")
	ui.ranking_page=62;ui._render_center();await frames()
	check(nodes_with_meta(ui.center,"rank_actor_id").size()==9,"last ranking page shows nine actors")
	var switch=find_button(ui.center,"Портреты")
	check(switch!=null,"portrait option retained")
	if switch!=null:switch.pressed.emit();await frames()
	check(ui.ranking_portraits,"portrait option switches")
	var table_button=find_button(ui.center,"Таблица")
	if table_button!=null:table_button.pressed.emit();await frames()
	ui.ranking_page=0;ui._render_center()

func check_members()->void:
	ui._go("guilds");await frames()
	var input=find_input(ui.center,"Название гильдии")
	var create=find_button(ui.center,"Основать · 200 зол.")
	check(input!=null and create!=null and not create.disabled,"real founder form")
	if input==null or create==null:return
	var before=int(game.player.get("gold",0));input.text="Орден Плотного Интерфейса";create.pressed.emit();await frames()
	var own=Guild.guild_of(game,game.player)
	check(not own.is_empty() and int(game.player.get("gold",0))==before-200,"actual founding charge and membership")
	if own.is_empty():return
	game.guild_set_recruit_policy(8,"balanced",true,1)
	var recruited:Array=[]
	for actor in game.npcs:
		if not str(actor.get("guild_id","")).is_empty():continue
		var id=str(actor.get("id",""))
		if game.guild_invite(id).get("ok",false) and Guild.accept_invite(game,actor,str(own["id"])).get("ok",false):recruited.append(id)
		if recruited.size()>=7:break
	check(recruited.size()==7,"real recruited seven NPCs")
	ui.guild_ui.section="members";ui._render_center();await layout("guild_members")
	var rows=nodes_with_meta(ui.center,"guild_member_row")
	check(rows.size()==recruited.size()+1,"actual roster rows")
	for r in rows:
		var id=str(r.get_meta("guild_member_row"))
		if id=="player":continue
		var option=find_option(r);var assign=find_button(r,"Ранг")
		check(option!=null and assign!=null,"manager controls visible")
		if option!=null and assign!=null:
			option.select(3);assign.pressed.emit();await frames()
			check(str(game.get_actor(id).get("guild_rank",""))=="officer","actual promotion via roster control")
		break
	for section in ["recruit","raid","war","treasury","log"]:
		ui.guild_ui.section=section;ui._render_center();await layout("guild_"+section)
	ui.guild_ui.section="war";ui.guild_ui.mass_mode=true;ui._render_center();await layout("guild_mass_war");ui.guild_ui.mass_mode=false
	ui.guild_ui.section="treasury";ui._render_center();await frames()
	var deposit=find_button(ui.center,"Внести в казну")
	if deposit!=null and not deposit.disabled:
		before=int(game.player.get("gold",0));var treasury=int(own.get("treasury",0))
		deposit.pressed.emit();await frames()
		check(int(game.player.get("gold",0))<before and int(own.get("treasury",0))>treasury,"actual deposit via control")
	var guild_module=load("res://scripts/guilds.gd")
	if guild_module.has_method("treasury_snapshot"):
		var audit=guild_module.treasury_snapshot(game,str(own["id"]),game.player)
		check(int(audit.get("balance",-1))==int(own.get("treasury",0)),"real treasury balance matches ledger snapshot")
		var outsider=game.npcs.filter(func(a):return str(a.get("guild_id",""))!=str(own["id"])).front()
		check(guild_module.treasury_snapshot(game,str(own["id"]),outsider).is_empty(),"outsider cannot access treasury ledger")
		var button=find_button(ui.center,"Журнал операций")
		check(button!=null,"real treasury audit toggle")
		if button!=null:
			button.pressed.emit();await layout("guild_treasury_audit")
			check(nodes_with_meta(ui.center,"guild_treasury_transaction").size()==mini(audit.get("ledger",[]).size(),15),"real ledger transaction rows")
			ui.guild_ui.treasury_view="bank";ui._render_center();await frames()
	for subsection in ["career","calendar"]:
		if guild_module.has_method("career_snapshot" if subsection=="career" else "upcoming_activities"):
			ui.guild_ui.section=subsection;ui._render_center();await layout("guild_"+subsection)

func check_class_skill_icons()->void:
	ui._go("hero");await frames()
	var icons=nodes_with_meta(ui.center,"class_skill_icon_id")
	var ids:Dictionary={};var textures:Dictionary={}
	for icon in icons:
		ids[str(icon.get_meta("class_skill_icon_id"))]=true
		if icon.texture!=null:textures[hash(icon.texture.get_image().get_data())]=true
	check(ids.has("primary") and ids.has("utility") and ids.has("passive"),"actual active and passive class icon identities")
	check(textures.size()>=3,"three visibly different class skill icon rasters")

func check_upgrade_ui()->void:
	var module=load("res://scripts/economy.gd")
	if not module.has_method("upgrade_chance"):return
	ui._go("hero");await frames()
	var buttons=nodes_with_meta(ui.center,"upgrade_item_id")
	check(not buttons.is_empty(),"actual upgrade controls are available")
	if buttons.is_empty():return
	for button in buttons:
		var id=str(button.get_meta("upgrade_item_id"));var item=module.find_item(game.player,id)
		if item.is_empty():continue
		var chance=float(module.upgrade_chance(item))
		check(button.tooltip_text.contains("шанс "+str(snappedf(chance*100.0,.1))+"%") or int(item.get("upgrade",0))>=10,"upgrade tooltip matches real chance")
		if button.disabled:continue
		var cost=int(module.upgrade_cost(item));var rank=int(item.get("upgrade",0));var gold=int(game.player.get("gold",0))
		button.pressed.emit();await frames()
		var actual=module.find_item(game.player,id)
		check(not actual.is_empty() and int(game.player.get("gold",0))==gold-cost,"paid upgrade consumes real gold, item preserved")
		var result_rank=int(actual.get("upgrade",0))
		check(result_rank==rank+1 if chance>=1.0 else result_rank in [rank,rank+1],"upgrade UI submits real attempt once")
		break

func check_global_calendar()->void:
	ui._go("calendar");await layout("world_calendar")
	var rows=ui.calendar_ui._collect()
	check(rows.any(func(r):return str(r.get("kind",""))=="boss"),"calendar contains actual world boss")
	var boss=game.boss_status()
	var bosses=rows.filter(func(r):return str(r.get("kind",""))=="boss")
	if not bosses.is_empty():
		var first=bosses.front()
		check(absf(float(first.get("calendar_min",0))-float(game.calendar_minutes())-(0.0 if boss.get("active",false) else float(boss.get("remaining",0))))<1.01,"boss calendar timestamp matches authoritative phase")
	for f in ["guild","arena","world","all"]:
		ui.calendar_ui.filter=f;ui.calendar_ui.page=0;ui._render_center();await layout("world_calendar_"+f)
	ui.calendar_ui.filter="all"
func check_team_arena()->void:
	if not game.has_method("team_arena_state"):
		print("DENSE_TEAM_ARENA_SKIP: base API not yet integrated")
		return
	ui._go("arena")
	for mode in [2,5]:
		ui.arena_ui.mode=mode;ui.arena_ui.sections[mode]="team";ui._render_center();await layout("arena_%d_create"%mode)
		var state=game.team_arena_state(mode)
		check(bool(state.get("ok",false)),"real %d arena state"%mode)
		if not state.get("ok",false):continue
		if state.get("team",{}).is_empty() and state.get("can_create",false):
			var name=find_input(ui.center,"Название постоянной команды");var create=find_button(ui.center,"Создать")
			check(name!=null and create!=null and not create.disabled,"real team creation control")
			if name!=null and create!=null:
				var expected_name="QA Рубеж %d×%d"%[mode,mode]
				name.text=expected_name;create.pressed.emit();await frames()
				state=game.team_arena_state(mode)
				check(state.get("team",{}).get("name","")==expected_name,"team persisted after actual create")
		if state.get("team",{}).is_empty():continue
		for i in range(mode-1):
			var previous=game.team_arena_state(mode)
			var eligible=previous.get("candidates",[]).filter(func(c):return bool(c.get("eligible",false)))
			if eligible.is_empty():break
			var id=str(eligible.front().get("id",""))
			var rows=nodes_with_meta(ui.center,"arena_team_candidate").filter(func(row):return str(row.get_meta("arena_team_candidate"))==id)
			check(not rows.is_empty(),"real eligible candidate displayed")
			if rows.is_empty():break
			var invite=find_button(rows.front(),"Пригласить")
			check(invite!=null and not invite.disabled,"approved recruit enabled")
			if invite==null or invite.disabled:break
			invite.pressed.emit();await frames()
			state=game.team_arena_state(mode)
			check(state.get("team",{}).get("members",[]).size()==previous.get("team",{}).get("members",[]).size()+1,"actual roster changed after recruit")
		state=game.team_arena_state(mode)
		await layout("arena_%d_roster"%mode)
		check(nodes_with_meta(ui.center,"arena_team_member").size()==state.get("members",[]).size(),"team roster visible and real")
		ui.arena_ui.sections[mode]="calendar";ui._render_center();await layout("arena_%d_calendar"%mode)
		var suggestions=state.get("schedule_suggestions",[])
		var approve=find_button(ui.center,"Согласовать")
		if not suggestions.is_empty() and approve!=null:
			var first=suggestions.front()
			var pick=find_button(ui.center,"%02d:00–%02d:00"%[first.get("start_hour",0),first.get("end_hour",0)])
			if pick!=null:
				pick.pressed.emit();await frames()
				if not approve.disabled:
					approve.pressed.emit();await frames()
					state=game.team_arena_state(mode)
					check(int(state.get("team",{}).get("schedule",{}).get("start_hour",-1))==int(first.get("start_hour",-2)),"real schedule proposal saved")
		var defend=find_button(ui.center,"Предложить / подтвердить состав")
		if state.get("can_approve_defense",false) and defend!=null and not defend.disabled:
			defend.pressed.emit();await frames()
			state=game.team_arena_state(mode)
			check(state.get("team",{}).get("defense",{}).get("member_ids",[]).size()==mode,"real defense proposal persisted")
		for section in ["ladder","history"]:
			ui.arena_ui.sections[mode]=section;ui._render_center();await layout("arena_%d_%s"%[mode,section])
		for resolution in [Vector2i(1920,1080),Vector2i(2560,1440)]:
			root.size=resolution;capture_size="%dx%d"%[resolution.x,resolution.y]
			for section in ["team","ladder","calendar","history"]:
				ui.arena_ui.sections[mode]=section;ui._render_center();await layout("arena_%d_%s"%[mode,section])
		ui.arena_ui.sections[mode]="team";ui._render_center();await frames()
		state=game.team_arena_state(mode)
		var match_button=find_button(ui.center,"Матч · %d эн."%state.get("energy_cost",0))
		check(match_button!=null and match_button.disabled==not bool(state.get("can_match",false)),"match control reflects authoritative readiness")
		if match_button!=null and not match_button.disabled:
			var prev=state.get("history",[]).size();match_button.pressed.emit();await frames()
			state=game.team_arena_state(mode)
			check(state.get("history",[]).size()==prev+1,"real rated match recorded")
			ui._go("arena");await frames()
	ui.arena_ui.mode=1;ui._render_center()

func run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	root.size=Vector2i(1920,1080)
	game=root.get_node("Game");game.save_enabled=false
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames()
	capture_size="1920x1080";await capture("creation")
	game.create_character("Демон_Длинный_Никнейм",2,"berserker","Рубеж — QA плотности интерфейса","f2p",5193781)
	game.set_speed(0)
	for i in range(8):
		if game.guilds.size()>=16:break
		game.advance_minutes(15,false)
	await frames()
	check(game.guilds.size()>=16,"actual registry populated")
	ui.chat_expanded=false;ui._sync_compact_chat()
	check_heralds()
	await check_catalog()
	await check_rank()
	await check_class_skill_icons()
	await check_upgrade_ui()
	for resolution in [Vector2i(1920,1080),Vector2i(2560,1440)]:
		root.size=resolution;capture_size="%dx%d"%[resolution.x,resolution.y]
		await frames()
		ui.selected_profile=str(game.npcs[999].get("id",""));ui.history_actor_id="player";ui.stats_actor_id="player"
		for tab in VISITS:
			ui._go(tab);await layout(tab)
		ui._go("profile")
		for section in ["overview","gear","career","identity","history"]:
			ui.profile_section=section;ui._render_center();await layout("profile_"+section)
		ui.profile_section="overview"
		ui._go("guilds");await frames()
		check(visible_rows("guild_directory_row")>=mini(game.guilds.size(),13),"guild directory visible in "+capture_size)
	# Exercise actions once on the same real world. Subsections checked at 1440,
	# then additional 1080 layout without replaying transactions.
	await check_members()
	await check_team_arena()
	await check_global_calendar()
	root.size=Vector2i(1920,1080);capture_size="1920x1080";ui._go("guilds")
	for section in ["members","recruit","raid","war","treasury","log"]:
		ui.guild_ui.section=section;ui._render_center();await layout("guild_"+section)
	ui._go("dungeon");ui.manual_mode=true
	ui._battle_action("player_dungeon",[0,1]);await frames()
	check(ui.current_tab=="manual","real manual battle view")
	await layout("manual")
	var choice=ui.manual_ui.state.get("choice",{})
	if choice.has("turn_order"):
		var queue=nodes_with_meta(ui.center,"tactic_turn_index")
		check(queue.size()==mini(8,choice.get("turn_order",[]).size()),"real conditional turn order displayed")
		for i in range(queue.size()):check(int(queue[i].get_meta("tactic_turn_index"))==int(choice.get("turn_order",[])[i].get("index",-1)),"initiative order mirrors authoritative choice")
		var cooldowns=nodes_with_meta(ui.center,"tactic_cooldown_id")
		check(cooldowns.size()==choice.get("cooldowns",[]).size(),"cooldowns include actually unavailable skills")
		var help=find_button(ui.center,"Подсказка")
		if help!=null:
			help.pressed.emit();await layout("manual_tactical_hint")
			if not str(choice.get("recommendation_reason","")).is_empty():check(not nodes_with_meta(ui.center,"tactic_recommendation").is_empty(),"real recommended reason displayed")
	var auto=find_button(ui.center,"Завершить автобоем")
	check(auto!=null and auto.get_global_rect().end.y<=ui.center_scroll.get_global_rect().end.y+2,"manual auto control visible")
	if auto!=null and not auto.disabled:auto.pressed.emit();await frames()
	check(game.manual_pending.is_empty(),"real battle finalized")
	await layout("battle")
	if ui._has_scoreboard(ui.battle_result):ui._show_scoreboard(ui.battle_result);await layout("scoreboard")
	print("DENSE UI QA ", "PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
