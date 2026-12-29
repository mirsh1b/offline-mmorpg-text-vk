extends "res://tests/beta9_manual_choice_c02_qa.gd"
## Actual settled group jobs + mounted Main, and explicitly downgraded copies
## of those same records to exercise honest missing historical data. No user save.
const Party=preload("res://scripts/parties.gd")
const Present=preload("res://scripts/battle_stats_presenter.gd")
var _group_checks:int=0
# QA-only native visual witness, source code and assertions otherwise unchanged.
var native_dir:=""
var native_source:=""
var native_count:=0

func capture_native(id:String)->void:
	await frames(4)
	await RenderingServer.frame_post_draw
	var image:Image=root.get_texture().get_image()
	if ck(image!=null and not image.is_empty() and image.get_size()==Vector2i(1920,1080),"exact raw native "+id):
		if ck(image.save_png(native_dir.path_join(id+".png"))==OK,"persist untouched frame "+id):native_count+=1


func ready(a:Dictionary)->void:
	fixture(a);a["gold"]=maxi(250,int(a.gold));a["party_next_at"]=0.0
	game.activity_data["physiology"].erase(a.id)
	S.transition_presence(game,str(a.id),true)
	if a.id=="player":return
	a["fatigue"]=0.0;a["schedule"]["windows"]=[{"start":0.0,"duration":1440.0}]
	a["base_schedule"]=a["schedule"].duplicate(true)

func summary_text(row:Dictionary,ms:int)->String:
	var values:PackedStringArray=[]
	for pair in [["damage","Урон HP"],["dps","DPS"],["damage_taken","Получено HP"],["shield_absorbed","Щит"],["cc_applied","Контроль"]]:
		var value:Variant=row.get(pair[0])
		if pair[0]=="dps":value=float(row.damage)*1000.0/ms if row.get("damage") is int and ms>0 else null
		values.append(pair[1]+" "+Present.formatted(value,pair[0]))
	return " · ".join(values)

func inspect_record(record:Dictionary,detail_button:String,legacy:bool)->bool:
	var ms:int=Present.duration_ms(record)
	var rows:Array=record.get("scoreboard",[])
	var visible_last:Control=null
	var capture_kind:String="party" if detail_button=="Подробная таблица участников" else "guild"
	if not ck(record.get("participants",[]).size()>=2 and not record.get("summary","").is_empty(),"actual completed group result identity and summary"):return false
	for actor_id in record.participants:
		var actual:Dictionary={}
		for r in rows:
			if r.id==actor_id:actual=r;break
		if actual.is_empty() and record.get("contributions",{}).get(actor_id) is Dictionary:actual=record.contributions[actor_id]
		var label:Control=find_meta(ui.center,"group_contribution_summary",str(actor_id))
		var expected:String=str(game.get_actor(actor_id).nick)+" · "+summary_text(actual,ms)
		if not ck(is_instance_valid(label) and label.text==expected and not "лечение" in label.text.to_lower(),"actual exact summary row "+str(actor_id)+" = "+expected):return false
		if legacy and not ck("Урон HP — · DPS — · Получено HP — · Щит — · Контроль —" in label.text,"missing historic report never appears as zero"):return false
		visible_last=label
	if is_instance_valid(visible_last):ui.center_scroll.ensure_control_visible(visible_last);await frames(3)
	await capture_native(capture_kind+("_legacy_summary" if legacy else "_actual_summary"))
	if legacy:return ck(find_button(ui.center,detail_button)==null,"no misleading detail link for truly missing report")
	if not await pointer(find_button(ui.center,detail_button)):return false
	if not ck(ui.current_tab=="scoreboard","real detailed scoreboard navigation"):return false
	var tree:Tree=ui.center.find_child("ScoreRoster",true,false) as Tree
	if not ck(is_instance_valid(tree) and tree.get_root()!=null,"actual detailed scoreboard remains mounted"):return false
	var n:int=0;var item:TreeItem=tree.get_root().get_first_child()
	while item!=null:
		var row:Dictionary=item.get_metadata(0);var expected:Dictionary={}
		for actual in rows:
			if actual.id==row.id:expected=actual;break
		if not ck(not expected.is_empty() and Present.counter(row,"damage")==expected.damage,"scoreboard actual fighter damage "+str(row.id)):return false
		n+=1;item=item.get_next()
	if not ck(n==rows.size(),"all recorded fighters in detailed scoreboard"):return false
	await capture_native(capture_kind+"_scoreboard")
	if not await pointer(find_button(ui.center,"‹ К результату")):return false
	_group_checks+=1
	return true

func check_group(container:Dictionary,key:String,detail_button:String)->bool:
	var original:Dictionary=container.get(key,{}).duplicate(true)
	if not ck(not original.is_empty() and original.get("scoreboard",[]).size()>0,"actual completed group record saved in world"):return false
	var digest:String=Worker.digest(original)
	if not await inspect_record(original,detail_button,false):return false
	# Older data shape: exact real participants and result, missing only their
	# numerical report (not a fabricated score or inserted live battle).
	var old:Dictionary=original.duplicate(true);old.erase("scoreboard");old.erase("rows");old.erase("contributions")
	container[key]=old;ui._render_center(true);await frames(3)
	if not await inspect_record(old,detail_button,true):return false
	container[key]=original;ui._render_center(true);await frames(3)
	return ck(Worker.digest(container[key])==digest,"real original group result restored byte-equivalent after legacy display-only fixture")

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):native_dir=arg.trim_prefix("--out=")
		if arg.begins_with("--source-sha="):native_source=arg.trim_prefix("--source-sha=")
	if not ck(DisplayServer.get_name()!="headless" and native_dir.is_absolute_path() and native_source.length()==40 and DirAccess.make_dir_recursive_absolute(native_dir)==OK,"native source guard"):stop();return
	root.borderless=true;root.position=Vector2i.ZERO
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path();var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	if not ck(expected.is_absolute_path() and expected==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/"),"isolated test data namespace"):stop();return
	root.size=Vector2i(1920,1080);Engine.max_fps=60
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false;game.save_path="user://q03_group_summary.save"
	if not ck(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null and game.create_character("QA Сводка",0,"warrior","QA Summary World","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual isolated seeded single-player world"):stop();return
	game.set_speed(0);ready(game.player)
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):stop();return
	await frames(8);ui=current_scene
	if not await social(game.party_create("QA Реальная группа",true,3)) or not await social(game.party_set_goal(0,1,"normal",3,true)):stop();return
	var party:Dictionary=Party.party_of(game,game.player);var ids:Array=["player"]
	for a in game.npcs:
		if ids.size()==3:break
		if not Party.party_of(game,a).is_empty():continue
		ready(a)
		if not await social(game.party_invite(str(a.id))) or not await social(Party.respond_invite(game,a,str(party.id),true)):stop();return
		ids.append(str(a.id))
	if not ck(ids.size()==3 and party.members==ids,"actual party roster"):stop();return
	var action:Dictionary=game.party_dungeon(0,1,false,"normal",ids)
	if not ck(action.get("ok",false) and await boundary(str(action.get("job_id","")),false),"actual canonical dungeon settles"):stop();return
	if ui.current_tab=="battle" and not await pointer(find_button(ui.center,"‹ Вернуться")):stop();return
	if not await pointer(ui.nav_buttons.get("party")):stop();return
	party=Party.party_of(game,game.player)
	if not await check_group(party,"last_result","Подробная таблица участников"):stop();return
	ready(game.player)
	if not await social(game.guild_create("QA Реальная гильдия",true)):stop();return
	var g:Dictionary=Guild.guild_of(game,game.player);var guild_ids:Array=["player"]
	for a in game.npcs:
		if guild_ids.size()==3:break
		if not str(a.get("guild_id","")).is_empty():continue
		ready(a)
		if not await social(Guild.apply(game,a,str(g.id))):stop();return
		if str(a.get("guild_id",""))==str(g.id):guild_ids.append(str(a.id))
	if not ck(guild_ids.size()==3 and g.members.size()==3,"actual three-member canonical guild"):stop();return
	g.next_raid_at=float(game.time_min)
	for id in guild_ids:ready(game.get_actor(id))
	action=game.guild_raid(0,guild_ids,false)
	if not ck(action.get("ok",false) and await boundary(str(action.get("job_id","")),false),"actual canonical guild raid settles "+str(action.get("error",""))):stop();return
	if ui.current_tab=="battle" and not await pointer(find_button(ui.center,"‹ Вернуться")):stop();return
	if not await pointer(ui.nav_buttons.get("guilds")) or not await pointer(find_button(ui.center,"Хроника и отчёты")):stop();return
	g=Guild.guild_of(game,game.player)
	if not await check_group(g,"last_raid","Итоговая таблица боя · все участники"):stop();return
	# Actual canonical complete result includes duration, unlike old summaries.
	var actual:Dictionary=game.last_battle
	var ms:int=Present.duration_ms(actual)
	if not ck(ms>0 and actual.get("contributions",{}).has("player"),"actual last battle has verified canonical duration"):stop();return
	var player_row:Dictionary=actual.contributions.player
	if not ck(Present.group_contribution(actual,"player",ms)==summary_text(player_row,ms),"known exact DPS uses canonical duration only"):stop();return
	var incomplete:Dictionary={"contributions":{"player":{"id":"player","damage":player_row.damage}}}
	if not ck(Present.group_contribution(incomplete,"player")==summary_text(incomplete.contributions.player,-1),"real known damage kept; omitted counters remain unknown"):stop();return
	if not ck(_group_checks==2 and not FileAccess.file_exists(game.save_path),"both real group pages verified and no save written"):stop();return
	stop()

func stop()->void:
	print("Q04_SOCIAL_NATIVE source=",native_source," originals=",native_count," renderer=",DisplayServer.get_name())
	print("Q03_GROUP_CONTRIBUTION_SUMMARY checks=",checks," failures=",failures," clicks=",clicks," groups=",_group_checks)
	super.stop()
