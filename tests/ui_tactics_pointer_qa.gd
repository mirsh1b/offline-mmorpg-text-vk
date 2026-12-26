extends SceneTree
## Actual pointer regression on production guild/hero screens and modals.
## Synthetic QA world only; real canonical Game APIs, real NPC accept,
## real prepared battle/receipt. No Button.pressed.emit or fabricated XP.
const Guild=preload("res://scripts/guilds.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Experience=preload("res://scripts/tactics_experience.gd")
var ui:Control
var game:Node
var failures:int=0
var checks:int=0
var clicks:int=0
var images:int=0
var capture_dir:String=""
var requested:Vector2i
var label:String=""

func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String,detail:Variant="")->bool:
	checks+=1
	if not ok:failures+=1
	print("CHECK ","PASS" if ok else "FAIL"," ",label," ",msg," | ",detail)
	return ok
func frames(n:int=3)->void:
	for i in n:await process_frame
func descendants(n:Node)->Array:
	var out:Array=[]
	if not is_instance_valid(n):return out
	for c in n.get_children():out.append(c);out.append_array(descendants(c))
	return out
func meta(n:Node,key:String,wanted:Variant=null)->Node:
	for c in descendants(n):
		if c.has_meta(key) and (wanted==null or c.get_meta(key)==wanted) and ((c is Control and c.is_visible_in_tree()) or (c is Window and c.visible)):return c
	return null
func button(n:Node,title:String)->BaseButton:
	for c in descendants(n):
		if c is BaseButton and c.is_visible_in_tree() and c.get("text")==title:return c
	return null
func pointer_identity(c:BaseButton)->Dictionary:
	var out:Dictionary={"caption":str(c.get("text")),"class":c.get_class(),"toggle":c.toggle_mode,"action_mode":c.action_mode}
	for k in c.get_meta_list():
		if str(k).begins_with("tactics_"):out[k]=c.get_meta(k)
	return out
func pointer_context()->Array:
	var g:Dictionary=Guild.guild_of(game,game.player)
	var section_data:Array=[]
	if ui.current_tab=="guilds":
		var screen=ui.guild_ui
		section_data=[screen.section,screen.browse_mode,screen.public_guild_id,screen.selected_raid,screen.selected_members.duplicate(),screen.selected_war_members.duplicate(),screen.mass_mode,screen.mass_members.duplicate(),screen.delegation_identity,screen.delegation_mode]
	return [ui.current_tab,ui.selected_profile,game.player.get("id",""),g.get("id",""),g.get("leader_id",""),game.player.get("guild_rank",""),g.get("tactics_appointment",{}).get("revision",0),Guild.tactics_status(game,game.player).duplicate(true),ui.manual_mode,section_data]
func pointer_semantic(c:Variant,identity:Dictionary)->bool:
	return is_instance_valid(c) and c is BaseButton and c.is_inside_tree() and c.is_visible_in_tree() and not c.disabled and pointer_identity(c)==identity
func pointer_target(c:Variant,rect:Rect2,identity:Dictionary)->bool:
	return pointer_semantic(c,identity) and c.get_global_rect().is_equal_approx(rect)
func ensure_target_scroll(b:BaseButton)->void:
	var scrolls:Array=[]
	var parent:Node=b.get_parent()
	while parent!=null:
		if parent is ScrollContainer:scrolls.append(weakref(parent))
		parent=parent.get_parent()
	for reference in scrolls:
		if not is_instance_valid(b) or not b.is_inside_tree():return
		var scroll:ScrollContainer=reference.get_ref() as ScrollContainer
		if is_instance_valid(scroll) and scroll.is_inside_tree() and scroll.is_ancestor_of(b):
			scroll.ensure_control_visible(b);await frames(2)
func pointer_snapshot(c:Variant)->String:
	if not is_instance_valid(c):return "freed"
	if not c.is_inside_tree():return "detached#"+str(c.get_instance_id())
	return "%s#%d %s"%[c.get_path(),c.get_instance_id(),c.get_global_rect()]
func press(b:BaseButton,title:String)->bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"actionable "+title):return false
	var identity:Dictionary=pointer_identity(b)
	var context:Array=pointer_context()
	var initial_id:int=b.get_instance_id()
	var scope:Node=ui.center if ui.center.is_ancestor_of(b) else ui
	var ancestor:Node=b.get_parent()
	while ancestor!=null:
		if ancestor.has_meta("tactics_modal_overlay"):scope=ancestor;break
		ancestor=ancestor.get_parent()
	var scope_ref:WeakRef=weakref(scope)
	await ensure_target_scroll(b)
	# Native 1140591 proved the valid held pointer is protected. A later
	# automatic refresh during this *pre-input* scroll wait replaced the
	# button reference. Resolve once, only in the same live semantic scope
	# and unchanged authority/appointment context; no click has occurred.
	if not is_instance_valid(b) or not b.is_inside_tree():
		if not check(pointer_context()==context,"unchanged context/revision after pre-input scroll "+title):return false
		var live_scope:Node=scope_ref.get_ref() as Node
		var matches:Array=[]
		if is_instance_valid(live_scope) and live_scope.is_inside_tree():
			for candidate in descendants(live_scope):
				if pointer_semantic(candidate,identity):matches.append(candidate)
		if not check(matches.size()==1,"unique same semantic live action after pre-input scroll "+title,matches.size()):return false
		b=matches[0] as BaseButton
		print("RE_RESOLVE BEFORE INPUT ",label," ",title," old#",initial_id," live#",b.get_instance_id())
		await ensure_target_scroll(b)
	if not check(pointer_semantic(b,identity) and pointer_context()==context,"live exact same context/action before input "+title):return false
	var viewport:Viewport=b.get_viewport()
	var rect:Rect2=b.get_global_rect()
	var pos:Vector2=rect.get_center()
	var refresh_before:int=ui.last_view_refresh
	if viewport==root and not check(Rect2(Vector2.ZERO,ui.size).encloses(rect),"actual button fully within logical viewport "+title,rect):return false
	var physical:Vector2=pos*Vector2(root.size)/ui.size if viewport==root else pos
	if not check(Rect2(Vector2.ZERO,Vector2(root.size)).has_point(physical),"actual pointer physical within native window "+title,physical):return false
	var movement:=InputEventMouseMotion.new();movement.position=pos;movement.global_position=pos
	viewport.push_input(movement,true);await frames(1)
	var hovered:Control=viewport.gui_get_hovered_control()
	print("POINTER BEFORE DOWN ",label," ",title," logical=",pos," physical=",physical," transform=",viewport.get_final_transform()," mouse=",viewport.get_mouse_position()," initial#",initial_id," target=",pointer_snapshot(b)," hovered=",pointer_snapshot(hovered)," refresh=",refresh_before,"->",ui.last_view_refresh)
	# If the live world refresh replaces the control *before* mouse down,
	# resolve the one actually hovered identical affordance. This is not a
	# click retry: no down/up event has been dispatched yet.
	if not is_instance_valid(b) or not b.is_inside_tree():
		if not check(pointer_context()==context and pointer_target(hovered,rect,identity),"actual refreshed pointer target is same affordance before down "+title):return false
		b=hovered as BaseButton
	if not check(is_instance_valid(hovered) and (hovered==b or b.is_ancestor_of(hovered)),"actual pointer hover exact target before down "+title,pointer_snapshot(hovered)):return false
	var receipt:Array=[0,0,0]
	var target_id:int=b.get_instance_id()
	var hold_test:bool=requested==Vector2i(2560,1440) and title=="open real candidates"
	var held_refresh:int=-1
	b.pressed.connect(func():receipt[0]+=1,CONNECT_ONE_SHOT)
	b.button_down.connect(func():receipt[1]+=1,CONNECT_ONE_SHOT)
	b.button_up.connect(func():receipt[2]+=1,CONNECT_ONE_SHOT)
	for down in [true,false]:
		var event:=InputEventMouseButton.new();event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down;event.position=pos;event.global_position=pos
		viewport.push_input(event,true);await frames(1)
		print("POINTER EVENT ",label," ",title," down=",down," target#",target_id," current=",pointer_snapshot(b)," hovered=",pointer_snapshot(viewport.gui_get_hovered_control())," receipt=",receipt," refresh=",ui.last_view_refresh)
		if down and hold_test:
			# Actual down reaches the current production button. Keep it
			# held through >5s while unrelated canonical guild state changes.
			held_refresh=ui.last_view_refresh
			var start:int=Time.get_ticks_msec()
			var before_sig:String=ui._view_signature()
			var guild:Dictionary=Guild.guild_of(game,game.player)
			var before_gold:int=int(guild["treasury"])
			var donor:Dictionary={}
			for member in Guild.members(game,str(guild["id"])):
				if member["id"]!="player" and int(member.get("gold",0))>0:donor=member;break
			check(ui.guild_pointer_down and receipt==[0,1,0],"actual down held before live state change",receipt)
			if check(not donor.is_empty(),"real NPC contributor available during held pointer"):
				check(action(Guild.contribute(game,donor,1)),"actual canonical NPC guild contribution while pointer held")
				check(int(guild["treasury"])==before_gold+1 and ui._view_signature()!=before_sig,"actual authoritative guild state changed during held pointer",[before_gold,guild["treasury"]])
			await create_timer(5.3).timeout
			check(Time.get_ticks_msec()-start>=5000,"real mouse held through former 5s refresh bucket",Time.get_ticks_msec()-start)
			check(ui.guild_pointer_down and ui.guild_refresh_pending,"actual live refresh deferred while held")
			check(is_instance_valid(b) and b.is_inside_tree() and b.get_instance_id()==target_id and ui.last_view_refresh==held_refresh and receipt==[0,1,0],"same actual held target survives changed state, no premature click",receipt)
	await frames(2)
	if hold_test:
		check(not ui.guild_pointer_down and not ui.guild_refresh_pending and ui.last_view_refresh>held_refresh and ui.last_view_signature==ui._view_signature(),"actual deferred guild state flushes after release",[held_refresh,ui.last_view_refresh])
	if receipt[0]==1:clicks+=1
	return check(receipt[0]==1 and receipt[1]==1 and receipt[2]==1,"one real pointer dispatch "+title,[receipt,pos])
func key_input(code:int)->void:
	for down in [true,false]:
		var event=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.pressed=down
		root.push_input(event,true);await frames(1)
	await frames(2)
func focus_inside(overlay:Control)->bool:
	var focus:Control=root.gui_get_focus_owner()
	return is_instance_valid(focus) and (focus==overlay or overlay.is_ancestor_of(focus))
func within_scroll(control:Control)->bool:
	if not is_instance_valid(control) or not control.is_visible_in_tree() or control.size.x<60.0 or control.size.y<16.0:return false
	var parent:Node=control.get_parent()
	while parent!=null:
		if parent is ScrollContainer and not parent.get_global_rect().encloses(control.get_global_rect()):return false
		parent=parent.get_parent()
	return true
func capture(name:String)->void:
	if capture_dir.is_empty():return
	if not check(DisplayServer.get_name()!="headless","native renderer required"):return
	await RenderingServer.frame_post_draw
	var im:Image=root.get_texture().get_image()
	if not check(im!=null and not im.is_empty(),"actual game frame "+name):return
	check(im.get_size()==requested,"actual PNG dimensions",im.get_size())
	var path:String=capture_dir.path_join(label+"_"+name+".png")
	var result:int=im.save_png(path)
	check(result==OK,"raw PNG written",path)
	if result==OK:images+=1
func geometry(size:Vector2i)->void:
	requested=size;label="%dx%d"%[size.x,size.y]
	if DisplayServer.get_name()!="headless":
		root.mode=Window.MODE_WINDOWED;root.borderless=true;root.position=Vector2i.ZERO;root.size=size
	else:root.size=size
	await frames(5)
	print("GEOMETRY requested=",size," actual=",root.size," logical=",ui.size," renderer=",DisplayServer.get_name())
	check(root.size==size,"exact requested window",root.size)
func action(ticket:Dictionary)->bool:
	if not ticket.get("ok",false) or not ticket.has("job_id"):return check(false,"actual guild action reserve",ticket.get("error",""))
	var job:Dictionary=Scheduler.job(game,str(ticket["job_id"]))
	return check(game.activity_process_due_until(int(job["end_ms"])).get("ok",false),"actual guild action settlement")
func ready(id:String)->void:
	var a:Dictionary=game.get_actor(id)
	a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min;a["break_until"]=0.0
	a["schedule"]={"windows":[{"start":0.0,"duration":1440.0}],"week_mask":127}
	a["level"]=10
	Scheduler.transition_presence(game,id,true)
func willing(a:Dictionary)->bool:
	var p:Dictionary=a.get("profile",{});var identity:Dictionary=a.get("identity",{})
	return float(p.get("sociability",0.5))*0.40+float(p.get("builds",0.5))*0.20+float(identity.get("ambition",0.5))*0.40>=0.43 and float(p.get("sociability",0.5))*0.60+float(p.get("builds",0.5))*0.20>=0.32
func reload()->bool:
	return check(game.save_game() and game.load_game(false),"actual isolated durable save/reload")
func show_guild()->bool:
	# Production battle replay intentionally owns the full screen and disables
	# main navigation. Native evidence c91bf02f shows the visible skip/return
	# controls at turn zero. Use those real controls before attempting nav.
	if ui.current_tab=="battle":
		var skip:BaseButton=button(ui,"Пропустить")
		if is_instance_valid(skip) and not skip.disabled:
			if not await press(skip,"actual replay skip"):return false
			await frames(5)
		var back:BaseButton=button(ui,"‹ Вернуться")
		if not await press(back,"actual visible replay return"):return false
		await frames(5)
		if not check(ui.current_tab!="battle","actual replay exited via visible control",ui.current_tab):return false
	if ui.current_tab!="guilds":
		if not await press(ui.nav_buttons.get("guilds"),"actual guild navigation"):return false
	ui.guild_ui.public_guild_id="";ui.guild_ui.browse_mode=false
	if ui.guild_ui.section!="members":
		if not await press(button(ui.center,"Состав"),"actual members tab"):return false
	await frames()
	return check(ui.current_tab=="guilds" and meta(ui.center,"tactics_role_card")!=null,"actual guild member role card visible")
func scenario(gid:String,ids:Array,commander:String)->void:
	for id in ["player"]+ids:ready(str(id))
	var guild:Dictionary=Guild.get_guild(game,gid);guild["next_raid_at"]=game.time_min
	if not await show_guild():return
	var card=meta(ui.center,"tactics_role_card")
	if not check(card!=null,"real compact commander card"):return
	if requested==Vector2i(1280,720):
		game._activity_clock_error="QA injected clock error";ui._render_center();await frames()
		card=meta(ui.center,"tactics_role_card")
		var guarded:BaseButton=meta(card,"tactics_role_offer")
		check(is_instance_valid(guarded) and guarded.disabled,"role action UI disabled on actual reported clock error")
		game._activity_clock_error="";ui._render_center();await frames();card=meta(ui.center,"tactics_role_card")
	if requested==Vector2i(2560,1440):
		var prior_button:BaseButton=meta(card,"tactics_role_offer")
		var paused_sig:String=ui._view_signature();var paused_min:float=game.time_min
		var paused_refresh:int=ui.last_view_refresh
		await create_timer(5.3).timeout
		var current_card:Control=meta(ui.center,"tactics_role_card")
		var current_button:Control=meta(current_card,"tactics_role_offer")
		if not check(game.time_min==paused_min and ui._view_signature()==paused_sig and ui.last_view_refresh==paused_refresh and is_instance_valid(prior_button) and prior_button==current_button,"paused unchanged guild preserves exact live button beyond former wall bucket"):return
		card=current_card
	await capture("01_role_empty")
	if not await press(meta(card,"tactics_role_offer"),"open real candidates"):return
	var dialog:Control=meta(ui,"tactics_candidate_dialog")
	if not check(dialog!=null and dialog.is_visible_in_tree(),"real bounded candidate overlay"):return
	var modal_panel:Control=meta(dialog,"tactics_modal_panel")
	check(is_instance_valid(modal_panel) and Rect2(Vector2.ZERO,ui.size).encloses(modal_panel.get_global_rect()),"candidate modal fully visible in root viewport")
	if requested==Vector2i(1280,720):
		for i in 8:
			await key_input(KEY_TAB)
			check(focus_inside(dialog),"actual Tab focus confined to real modal",i)
		await key_input(KEY_ESCAPE)
		check(not is_instance_valid(dialog) or not dialog.is_visible_in_tree(),"actual Escape dismisses focused modal")
		check(Guild.tactics_status(game,game.player).get("offer",{}).is_empty(),"keyboard cancellation doesn't mutate role")
		card=meta(ui.center,"tactics_role_card")
		var restored:Control=root.gui_get_focus_owner()
		check(is_instance_valid(restored) and restored==meta(card,"tactics_role_offer"),"actual Escape restores focus to live same-context Candidates",pointer_snapshot(restored))
		if not await press(meta(card,"tactics_role_offer"),"reopen actual candidates after Escape"):return
		dialog=meta(ui,"tactics_candidate_dialog")
		if not check(dialog!=null and dialog.is_visible_in_tree(),"real modal reopened"):return
	await press(meta(dialog,"tactics_candidate_id",commander),"select exact real candidate")
	await capture("02_candidates")
	if not await press(meta(dialog,"tactics_offer_confirm"),"actual offer confirm"):return
	var status:Dictionary=Guild.tactics_status(game,game.player)
	if not check(status.get("offer",{}).get("npc_id")==commander and status.get("active",{}).is_empty(),"pointer offer only; not accepted yet"):return
	if not reload():return
	guild=Guild.get_guild(game,gid)
	check(Guild.tactics_status(game,game.player)["offer"].get("npc_id")==commander,"pointer offer durable")
	ready(commander)
	check(Guild.actor_action(game,game.get_actor(commander)) and Role_active(guild)==commander,"NPC's own actual decision accepts offer")
	if not await show_guild():return
	ui._render_center();await frames()
	card=meta(ui.center,"tactics_role_card")
	await capture("03_appointed")
	if not await press(meta(card,"tactics_role_portfolio"),"actual current commander portfolio"):return
	var portfolio:Control=meta(ui,"tactics_portfolio_dialog")
	if not check(portfolio!=null and portfolio.is_visible_in_tree(),"real progress portfolio overlay"):return
	await capture("04_portfolio")
	await press(meta(portfolio,"tactics_modal_close"),"close actual portfolio")
	# Voluntary exact prepared battle via the production raid UI.
	for id in ["player"]+ids:ready(str(id))
	guild=Guild.get_guild(game,gid);guild["next_raid_at"]=game.time_min
	if not await press(button(ui.center,"Боссы и рейды"),"actual raid navigation"):return
	ui.manual_mode=false;ui._render_center();await frames()
	ui.guild_ui.selected_raid=0;ui._render_center();await frames()
	var toggle:BaseButton=meta(ui.center,"tactics_delegation_toggle")
	check(is_instance_valid(toggle) and not toggle.button_pressed,"new appointment cannot inherit old explicit delegation")
	if not await press(toggle,"explicit delegate switch"):return
	var dispatch:BaseButton=meta(ui.center,"tactics_plan_dispatch","guild_raid")
	if not await press(dispatch,"request exact real plan"):return
	var plan_dialog:Control=meta(ui,"tactics_plan_dialog")
	if not check(plan_dialog!=null and plan_dialog.is_visible_in_tree(),"actual consent overlay"):return
	var consent_panel:Control=meta(plan_dialog,"tactics_modal_panel")
	check(is_instance_valid(consent_panel) and Rect2(Vector2.ZERO,ui.size).encloses(consent_panel.get_global_rect()),"consent modal fully visible in root viewport")
	check(meta(plan_dialog,"tactics_consent_actor",commander)!=null,"commander is actual prepared participant")
	var rendered_status:Dictionary={}
	for id in ["player"]+ids:
		var row:Control=meta(plan_dialog,"tactics_consent_actor",id)
		check(is_instance_valid(row),"real consent roster "+str(id))
		var who:Label=meta(row,"tactics_consent_name",id);var state:Label=meta(row,"tactics_consent_status",id)
		check(is_instance_valid(who) and within_scroll(who) and who.text==str(game.get_actor(id).get("nick",id)),"actual visible consent name "+str(id))
		check(is_instance_valid(state) and within_scroll(state) and not state.text.is_empty(),"actual visible consent status "+str(id))
		if is_instance_valid(state):rendered_status[id]=state.text
	await capture("05_consents")
	if not await press(meta(plan_dialog,"tactics_plan_confirm"),"confirm exact consent and book"):return
	guild=Guild.get_guild(game,gid)
	var job_id:String=str(guild.get("pending_activity",""));var job:Dictionary=Scheduler.job(game,job_id)
	if not check(not job.is_empty() and job.get("context",{}).get("tactic_plan",{}).get("issuer_id")==commander,"actual canonical GUI-booked command"):return
	var seal:String=job["context"]["tactic_plan"]["seal"]
	var actual:Dictionary=job["context"]["tactic_plan"]
	for id in actual["left_ids"]:
		var expected:String="Ваше подтверждение" if id=="player" else ("Командир согласен" if id==actual["issuer_id"] else ("Согласен" if actual["consents"][id] else "Отказ · обычный авто"))
		check(rendered_status.get(id)==expected,"visible consent equals exact booked actual consent "+str(id))
	check(game.activity_process_due_until(Scheduler.now_ms(game)).get("ok",false),"actual GUI booking compute")
	job=Scheduler.job(game,job_id)
	if not check(job.get("status")=="timed" and job["result"].get("tactic_seal")==seal,"exact actual battle result"):return
	check(game.activity_process_due_until(int(job["end_ms"])).get("ok",false),"actual GUI-booked settlement")
	guild=Guild.get_guild(game,gid)
	var summary:Dictionary=guild.get("last_raid",{}).get("tactic_command",{})
	check(summary.get("issuer_id")==commander and summary.get("seal")==seal and summary.get("receipt_id")==job_id,"actual command portfolio evidence after settlement")
	var progress:Dictionary=Experience.view(game.get_actor(commander))
	if not await show_guild():return
	ui._render_center();await frames()
	card=meta(ui.center,"tactics_role_card")
	await capture("06_role_receipt")
	if not await press(meta(card,"tactics_role_portfolio"),"open actual postbattle portfolio"):return
	portfolio=meta(ui,"tactics_portfolio_dialog")
	if not check(portfolio!=null,"postbattle portfolio exists"):return
	if int(summary.get("xp",0))>0:check(meta(portfolio,"tactics_receipt_id",job_id)!=null,"actual positive receipt displayed")
	await capture("07_actual_portfolio")
	await press(meta(portfolio,"tactics_modal_close"),"close postbattle portfolio")
	card=meta(ui.center,"tactics_role_card")
	var expected_revoke:String=commander
	if requested==Vector2i(1280,720):
		# Real pending replacement, canonical NPC accepts while the revoke
		# confirmation for the previous snapshot is open. It must not revoke
		# the newly accepted role, even though the same player remains leader.
		var replacement:String=str(ids[1]) if ids[0]==commander else str(ids[0])
		expected_revoke=replacement
		ready(replacement)
		if not await press(meta(card,"tactics_role_offer"),"actual replacement candidate dialog"):return
		var replace_dialog:Control=meta(ui,"tactics_candidate_dialog")
		if not await press(meta(replace_dialog,"tactics_candidate_id",replacement),"actual replacement candidate select"):return
		if not await press(meta(replace_dialog,"tactics_offer_confirm"),"actual replacement offer"):return
		check(Role_active(guild)==commander and Guild.tactics_status(game,game.player)["offer"].get("npc_id")==replacement,"old role and pending new candidate")
		card=meta(ui.center,"tactics_role_card")
		if not await press(meta(card,"tactics_role_revoke"),"open revoke against exact old snapshot"):return
		var stale_revoke:Control=meta(ui,"tactics_revoke_dialog")
		check(Guild.actor_action(game,game.get_actor(replacement)) and Role_active(guild)==replacement,"replacement accepts after modal opened")
		if not await press(meta(stale_revoke,"tactics_revoke_confirm"),"actual stale revoke confirm"):return
		check(Role_active(guild)==replacement,"stale literal confirm cannot revoke newly accepted role")
		ui._render_center();await frames();card=meta(ui.center,"tactics_role_card")
	if not await press(meta(card,"tactics_role_revoke"),"revoke opens explicit confirmation"):return
	var revoke:Control=meta(ui,"tactics_revoke_dialog")
	if not check(revoke!=null and revoke.is_visible_in_tree(),"explicit future-only revoke overlay"):return
	await capture("08_revoke")
	check(Role_active(guild)==expected_revoke,"exact current role remains until actual confirm")
	if not await press(meta(revoke,"tactics_revoke_confirm"),"actual confirmed revoke"):return
	check(Role_active(Guild.get_guild(game,gid)).is_empty(),"pointer revocation removes future role")
	if not reload():return
	check(Role_active(Guild.get_guild(game,gid)).is_empty() and Experience.view(game.get_actor(commander))==progress,"role revocation and portfolio durable")
	if not await show_guild():return
	ui._render_center();await frames()
	await capture("09_revoked")
	await press(ui.nav_buttons.get("hero"),"actual own hero navigation")
	var progress_card=meta(ui.center,"tactics_progress_card")
	check(progress_card!=null,"visible separate own tactical XP card")
	if progress_card!=null and await press(meta(progress_card,"tactics_portfolio_open"),"actual own tactical portfolio"):
		portfolio=meta(ui,"tactics_portfolio_dialog");await capture("10_hero_portfolio")
		if portfolio!=null:await press(meta(portfolio,"tactics_modal_close"),"close own portfolio")
func Role_active(guild:Dictionary)->String:
	return str(Guild.tactics_status(game,game.player).get("active",{}).get("npc_id",""))
func stop()->void:
	game.save_enabled=false
	print("TACTICS POINTER QA checks=",checks," failures=",failures," actual_pointer_clicks=",clicks," raw_images=",images)
	quit(failures)
func _run()->void:
	var arg_sizes:Array[Vector2i]=[Vector2i(1280,720),Vector2i(1920,1080),Vector2i(2560,1440)]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("capture="):capture_dir=arg.trim_prefix("capture=")
		if arg.begins_with("size="):
			var bits:PackedStringArray=arg.trim_prefix("size=").split("x")
			if bits.size()==2:arg_sizes=[Vector2i(int(bits[0]),int(bits[1]))]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://tactics_pointer_%d.save"%OS.get_process_id()
	check(game.create_character("QA глава",0,"warrior","QA UI","f2p",5193781).get("ok",false),"actual isolated 1000 NPC world")
	if game.player.is_empty():stop();return
	game.set_speed(0);game.player["gold"]=500;ready("player");game.save_enabled=true
	if not action(game.guild_create("QA Командование",true)):stop();return
	var gid:String=str(game.player["guild_id"]);var ids:Array=[]
	for a in game.npcs:
		if ids.size()>=2:break
		if not str(a.get("guild_id","")).is_empty() or not willing(a):continue
		ready(str(a["id"]))
		if action(Guild.apply(game,a,gid)) and a["guild_id"]==gid:ids.append(a["id"])
	check(ids.size()==2,"actual guild members")
	if ids.size()!=2:stop();return
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5)
	for size in arg_sizes:
		await geometry(size)
		await scenario(gid,ids,str(ids[0]))
		if failures>0:break
		if game.activity_busy("player"):break
		# New valid battle booking, no replay of the previous tactical plan.
		game.activity_process_due_until(Scheduler.now_ms(game)+Scheduler.to_ms(200.0))
	stop()
