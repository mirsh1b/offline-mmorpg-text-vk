extends SceneTree
## Actual real-Game, real scene pointer, guild plan/typed receipt and old-page
## private row revocation. No real player save; QA availability only.
const S=preload("res://scripts/activity_scheduler.gd")
const G=preload("res://scripts/guilds.gd")
const C=preload("res://scripts/world_chat.gd")
const D=preload("res://scripts/world_dialogue.gd")
const P=preload("res://scripts/receipt_provenance.gd")
const W=preload("res://scripts/activity_combat_worker.gd")
var game:Node
var ui:Control
var checks:=0
var failures:=0
var clicks:=0
var label:="guild_privacy"
func _initialize()->void:_run.call_deferred()
func check(ok:bool,message:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label," ",message)
	return ok
func frames(n:int=3)->void:
	for i in n:await process_frame
func find_button(node:Node,caption:String)->Button:
	if node is Button and node.text==caption and node.is_visible_in_tree():return node
	for child in node.get_children():
		var found:Button=find_button(child,caption)
		if found!=null:return found
	return null
func find_input(node:Node,caption:String)->LineEdit:
	if node is LineEdit and node.placeholder_text==caption and node.is_visible_in_tree():return node
	for child in node.get_children():
		var found:LineEdit=find_input(child,caption)
		if found!=null:return found
	return null
func contains_text(node:Node,fragment:String)->bool:
	if node is Label or node is RichTextLabel:
		if node.is_visible_in_tree() and str(node.text).contains(fragment):return true
	for child in node.get_children():
		if contains_text(child,fragment):return true
	return false
func press(button:Button,desc:String)->bool:
	if not check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled,"actionable "+desc):return false
	if ui.center.is_ancestor_of(button):
		ui.center_scroll.ensure_control_visible(button)
		await frames(2)
	if not is_instance_valid(button):return check(false,"stale button "+desc)
	var pos:Vector2=button.get_global_rect().get_center()
	if ui.center.is_ancestor_of(button):
		var panel:Rect2=ui.center_scroll.get_global_rect()
		if not check(pos.x>=panel.position.x and pos.x<=panel.end.x,"inside horizontal visible chat panel "+desc):return false
	var count:=[0]
	button.pressed.connect(func():count[0]+=1,CONNECT_ONE_SHOT)
	var motion:=InputEventMouseMotion.new();motion.position=pos;motion.global_position=pos;root.push_input(motion,true)
	await frames(1)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down;event.position=pos;event.global_position=pos;root.push_input(event,true)
		await frames(1)
	await frames(2)
	if count[0]==1:clicks+=1
	print("POINTER ",label," ",desc," pos=",pos," count=",count[0])
	return check(count[0]==1,"exactly one real pointer dispatch "+desc)
func _advance(ms:int)->bool:
	var result:Dictionary=game.activity_process_due_until(ms)
	return check(result.get("ok",false),"actual canonical due "+str(ms)+" "+str(result.get("error","")))
func _settle(ticket:Dictionary)->bool:
	if not check(ticket.get("ok",false) and ticket.get("pending",false),"real reservation "+str(ticket.get("error",""))):return false
	var job:Dictionary=S.job(game,ticket["job_id"])
	return _advance(job["end_ms"])
func _ready_npc(a:Dictionary)->void:
	# Explicit QA availability window, not a fabricated guild plan, reward,
	# calendar RSVP, battle or chat receipt. Existing scheduler still acts.
	a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min;a["session_end"]=game.time_min+120.0;a["break_until"]=0.0
	a["time_profile"]["work_kind"]="none";a["time_profile"]["work_duration_min"]=0;a["time_profile"]["work_week_mask"]=0
	a["schedule"]["week_mask"]=127;a["schedule"]["windows"]=[{"start":0.0,"duration":1440.0}]
	S.transition_presence(game,str(a["id"]),true)
func _populate(guild:Dictionary)->bool:
	for a in game.npcs:
		if guild["members"].size()>=3:break
		if not str(a.get("guild_id","")).is_empty() or int(a["level"])<int(guild.get("min_level",1)):continue
		_ready_npc(a)
		if not _settle(G.apply(game,a,str(guild["id"]))):return false
	for a in G.members(game,str(guild["id"])):_ready_npc(a)
	return check(guild["members"].size()>=3,"actual three NPC members through canonical joins")
func _row(guild:Dictionary,speaker_id:String)->Dictionary:
	var a:Dictionary=game.get_actor(speaker_id);a["profile"]["sociability"]=1.0;a["identity"]["chat_style"]="Спокойный"
	var before:int=game.chat.size()
	C.say(game,a,"В нашей гильдии %d участников; игровая минута %.2f."%[guild["members"].size(),game.time_min],1.0,"Гильдия",{"kind":"plan","focus":"Гильдия"})
	if not check(game.chat.size()==before+1 and game.chat.back().get("actor_id")==speaker_id and game.chat.back().get("channel")=="Гильдия","actual private source row emitted once"):return {}
	return game.chat.back().duplicate(true)
func _row_button(node:Node,body:String)->Button:
	if node is Label and node.is_visible_in_tree() and node.text==body:
		var cursor:Node=node
		while cursor!=ui.center and cursor!=null:
			if cursor is PanelContainer:
				var button:Button=find_button(cursor,"Ответить")
				if button!=null:return button
			cursor=cursor.get_parent()
	for child in node.get_children():
		var found:Button=_row_button(child,body)
		if found!=null:return found
	return null
func _raw(path:String,data:Dictionary)->bool:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	f.store_var(data,false);f.flush();var result:bool=f.get_error()==OK;f.close();return result
func _reject_copy(good:String,copy:Dictionary,suffix:String)->bool:
	var path:String="user://post_beta_guild_pointer_invalid_%s_%d.save"%[suffix,OS.get_process_id()]
	if not check(_raw(path,copy),"isolated tampered copy "+suffix):return false
	var digest:String=FileAccess.get_sha256(path);var stable:String=W.digest([game.player,game.guilds,game.chat,game.rng.state,game.dialogue_messages()])
	game.save_path=path
	var denied:bool=not game.load_game(false) and W.digest([game.player,game.guilds,game.chat,game.rng.state,game.dialogue_messages()])==stable and not game.save_game() and FileAccess.get_sha256(path)==digest
	game.save_path=good
	return check(denied and game.load_game(false),"reject staged tamper without live mutation or overwrite "+suffix)
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var good:String="user://post_beta_guild_pointer_%d.save"%OS.get_process_id();game.save_path=good
	if not check(game.create_character("QA приватный чат",0,"warrior","QA гильдия","f2p",809217).get("ok",false) and game.npcs.size()==1000,"actual synthetic 1000 NPC world"):quit(1);return
	game.set_speed(0)
	var pools:Array=[]
	for g in game.guilds:
		if bool(g.get("open",false)) and int(g.get("min_level",1))<=int(game.player["level"]) and G.capacity(g)>=4 and g["members"].size()<G.capacity(g):pools.append(g)
		if pools.size()==2:break
	if not check(pools.size()==2,"two actual open guilds for real planned war/raid"):quit(1);return
	var own:Dictionary=pools[0];var rival:Dictionary=pools[1];var gid:String=own["id"];var rival_id:String=rival["id"]
	if not _populate(own) or not _populate(rival):quit(1);return
	var speaker_id:String=own["members"][1];var outsider_id:String=rival["members"][1]
	game.save_enabled=true
	if not _settle(game.guild_apply(gid)):quit(1);return
	var joined:float=float(game.player["guild_joined_at"])
	if not _advance(S.now_ms(game)+12000):quit(1);return
	var source:Dictionary=_row(own,speaker_id)
	if source.is_empty():quit(1);return
	# Real planner creates the source using the exact current online rosters
	# and ordinary cooldowns. Only synthetic scheduling preconditions set.
	var manager:Dictionary=G._npc_manager(game,own)
	own["next_plan_at"]=game.time_min;own["next_war_at"]=game.time_min;rival["next_war_at"]=game.time_min
	if not check(not manager.is_empty() and (G._plan_valid(own,game.time_min) or G._schedule_plan(game,own,manager)),"actual Guild planner generated current eligible window"):quit(1);return
	var plan:Dictionary=own["activity_plan"].duplicate(true)
	if not check(not plan.is_empty() and game.save_game(),"actual current planned event persisted"):quit(1);return
	root.size=Vector2i(1920,1080);ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	if not await press(ui.nav_buttons.get("chat"),"open actual full chat") or not await press(find_button(ui.center,"Гильдия"),"actual guild tab") or not await press(_row_button(ui.center,source["text"]),"select actual private source row"):quit(1);return
	check(ui.chat_ui.selected_context==source and contains_text(ui.center,source["text"]),"exact current selected private source displayed")
	var before_gold:int=game.player["gold"];var before_xp:int=game.player["xp"];var prior_chat:int=game.chat.size();var preview:Dictionary=game.contextual_dialogue_preview(speaker_id,"ask_guild_plan",plan["id"],"guild")
	if not check(preview.get("ok",false),"actual typed guild plan source and current audience"):quit(1);return
	# QA-only controlled canonical clock error, not an actual user/world fault.
	# A blocked NEW typed action cannot reserve, pay, consume RNG or publish.
	var old_error:String=game._activity_clock_error;game._activity_clock_error="QA: stopped canonical clock"
	var stopped_hash:String=W.digest([game.player,game.guilds,game.activity_data,game.rng.state,game.time_min,game.chat,game._provenance.archive_for_save()])
	var blocked_preview:Dictionary=game.contextual_dialogue_preview(speaker_id,"ask_guild_plan",plan["id"],"guild")
	var blocked_option:bool=false;var generic_raid:bool=false
	for option in game.chat_replies("Гильдия",speaker_id,source):
		if option["id"]=="typed:ask_guild_plan" and not option["enabled"] and str(option.get("error","")).contains("Игровые часы остановлены"):blocked_option=true
		if option["id"]=="raid":generic_raid=true
	check(not blocked_preview.get("ok",false) and str(blocked_preview.get("error","")).contains("Игровые часы остановлены") and blocked_option and not generic_raid,"actual stopped clock disables exact typed preview/option and suppresses generic fallback")
	check(not game.contextual_dialogue(speaker_id,"ask_guild_plan",plan["id"],"guild",preview["context"]).get("ok",false) and not game.chat_reply("typed:ask_guild_plan",speaker_id,"Гильдия",preview["context"]).get("ok",false) and not game.activity_start_simple(game.player,"chat_reply",preview["context"]).get("ok",false),"all typed entry points reject stopped-clock new reservation")
	check(W.digest([game.player,game.guilds,game.activity_data,game.rng.state,game.time_min,game.chat,game._provenance.archive_for_save()])==stopped_hash,"actual blocked typed attempts leave canonical state/clock/receipt exact")
	game._activity_clock_error=old_error;ui._refresh_live();await frames(3)
	if not await press(find_button(ui.center,"Есть ли уже окно гильдии?"),"typed actual guild reply"):quit(1);return
	var job_id:String=game.activity_data["busy"].get("player","");var job:Dictionary=S.job(game,job_id)
	if not check(job.get("kind")=="chat_reply" and job.get("context")==preview["context"] and int(job["end_ms"])-int(job["start_ms"])==1000 and game.dialogue_messages().is_empty(),"one exact real typed guild reservation, no premature messages"):quit(1);return
	game._activity_clock_error="QA: stopped with frozen booking"
	var booked_hash:String=W.digest([game.activity_data,game.player,game.rng.state,game.time_min,game._provenance.archive_for_save()])
	check(not game.contextual_dialogue(speaker_id,"ask_guild_plan",plan["id"],"guild",preview["context"]).get("ok",false) and S.job(game,job_id)==job and W.digest([game.activity_data,game.player,game.rng.state,game.time_min,game._provenance.archive_for_save()])==booked_hash,"stopped-clock new attempt cannot disturb already booked exact typed action")
	game._activity_clock_error=old_error
	if not check(game.load_game(false) and S.job(game,job_id).get("context")==preview["context"],"pending actual typed guild action reloads exact context"):quit(1);return
	if not _advance(job["end_ms"]):quit(1);return
	var messages:Array=game.dialogue_messages()
	if not check(messages.size()==2 and messages[0]["channel"]=="Гильдия" and messages[1]["channel"]=="Гильдия" and messages[1]["dialogue_receipt"]==job_id and game.activity_data["receipts"].back()["id"]==job_id,"two actual durable private rows on same real receipt"):quit(1);return
	var typed_text:String=messages[1]["text"]
	check(game.chat.size()==prior_chat and game.player["gold"]==before_gold and game.player["xp"]==before_xp and G.get_guild(game,gid)["activity_plan"]["reserved_ids"]==plan["reserved_ids"],"typed guild reply creates no generic chatter, money, XP or RSVP")
	check(game.save_game() and game.load_game(false) and game.dialogue_messages()==messages,"actual typed guild receipt survives durable reload")
	print("TYPED_GUILD_DURABLE_PREFIX ",checks-failures,"/",checks," receipt=",job_id," messages=",messages.size())
	# Populate >14 genuine private rows using the actual legal quick reply
	# and exact unchanged per-player game cooldown. No synthetic chat row.
	for i in 7:
		# Ordinary WorldChat uses the original floating game-minute gap. Advance
		# strictly beyond its 15-second floor (never bypass/reset the cooldown).
		# There is no forced presence during the refill; actual availability wins.
		if not _advance(S.now_ms(game)+16000):quit(1);return
		var actor:Dictionary=game.get_actor(speaker_id)
		var options:Array=game.chat_replies("Гильдия",speaker_id,source)
		var available:bool=false
		for option in options:
			if option["id"]=="build" and option.get("enabled",false):available=true
		print("OLDER_HISTORY_SOURCE ",i," now=",game.time_min," last=",game.player.get("last_quick_reply")," online=",actor.get("online",false)," exact_row=",source in game.chat," options=",options.map(func(o):return [o.get("id"),o.get("enabled"),o.get("cooldown_remaining")]))
		if not check(available and source in game.chat and game.chat_entry_visible(source,"Гильдия"),"actual legal ordinary source for older history"):quit(1);return
		if not _settle(game.chat_reply("build",speaker_id,"Гильдия",source)):quit(1);return
	ui._refresh_live();await frames(3)
	if not check(ui.chat_ui._entries().size()>14,"actual private full history now has older page"):quit(1);return
	if not await press(find_button(ui.center,"Старые ›"),"navigate actual older private page") or not await press(_row_button(ui.center,typed_text),"select exact old typed receipt row"):quit(1);return
	check(ui.chat_ui.history_page>0 and ui.chat_ui.selected_context==messages[1] and contains_text(ui.center,typed_text),"older full selected typed private text actually visible")
	# Canonical leave while an older selected page exists. Simulates domain
	# completion during a stale page, not a UI-only membership mutation.
	if not _settle(game.guild_leave()):quit(1);return
	ui._refresh_live();await frames(3)
	check(game.dialogue_messages().is_empty() and ui.chat_ui.selected_context.is_empty() and ui.chat_ui.selected_target=="" and not contains_text(ui.center,typed_text) and not contains_text(ui.center,source["text"]) and not str(ui.chat_ui.rich.text).contains(typed_text),"actual leave redacts cached old full/compact selected/history even older page")
	if not _settle(game.guild_apply(gid)):quit(1);return
	check(float(game.player["guild_joined_at"])>joined and game.dialogue_messages().is_empty(),"actual same-guild new tenure denies durable earlier typed receipt")
	ui._refresh_live();await frames(3)
	check(not contains_text(ui.center,typed_text) and ui.chat_ui.selected_context.is_empty(),"same-guild rejoin no stale full text/target")
	if not await press(ui.nav_buttons.get("city"),"navigate out to compact chat"):quit(1);return
	if not ui.chat_expanded:
		if not await press(ui.chat_toggle,"open compact chat"):quit(1);return
	check(ui.chat_ui.rich.is_visible_in_tree() and not str(ui.chat_ui.rich.text).contains(typed_text) and not str(ui.chat_ui.compact_context.text).contains(str(game.get_actor(speaker_id)["nick"])) and ui.chat_ui._options().is_empty(),"actual compact private view has no old selected sender/text/quick reply")
	if not await press(ui.nav_buttons.get("chat"),"re-enter full private chat"):quit(1);return
	check(not contains_text(ui.center,typed_text) and not contains_text(ui.center,source["text"]),"full navigation cannot revive revoked selected context")
	if not _advance(S.now_ms(game)+12000):quit(1);return
	var current:Dictionary=_row(G.get_guild(game,gid),str(G.get_guild(game,gid)["members"][2]))
	if current.is_empty():quit(1);return
	ui._refresh_live();await frames(3)
	check(game.chat_entry_visible(current,"Гильдия") and contains_text(ui.center,current["text"]) and not contains_text(ui.center,typed_text),"new actual tenure row visible without restoring old history")
	# Equal guild_id alone is not roster authority. Synthetic outsider string
	# mutation is restored immediately, then actual corrupt save is rejected.
	var outsider:Dictionary=game.get_actor(outsider_id);var old_gid:String=outsider["guild_id"];outsider["guild_id"]=gid
	var hash_before:String=W.digest([game.player,game.chat,game.rng.state])
	check(game.chat_replies("Гильдия",outsider_id,{}).is_empty() and not game.chat_reply("build",outsider_id,"Гильдия",{}).get("ok",false),"mismatched roster string cannot create private query/reply")
	C.say(game,outsider,"Неавторизованная реплика",1.0,"Гильдия",{"kind":"plan"})
	check(W.digest([game.player,game.chat,game.rng.state])==hash_before,"false roster private emission rejected before RNG/row")
	outsider["guild_id"]=old_gid
	if not check(game.save_game() and game.load_game(false) and game.dialogue_messages().is_empty(),"actual old typed receipt remains hidden after new-tenure save reload"):quit(1);return
	var saved:Dictionary=game._read_save_data(good)
	var bad:Dictionary=saved.duplicate(true)
	for a in bad["npcs"]:
		if a["id"]==outsider_id:a["guild_id"]=gid;break
	check(_reject_copy(good,bad,"roster"),"actual bidirectional guild save integrity")
	bad=saved.duplicate(true)
	for row in bad["chat"]:
		if row==current:row["guild_audience_tenure"][outsider_id]=game.get_actor(outsider_id)["guild_joined_at"];break
	check(_reject_copy(good,bad,"ordinary_audience"),"structurally valid false source audience rejected")
	bad=saved.duplicate(true)
	var entry:Dictionary=bad["provenance"]["dialogue"]["entries"][0]
	entry["intent"]["audience"]["members"].append(outsider_id);entry["intent"]["audience"]["members"].sort();entry["intent"]["audience"]["tenures"][outsider_id]=game.get_actor(outsider_id)["guild_joined_at"]
	entry["proof"]["context_digest"]=W.digest(D._context(entry["intent"]));entry["proof"]["seal"]=P.seal(entry["proof"],"seal");entry["seal"]=P.seal(entry,"seal")
	check(_reject_copy(good,bad,"typed_audience"),"self-resealed typed impossible current guild audience rejected")
	game.save_enabled=false
	print("POST_BETA_GUILD_CHAT_POINTER ",checks-failures,"/",checks," checks; pointer dispatches=",clicks," failures=",failures)
	quit(failures)
