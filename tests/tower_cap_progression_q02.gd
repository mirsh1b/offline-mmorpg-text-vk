extends "res://tests/beta9_manual_choice_c02_qa.gd"
## Real isolated Main and Game scheduler. Floor99 is an explicit test fixture;
## floor100 is won via the ordinary actual UI action, not an injected result.
const E=preload("res://scripts/economy.gd")
var requested:=Vector2i(1920,1080)
var out:=""
var source_sha:=""
var reproduce_old:=false
var originals:=0

func label_with(node:Node,needle:String)->Label:
	if node is Label and node.is_visible_in_tree() and needle in node.text:return node
	for child in node.get_children():
		var found:=label_with(child,needle)
		if found!=null:return found
	return null

func _raw(name:String)->bool:
	if out.is_empty():return true
	await frames(4)
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	var path:=out.path_join(name+".png")
	if not ck(image!=null and not image.is_empty() and image.get_size()==requested and image.save_png(path)==OK,"original native "+name):return false
	originals+=1
	return true

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":requested=Vector2i(1600,900)
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
		if arg=="--reproduce-old":reproduce_old=true
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(xdg.is_absolute_path() and OS.get_environment("RUBEZH_SOLO_QA_XDG")==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated test data only"):stop();return
	if not out.is_empty() and not ck(out.is_absolute_path() and source_sha.length()==40 and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(out)==OK,"pinned source and native renderer"):stop();return
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false;game.save_path="user://q02_tower_cap.save"
	if not ck(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone fixture only"):stop();return
	if not ck(game.create_character("Дозорный QA",0,"archer","QA Tower","f2p",38391671).get("ok",false) and game.npcs.size()==1000,"actual new seeded solitary world"):stop();return
	game.set_speed(0);root.borderless=true;root.position=Vector2i.ZERO;root.size=requested
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual native Main scene"):stop();return
	await frames(8);ui=current_scene
	if not ck(root.size==requested and not ui.manual_mode,"requested viewport, normal battle mode"):stop();return
	if not await pointer(ui.nav_buttons.get("tower")):stop();return
	var challenge:Control=find_meta(ui.center,"timed_action","player_tower")
	if not ck(ui.current_tab=="tower" and game.player.tower==0 and is_instance_valid(challenge) and not challenge.disabled and label_with(ui.center,"Этаж 1 ·")!=null,"fresh actual floor1 challenge"):stop();return
	if not await _raw("tower-start"):stop();return
	if reproduce_old:
		game.player.tower=100;ui._render_center();await frames(5)
		challenge=find_meta(ui.center,"timed_action","player_tower")
		if not ck(is_instance_valid(challenge) and not challenge.disabled and label_with(ui.center,"Этаж 101 ·")!=null,"reproduced old impossible floor101 button"):stop();return
		var energy:int=game.energy_of();var jobs:int=game.activity_data.jobs.size()
		if not await pointer(challenge):stop();return
		ck(game.player.tower==100 and game.energy_of()==energy and game.activity_data.jobs.size()==jobs and active_id().is_empty(),"real canonical refusal: no action, energy or new progress")
		await _raw("tower-old-blocker")
		stop();return
	game.player.level=100;game.player.xp=0;game.player.tower=99
	var rng:=RandomNumberGenerator.new();rng.seed=4100
	for slot in E.SLOTS:
		var item:=E.generate_item(100,[0,0,0,0,100,0],rng,"QA tower fixture",slot,"archer")
		if not ck(E.assign_reward_item(game.player,item,"q02_tower_"+slot).get("ok",false) and E.equip(game.player,item.id).get("ok",false),"actual generated owned and equipped "+slot):stop();return
	ui._render_center();await frames(6)
	challenge=find_meta(ui.center,"timed_action","player_tower")
	if not ck(is_instance_valid(challenge) and not challenge.disabled and label_with(ui.center,"Этаж 100 · Судья башни — 100")!=null,"actual final legal floor100 challenge"):stop();return
	if not await _raw("tower-final-challenge"):stop();return
	var previous_energy:int=game.energy_of()
	if not await pointer(challenge):stop();return
	var job_id:=active_id()
	if not ck(not job_id.is_empty() and S.job(game,job_id).kind=="tower" and game.player.tower==99 and game.energy_of()==previous_energy-15,"actual final floor reservation and energy; no premature clear"):stop();return
	if not ck(await boundary(job_id,false) and has_receipt(job_id) and game.player.tower==100,"actual canonical floor100 victory and settled receipt"):stop();return
	if ui.current_tab=="battle" and not await pointer(find_button(ui.center,"‹ Вернуться")):stop();return
	if not await pointer(ui.nav_buttons.get("tower")):stop();return
	if not ck(ui.current_tab=="tower" and label_with(ui.center,"БАШНЯ ПОКОРЕНА")!=null and label_with(ui.center,"100 / 100")!=null,"true terminal tower presentation"):stop();return
	if not ck(find_meta(ui.center,"timed_action","player_tower")==null and label_with(ui.center,"Этаж 101")==null and active_id().is_empty(),"no nonexistent floor or challenge"):stop();return
	var rows:Array=E.tower_milestone_catalog(game.player)
	var last:Array=rows.filter(func(m):return int(m.floor)==100)
	if not ck(last.size()==1 and last[0].claimed and not last[0].can_claim,"real floor100 milestone receipt once"):stop();return
	var claimable:=rows.filter(func(m):return m.can_claim)
	if not ck(not claimable.is_empty() and is_instance_valid(find_meta(ui.center,"timed_action","claim_tower_milestone")),"earlier genuinely unclaimed milestones remain accessible"):stop();return
	var before:=Worker.digest([game.player,game.activity_data,game.rng.state])
	await frames(8)
	if not ck(Worker.digest([game.player,game.activity_data,game.rng.state])==before and not FileAccess.file_exists(game.save_path),"finished view is read-only and no QA or user save written"):stop();return
	await _raw("tower-complete")
	stop()

func stop()->void:
	if is_instance_valid(game):game.save_enabled=false
	print("Q02_TOWER_CAP source=",source_sha," old=",reproduce_old," size=",requested," renderer=",DisplayServer.get_name()," checks=",checks," failures=",failures," originals=",originals," clicks=",clicks)
	quit(0 if failures==0 else 1)
