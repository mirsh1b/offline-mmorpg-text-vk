extends SceneTree
## Actual Main controls and canonical Game activities in one isolated seeded
## world. Fixture levels/schedules/funds reach a real 5v5; no event is invented.
const S=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Guild=preload("res://scripts/guilds.gd")
var game:Node
var ui:Control
var checks:int=0
var failures:int=0
var clicks:int=0
var long_suffix:int=0
var opened_rear:bool=false
var correction:bool=false

func _initialize()->void:_run.call_deferred()
func ck(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
	else:print("PASS ",msg)
	return ok
func stop()->void:
	if is_instance_valid(game):game.save_enabled=false
	print("BETA9_MANUAL_CHOICE_C02 checks=",checks," failures=",failures," pointer_clicks=",clicks," long_suffix=",long_suffix," rear_exception=",opened_rear," corrected=",correction)
	quit(0 if failures==0 else 1)
func frames(n:int=3)->void:
	for i in n:await process_frame
func find_meta(node:Node,key:String,value:Variant=null)->Control:
	if node is Control and node.is_visible_in_tree() and node.has_meta(key) and (value==null or node.get_meta(key)==value):return node
	for child in node.get_children():
		var found:=find_meta(child,key,value)
		if found!=null:return found
	return null
func find_button(node:Node,title:String)->Button:
	if node is Button and node.is_visible_in_tree() and node.text==title:return node
	for child in node.get_children():
		var found:=find_button(child,title)
		if found!=null:return found
	return null
func pointer(control:Control,enabled:bool=true)->bool:
	if not ck(is_instance_valid(control) and control.is_visible_in_tree() and control is Button and (control.disabled!=enabled),"actual visible control, expected enabled="+str(enabled)):return false
	if is_instance_valid(ui.center_scroll) and ui.center_scroll.is_ancestor_of(control):
		ui.center_scroll.ensure_control_visible(control);await frames(2)
	if not ck(is_instance_valid(control) and control.size.x>1 and control.size.y>1 and root.get_visible_rect().has_point(control.get_global_rect().get_center()),"actual pointer target in viewport"):return false
	var fired:Array=[0]
	control.pressed.connect(func():fired[0]+=1,CONNECT_ONE_SHOT)
	var at:Vector2=control.get_global_rect().get_center()
	var movement:=InputEventMouseMotion.new();movement.position=at;movement.global_position=at;root.push_input(movement,true)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new()
		ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=at;ev.global_position=at
		root.push_input(ev,true);await process_frame
	await frames(2)
	if enabled and fired[0]==1:clicks+=1
	return ck(fired[0]==(1 if enabled else 0),"actual GUI dispatch "+str(control.text if is_instance_valid(control) else "<rebuilt>"))
func active_id()->String:return str(game.activity_status("player").get("active",{}).get("job_id",""))
func has_receipt(id:String)->bool:
	return game.activity_data.get("receipts",[]).filter(func(r):return r.get("id")==id).size()==1
func boundary(id:String,stop_at_choice:bool=true)->bool:
	for i in 12:
		var job:Dictionary=S.job(game,id)
		if job.is_empty():return has_receipt(id)
		if stop_at_choice and job.get("status")=="manual_wait":
			await frames(3);return true
		var due:int=S.next_due_ms(game)
		if due<0 or not game.activity_process_due_until(due).get("ok",false):return false
		await frames(2)
	return false
func exact_choices(snap:Dictionary)->Dictionary:
	var out:Dictionary={}
	for target in snap.choice.get("targets",[]):
		var ready:Array=[]
		for skill in snap.choice.get("skills",[]):
			if target.index in skill.target_indices:ready.append(skill.id)
		if not ready.is_empty():out[int(target.index)]=ready
	return out
func verify_surface(id:String)->bool:
	var job:Dictionary=S.job(game,id);var snap:Dictionary=game.manual_state();var legal:Dictionary=exact_choices(snap)
	if not ck(job.get("status")=="manual_wait" and ui.current_tab=="manual" and not legal.is_empty(),"actual scheduled manual surface"):return false
	var m=ui.manual_ui
	var selected:int=m.selected_target
	if not ck(legal.has(selected) and m.legal_targets==legal and Array(m.visual.team_view._valid_targets)==legal.keys() and m.visual.team_view.target_index==selected,"exact common legal union and field selection"):return false
	var row:Dictionary={}
	for target in snap.choice.targets:
		var idx:int=target.index
		var button:Control=find_meta(ui.center,"target_index",idx)
		if not ck(is_instance_valid(button) and button.disabled==not legal.has(idx),"actual target button reachability"):return false
		if idx==selected:row=target
	var label:Control=find_meta(ui.center,"manual_target_details")
	if not ck(not row.is_empty() and is_instance_valid(label) and ("Щит: %d"%row.shield) in label.text and row.effects.all(func(effect):return effect in label.text),"actual shield/status readout"):return false
	for skill in snap.choice.skills:
		var button:Control=find_meta(ui.center,"skill_id",skill.id)
		var pair:bool=selected==int(snap.choice.recommended_target) and skill.id==snap.choice.recommended_skill
		if not ck(is_instance_valid(button) and button.disabled==not selected in skill.target_indices and button.get_meta("manual_recommended_pair")==pair,"exact skill legality and recommendation pair "+skill.id):return false
	return true

func recap(id:String)->bool:
	var snap:Dictionary=game.manual_state();var es:Array=snap.events
	var actor:int=int(snap.choice.actor_index);var strike:int=-1
	for i in range(es.size()-1,-1,-1):
		if es[i].actor==actor and es[i].kind in ["attack","miss"]:strike=i;break
	if strike<0:return ck(false,"actual personal action after committed decision")
	var round_n:int=es[strike].round
	while strike>0 and es[strike-1].round==round_n and es[strike-1].actor==actor and es[strike-1].kind in ["attack","miss"]:strike-=1
	var later:int=0
	for ev in es:
		if int(ev.round)>round_n:later+=1
	long_suffix=maxi(long_suffix,later)
	var own:Control=find_meta(ui.center,"manual_last_personal_action")
	if not ck(is_instance_valid(own) and int(own.get_meta("manual_last_personal_action"))==strike and str(es[strike].text) in own.text,"personal action retained despite later actual events"):return false
	var old_text:String=own.text;var old_tip:String=own.tooltip_text
	var digest:String=Worker.digest(S.job(game,id).session)
	ui._render_center(true);await frames(3)
	own=find_meta(ui.center,"manual_last_personal_action")
	return ck(is_instance_valid(own) and own.text==old_text and own.tooltip_text==old_tip and Worker.digest(S.job(game,id).session)==digest,"redraw preserves exact personal recap and canonical session digest")

func fixture(a:Dictionary)->void:
	a["level"]=10;a["online"]=true;a["break_until"]=0.0;a["energy"]=100.0;a["energy_time"]=float(game.time_min);a["session_end"]=float(game.time_min)+180.0
	a["time_profile"]={"version":1,"free_time":1.0,"flexibility":1.0,"work_kind":"none","work_start_min":0,"work_duration_min":0,"work_week_mask":0,"sleep_minutes":420}
	var schedule:Dictionary=a.get("schedule",{}).duplicate(true)
	schedule["week_mask"]=127;schedule["week_version"]=2;schedule["active_days"]=7;schedule["windows"]=[{"start":1080.0,"duration":180.0}]
	a["schedule"]=schedule
func social(ticket:Dictionary)->bool:
	return ck(ticket.get("ok",false) and await boundary(str(ticket.get("job_id","")),false),"actual canonical roster reservation "+str(ticket.get("error","")))

func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	if not ck(expected.is_absolute_path() and expected==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/"),"explicit isolated QA data namespace"):stop();return
	Engine.max_fps=60;root.size=Vector2i(1920,1080)
	game=root.get_node_or_null("Game")
	if not ck(game!=null and game.player.is_empty() and root.get_node_or_null("CoopSession")==null,"fresh solo Game autoload"):stop();return
	game.set_process(false);game.activity_worker_count=1;game.save_path="user://beta9_manual_choice_c02.save"
	if not ck(not FileAccess.file_exists(game.save_path) and game.create_character("QA Combat",0,"assassin","QA Combat World","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new seeded world with 1000 NPCs"):stop();return
	game.set_speed(0)
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main scene entry"):stop();return
	await frames(8);ui=current_scene
	if not ck(is_instance_valid(ui) and is_instance_valid(ui.center),"actual Main controls"):stop();return
	if not await pointer(ui.nav_buttons.get("dungeon")) or not await pointer(ui.header_labels.get("manual_toggle")):stop();return
	if not await pointer(find_meta(ui.center,"timed_action","player_dungeon")):stop();return
	var id:String=active_id()
	if not ck(not id.is_empty() and await boundary(id) and verify_surface(id),"actual one-player dungeon decision through Main"):stop();return
	var chosen:Control=find_meta(ui.center,"skill_id","basic")
	if not await pointer(chosen):stop();return
	if not ck(await boundary(id),"canonical accepted solo decision reaches next boundary"):stop();return
	if not S.job(game,id).is_empty():
		if not await pointer(ui.manual_ui.auto_control):stop();return
	if not ck(await boundary(id,false) and has_receipt(id),"actual solo result settles exactly once"):stop();return
	game.set_speed(0)
	if ui.current_tab=="battle" and not await pointer(find_button(ui.center,"‹ Вернуться")):stop();return
	# Two true guilds with actual persistent players. We set only the isolated
	# QA circumstances needed to exercise a longer group fight.
	fixture(game.player);game.player.gold=maxi(250,int(game.player.gold))
	game.player["level"]=18
	if not await social(game.set_combat_formation("back")) or not ck(game.player.get("combat_formation")=="back","actual player chooses and settles rear tactical position"):stop();return
	var ids:Array=[]
	for cls in ["warrior","warrior","mage","archer","warrior","warrior","berserker","mage","archer"]:
		for npc in game.npcs:
			if Guild.guild_of(game,npc).is_empty() and npc.class_id==cls and str(npc.id) not in ids:
				ids.append(str(npc.id));break
	if not ck(ids.size()==9,"nine independent actual unaligned NPCs"):stop();return
	for id0 in ids:fixture(game.get_actor(id0))
	if not await social(game.guild_create("QA Combat Left",true)):stop();return
	var own:Dictionary=Guild.guild_of(game,game.player)
	if not await social(game.guild_set_recruit_policy(Guild.capacity(own),"mass",true,1)):stop();return
	for a in ids.slice(0,4):
		if not await social(Guild.apply(game,game.get_actor(a),str(own.id))):stop();return
	var chief:Dictionary=game.get_actor(ids[4]);chief.gold=maxi(250,int(chief.gold))
	if not await social(Guild.create(game,chief,"QA Combat Right",true)):stop();return
	var rival:Dictionary=Guild.guild_of(game,chief)
	if not await social(Guild.set_recruit_policy(game,chief,Guild.capacity(rival),"mass",true,1)):stop();return
	for a in ids.slice(5,9):
		if not await social(Guild.apply(game,game.get_actor(a),str(rival.id))):stop();return
	own["next_war_at"]=float(game.time_min);rival["next_war_at"]=float(game.time_min)
	var roster:Array=["player"]+ids.slice(0,4)
	var war:Dictionary=game.guild_war(str(rival.id),roster,true)
	if not ck(war.get("ok",false) and war.get("pending",false),"actual 5v5 manual Game reservation "+str(war.get("error",""))):stop();return
	id=str(war.job_id)
	if not ck(await boundary(id) and game.manual_state().units.size()==10 and verify_surface(id),"real 5v5 manual UI"):stop();return
	var first:Dictionary=game.manual_state();var legal:Dictionary=exact_choices(first)
	var blocked:int=-1
	for target in first.choice.targets:
		if not legal.has(target.index):blocked=int(target.index);break
	var digest:String=Worker.digest(S.job(game,id).session)
	var current:int=ui.manual_ui.selected_target
	if not ck(blocked>=0 and "Защищён" in find_meta(ui.center,"target_index",blocked).tooltip_text,"actual rear protected for available skills"):stop();return
	if not await pointer(find_meta(ui.center,"target_index",blocked),false):stop();return
	if not ck(ui.manual_ui.selected_target==current and Worker.digest(S.job(game,id).session)==digest,"protected click no canonical or selection mutation"):stop();return
	var alternative:int=-1
	for candidate in legal:
		if int(candidate)!=int(first.choice.recommended_target):alternative=int(candidate);break
	if alternative>=0:
		if not await pointer(find_meta(ui.center,"target_index",alternative)):stop();return
		if not ck(ui.manual_ui.selected_target==alternative and Worker.digest(S.job(game,id).session)==digest and verify_surface(id),"actual alternative target updates pair/legality without mutation"):stop();return
	for turn in 5:
		var current_snap:Dictionary=game.manual_state()
		var rear:int=-1
		for skill in current_snap.choice.skills:
			if skill.id=="primary":
				for candidate in skill.target_indices:
					if "basic" not in exact_choices(current_snap).get(candidate,[]):rear=int(candidate);break
		if rear>=0:
			if not await pointer(find_meta(ui.center,"target_index",rear)):stop();return
			if not ck(find_meta(ui.center,"skill_id","basic").disabled and not find_meta(ui.center,"skill_id","primary").disabled and verify_surface(id),"real unlocked ranged exception, basic blocked"):stop();return
			opened_rear=true
		var skill_id:String="primary" if rear>=0 else "basic"
		if not await pointer(find_meta(ui.center,"skill_id",skill_id)):stop();return
		if not ck(await boundary(id),"real manually issued group action reaches next boundary"):stop();return
		if S.job(game,id).is_empty():break
		if not verify_surface(id) or not await recap(id):stop();return
		if opened_rear and rear>=0:
			var next:Dictionary=game.manual_state();var next_legal:Dictionary=exact_choices(next)
			if not next_legal.has(rear):
				correction=ui.manual_ui.selected_target!=rear and next_legal.has(ui.manual_ui.selected_target)
			break
	if not ck(opened_rear and correction and long_suffix>6,"actual long NPC suffix, real rear exception, and corrected selection"):stop();return
	var pending:Dictionary=S.job(game,id)
	if not ck(pending.get("status")=="manual_wait","actual pending manual deadline"):stop();return
	var disk_before:Dictionary=game._read_save_data(game._save_absolute())
	if not ck(disk_before.get("activity_data",{}).get("jobs",{}).get(id,{}).get("digest")==pending.get("digest"),"actual committed decision durable before timeout"):stop();return
	if not ck(game.activity_process_due_until(int(pending.deadline_ms)).get("ok",false) and await boundary(id,false) and has_receipt(id),"actual 60s timeout autobattle finalizes exactly once"):stop();return
	var disk_after:Dictionary=game._read_save_data(game._save_absolute())
	if not ck(disk_after.get("activity_data",{}).get("receipts",[]).filter(func(r):return r.get("id")==id).size()==1,"actual group receipt saved once"):stop();return
	stop()
