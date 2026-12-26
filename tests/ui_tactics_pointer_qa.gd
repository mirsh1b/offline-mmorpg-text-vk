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
func press(b:BaseButton,title:String)->bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"actionable "+title):return false
	var parent:Node=b.get_parent()
	while parent!=null:
		if parent is ScrollContainer:
			parent.ensure_control_visible(b);await frames(2)
		parent=parent.get_parent()
	if not check(is_instance_valid(b),"live "+title):return false
	var receipt:Array=[0]
	b.pressed.connect(func():receipt[0]+=1,CONNECT_ONE_SHOT)
	var viewport:Viewport=b.get_viewport()
	var rect:Rect2=b.get_global_rect()
	var pos:Vector2=rect.get_center()
	if viewport==root and not check(Rect2(Vector2.ZERO,ui.size).encloses(rect),"actual button fully within logical viewport "+title,rect):return false
	var movement:=InputEventMouseMotion.new();movement.position=pos;movement.global_position=pos
	viewport.push_input(movement,true);await frames(1)
	for down in [true,false]:
		var event:=InputEventMouseButton.new();event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down;event.position=pos;event.global_position=pos
		viewport.push_input(event,true);await frames(1)
	await frames(2)
	if receipt[0]==1:clicks+=1
	return check(receipt[0]==1,"one real pointer dispatch "+title,[receipt[0],pos])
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
	await capture("01_role_empty")
	if not await press(meta(card,"tactics_role_offer"),"open real candidates"):return
	var dialog:Control=meta(ui,"tactics_candidate_dialog")
	if not check(dialog!=null and dialog.is_visible_in_tree(),"real bounded candidate overlay"):return
	var modal_panel:Control=meta(dialog,"tactics_modal_panel")
	check(is_instance_valid(modal_panel) and Rect2(Vector2.ZERO,ui.size).encloses(modal_panel.get_global_rect()),"candidate modal fully visible in root viewport")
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
	if not await press(meta(ui.center,"tactics_delegation_toggle"),"explicit delegate switch"):return
	var dispatch:BaseButton=meta(ui.center,"tactics_plan_dispatch","guild_raid")
	if not await press(dispatch,"request exact real plan"):return
	var plan_dialog:Control=meta(ui,"tactics_plan_dialog")
	if not check(plan_dialog!=null and plan_dialog.is_visible_in_tree(),"actual consent overlay"):return
	var consent_panel:Control=meta(plan_dialog,"tactics_modal_panel")
	check(is_instance_valid(consent_panel) and Rect2(Vector2.ZERO,ui.size).encloses(consent_panel.get_global_rect()),"consent modal fully visible in root viewport")
	check(meta(plan_dialog,"tactics_consent_actor",commander)!=null,"commander is actual prepared participant")
	for id in ["player"]+ids:check(meta(plan_dialog,"tactics_consent_actor",id)!=null,"real consent roster "+str(id))
	await capture("05_consents")
	if not await press(meta(plan_dialog,"tactics_plan_confirm"),"confirm exact consent and book"):return
	guild=Guild.get_guild(game,gid)
	var job_id:String=str(guild.get("pending_activity",""));var job:Dictionary=Scheduler.job(game,job_id)
	if not check(not job.is_empty() and job.get("context",{}).get("tactic_plan",{}).get("issuer_id")==commander,"actual canonical GUI-booked command"):return
	var seal:String=job["context"]["tactic_plan"]["seal"]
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
	if not await press(meta(card,"tactics_role_revoke"),"revoke opens explicit confirmation"):return
	var revoke:Control=meta(ui,"tactics_revoke_dialog")
	if not check(revoke!=null and revoke.is_visible_in_tree(),"explicit future-only revoke overlay"):return
	await capture("08_revoke")
	check(Role_active(guild)==commander,"no action until actual confirm")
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
