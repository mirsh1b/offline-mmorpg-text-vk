extends "res://tests/beta9_party_ui_c02_qa.gd"
## Actual MAIN directory/roster interactions. Level and availability fixtures
## are isolated; all memberships/applications use canonical timed receipts.
var surface_size:=Vector2i(1920,1080)
var output_dir:String=""
func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":surface_size=Vector2i(1600,900)
		if arg.begins_with("--out="):output_dir=arg.trim_prefix("--out=")
	super._initialize()

func capture(label:String)->bool:
	if output_dir.is_empty():return true
	await RenderingServer.frame_post_draw
	var image:Image=root.get_texture().get_image()
	return ck(image!=null and image.get_size()==surface_size and DisplayServer.window_get_size()==surface_size and image.save_png(output_dir.path_join(label+".png"))==OK,"native PNG "+label+" "+str(surface_size))

func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated native save"):stop();return
	root.size=surface_size;game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_path="user://q06_directory.save"
	if not ck(game.player.is_empty() and game.create_character("QA Герой",0,"warrior","QA мир","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual isolated 1000 NPC world"):stop();return
	game.set_speed(0);fixture(game.player,12)
	var actors:Array=[]
	for npc in game.npcs:
		if Party.party_of(game,npc).is_empty():actors.append(npc)
		if actors.size()==4:break
	if not ck(actors.size()==4,"real NPC actors"):stop();return
	for npc in actors:fixture(npc,12)
	var open_leader:Dictionary=actors[0];var closed_leader:Dictionary=actors[1];var full_leader:Dictionary=actors[2];var recruit:Dictionary=actors[3]
	if not await action(Party.create(game,open_leader,"Северный дозор",true,3)) or not await action(Party.create(game,closed_leader,"Братство рассвета",false,3)) or not await action(Party.create(game,full_leader,"Золотая стража",true,2)):stop();return
	var gopen:Dictionary=Party.party_of(game,open_leader);var gclosed:Dictionary=Party.party_of(game,closed_leader);var gfull:Dictionary=Party.party_of(game,full_leader)
	for leader in [open_leader,closed_leader,full_leader]:
		var party:Dictionary=Party.party_of(game,leader)
		if not await action(Party.set_goal(game,leader,0,1,"normal",party.target_size,party.open)):stop();return
	if not await action(Party.join(game,recruit,str(gfull.id))):stop();return
	# Full group is never joinable; unavailable fighter remains in public roster.
	recruit["energy"]=0.0;recruit["energy_time"]=float(game.time_min)
	game.player["energy"]=0.0;game.player["energy_time"]=float(game.time_min)
	if not ck(Party.list_open(game,game.player).is_empty(),"legacy ready-only directory would be empty while resting"):stop();return
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):stop();return
	await frames(8);ui=current_scene
	if not await pointer(ui.nav_buttons.get("party")):stop();return
	var open_btn:Control=meta(ui.center,"party_directory_join",gopen.id);var closed_btn:Control=meta(ui.center,"party_directory_join",gclosed.id);var full_btn:Control=meta(ui.center,"party_directory_join",gfull.id)
	if not ck(is_instance_valid(open_btn) and not open_btn.disabled and not closed_btn.disabled and full_btn.disabled and full_btn.tooltip_text=="Группа заполнена.","membership separate from combat readiness; full group correctly blocked"):stop();return
	ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"native directory width")
	if not await capture("directory"):stop();return
	if not await pointer(meta(ui.center,"party_directory_inspect",gfull.id)):stop();return
	if not ck(meta(ui.center,"party_inspect_member",full_leader.id)!=null and meta(ui.center,"party_inspect_member",recruit.id)!=null and meta(ui.center,"party_inspect_readiness",recruit.id).text==Party._available(game,recruit,"normal",0,1),"real full roster, individual unready state from engine"):stop();return
	ck(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"native inspect width")
	if not await capture("full-roster"):stop();return
	if not await pointer(meta(ui.center,"party_directory_join",gfull.id),false) or not ck(active_id().is_empty(),"full group creates no receipt/reservation"):stop();return
	if not await pointer(meta(ui.center,"party_directory_back")):stop();return
	if not await pointer(meta(ui.center,"party_directory_inspect",gclosed.id)):stop();return
	if not await pointer(meta(ui.center,"party_directory_join",gclosed.id)):stop();return
	var ticket:String=active_id()
	if not ck(await settle(ticket) and Party._find(gclosed.applications,"player")>=0 and Party.party_of(game,game.player).is_empty(),"closed group has real pending application, not automatic membership"):stop();return
	await refresh()
	if not ck(meta(ui.center,"party_directory_join",gclosed.id).disabled and meta(ui.center,"party_inspect_join_state",gclosed.id).text.contains("ожидает"),"pending application visible, repeat disabled"):stop();return
	if not await capture("application"):stop();return
	if not await pointer(meta(ui.center,"party_directory_back")):stop();return
	var picker:OptionButton=meta(ui.center,"party_directory_filter");picker.select(2);picker.item_selected.emit(2);await frames(3)
	if not ck(meta(ui.center,"social_party_directory_row",gclosed.id)!=null and meta(ui.center,"social_party_directory_row",gopen.id)==null,"my applications filter exact identity"):stop();return
	picker=meta(ui.center,"party_directory_filter");picker.select(1);picker.item_selected.emit(1);await frames(3)
	if not ck(meta(ui.center,"social_party_directory_row",gopen.id)!=null and meta(ui.center,"social_party_directory_row",gfull.id)==null and meta(ui.center,"social_party_directory_row",gclosed.id)==null,"joinable filter excludes full and pending"):stop();return
	if not await pointer(meta(ui.center,"party_directory_join",gopen.id)):stop();return
	ticket=active_id()
	if not ck(await settle(ticket) and Party.party_of(game,game.player).get("id")==gopen.id and Party._find(gclosed.applications,"player")<0,"open membership actual durable receipt, stale other application cleared"):stop();return
	var disk:Dictionary=game._read_save_data(game._save_absolute())
	ck(disk.get("player",{}).get("party_id")==gopen.id and disk.get("activity_data",{}).get("receipts",[]).filter(func(r):return r.get("id")==ticket).size()==1,"exact one durable membership receipt saved")
	await refresh()
	ck(meta(ui.center,"social_party_member_row","player")!=null and meta(ui.center,"social_party_member_row",open_leader.id)!=null,"actual own workspace follows accepted membership")
	stop()
