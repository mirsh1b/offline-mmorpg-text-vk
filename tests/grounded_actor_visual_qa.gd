extends SceneTree
## Actual engine solo/team/manual/30x30 rendered actors with measured opaque
## raster soles on each actor's own arena depth/floor. No save, fake actor
## image, synthetic event, target selection or combat code modification.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
const View=preload("res://scripts/battle_view.gd")
const Team=preload("res://scripts/team_battle_view.gd")
const CLASSES=["warrior","assassin","mage","berserker","archer"]
var checks:int=0
var failures:int=0
var capture_dir:String=""
var native_frames:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("GROUNDED_FAIL ",msg)
func rng(seed:int)->RandomNumberGenerator:
	var r:=RandomNumberGenerator.new();r.seed=seed;return r
func actor(id:String,cls:String,seed:int)->Dictionary:
	return Economy.init_player({"id":id,"nick":"QA "+id,"class_id":cls,"level":20,"avatar":0},"f2p",rng(seed))
func foe(id:String)->Dictionary:
	return Combat._make_enemy(id,{"enemy":"QA настоящий страж","class_id":"warrior","level":20,"boss":true,"hp_scale":5.5,"attack_scale":.18,"group_size":1,"traits":["bulwark"],"art_variant":"tower_guard"})
func frames(n:int=3)->void:
	for i in n:await process_frame
func capture(label:String)->void:
	if capture_dir.is_empty():return
	if DisplayServer.get_name()=="headless":check(false,"native PNG only");return
	await RenderingServer.frame_post_draw
	var img:Image=root.get_texture().get_image()
	check(img!=null and not img.is_empty(),label+" actual viewport image")
	if img==null or img.is_empty():return
	check(img.get_size()==root.size,label+" exact native resolution")
	var path:String=capture_dir.path_join("grounded_%dx%d_%s.png"%[root.size.x,root.size.y,label])
	check(img.save_png(path)==OK,label+" raw native PNG")
	native_frames+=1;print("GROUNDED_RAW_FRAME ",path," ",img.get_size())

func body_check(body:Node2D,sprites:Array,label:String)->void:
	check(is_instance_valid(body),label+" actual body");if not is_instance_valid(body):return
	var shadow:Node2D=body.get_node_or_null("GroundContactShadow") as Node2D
	check(is_instance_valid(shadow) and shadow.get_parent()==body,label+" actual child contact shadow")
	if not is_instance_valid(shadow):return
	var n:int=0;var total:=Vector2.ZERO
	for sprite in sprites:
		check(is_instance_valid(sprite),label+" actual sprite")
		if not is_instance_valid(sprite):continue
		check(float(sprite.get_meta("foot_alpha",0.0))>=.42,label+" real opaque sole " + str(sprite.get_meta("foot_source","missing")))
		check(Grounded.planted_error(sprite)<=.05,label+" actual sole at arena floor angle/depth " + str(Grounded.planted_error(sprite)))
		var sole_world:Vector2=sprite.to_global(Vector2(sprite.get_meta("foot_offset",Vector2.ZERO)))
		var floor_world:Vector2=body.to_global(Vector2(sprite.get_meta("ground_floor",Vector2.ZERO)))
		var projected:float=((sole_world-floor_world)*root.get_stretch_transform().get_scale()).length()
		check(projected<=.10,label+" projected actual sole touches floor in screen pixels "+str(projected))
		if sprite.modulate.a>.15:total+=sprite.transform*Vector2(sprite.get_meta("foot_offset"));n+=1
	if n>0:check(body.to_local(shadow.global_position).distance_to(total/float(n)+Vector2(0,.8))<=.08,label+" tight shadow at actual animated sole")
func team_check(view:TeamBattleView,want:int,label:String)->void:
	check(view.rows.size()==want and view.bodies.size()==want,label+" actual engine roster count")
	for id in view.bodies:
		var body:Node2D=view.bodies[id];var sprite:Sprite2D=body.get_node_or_null("BaseSprite")
		body_check(body,[sprite],label+" "+str(id))
		if is_instance_valid(sprite):
			check(Vector2(sprite.get_meta("ground_floor",Vector2.INF))==Vector2.ZERO,label+" actual depth floor from actor parent")
			check(sprite.flip_h==(int(view.rows[id].get("side",0))==1),label+" actual mirrored team side")
func team_fixture(n:int)->Dictionary:
	var a:Array=[];var b:Array=[]
	for i in n:
		a.append(actor("A%d"%i,CLASSES[i%5],433+i));b.append(actor("B%d"%i,CLASSES[(i+2)%5],733+i))
	return Combat.team_fight(a,b,rng(97513+n),true)
func team_replay(n:int)->void:
	var raw:Dictionary=team_fixture(n);var digest:String=Worker.digest(raw)
	check(raw.get("ok",false) and raw.initial_units.size()==n*2,"actual team engine result "+str(n))
	var view:=Team.new();root.add_child(view);view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var count:=[0];var terminal:=[false]
	view.visible_events_changed.connect(func(c:int,t:bool):count[0]=c;terminal[0]=t)
	view.set_speed(8.0 if n<30 else 16.0);view.play(raw);await frames()
	team_check(view,n*2,"actual %dx%d initial"%[n,n])
	await capture("%dx%d_initial"%[n,n])
	if n==30:
		check(view.mass_mode,"actual 30×30 mass renderer")
		if not capture_dir.is_empty():
			root.size=Vector2i(2560,1440);await frames(5)
			team_check(view,60,"actual mass 1440 projected depth floor")
			await capture("30x30_depth")
			root.size=Vector2i(1920,1080);await frames(5)
	var deadline:int=Time.get_ticks_msec()+12000
	while int(count[0])<mini(12,raw.events.size()) and not bool(terminal[0]) and Time.get_ticks_msec()<deadline:await process_frame
	check(int(count[0])>0,"actual visible prefix advances %dx%d"%[n,n])
	team_check(view,n*2,"actual %dx%d moving prefix"%[n,n])
	await capture("%dx%d_moving"%[n,n])
	view.skip();await frames()
	check(bool(terminal[0]) and int(count[0])==raw.events.size(),"skip actual terminal boundary")
	for id in view.bodies:check(view.bodies[id].position==view.positions[id],"actual settled formation floor "+str(id))
	team_check(view,n*2,"actual %dx%d settled"%[n,n])
	check(Worker.digest(raw)==digest,"grounded visual never modifies raw full team result")
	print("GROUNDED_TEAM actual=",n*2," prefix=",count[0]," raw_events=",raw.events.size())
	view.queue_free();await frames()
func solo_replay(cls:String,i:int)->void:
	var raw:Dictionary=Combat.fight(actor("solo_"+cls,cls,111+i),foe("guard_"+cls),rng(72119+i),true);var digest:String=Worker.digest(raw)
	var view:=View.new();root.add_child(view);view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var count:=[0];view.visible_events_changed.connect(func(c:int,_t:bool):count[0]=c)
	view.set_speed(16.0);view.play(raw);await frames()
	check(view.fighters.size()==2,"actual solo hero and defender")
	for j in 2:
		body_check(view.fighters[j],view.group_sprites[j],"actual "+cls+" solo initial "+str(j))
		check(view.group_sprites[j][0].flip_h==(j==1),"actual mirrored solo side "+str(j))
	await capture(cls+"_initial")
	var deadline:int=Time.get_ticks_msec()+7000
	while int(count[0])<mini(7,raw.events.size()) and view.running and Time.get_ticks_msec()<deadline:await process_frame
	check(int(count[0])>0,"actual visible solo prefix")
	for j in 2:body_check(view.fighters[j],view.group_sprites[j],"actual "+cls+" moving "+str(j))
	await capture(cls+"_moving")
	view.skip();await frames()
	for j in 2:
		body_check(view.fighters[j],view.group_sprites[j],"actual "+cls+" settled "+str(j))
		check(is_equal_approx(view.fighters[j].position.y,358.0),"actual solo settled arena floor baseline")
	check(Worker.digest(raw)==digest,"grounded solo raw immutable")
	view.queue_free();await frames()
func manual()->void:
	var a:Dictionary=actor("manual-mage","mage",991);var b:Dictionary=foe("manual-defender")
	var session:Dictionary=Combat.begin_battle([a],[b],rng(6873),[a.id],true)
	var first:Dictionary=Combat.battle_snapshot(session);var view:=View.new();root.add_child(view);view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);view.show_snapshot(first,"grounded-qamanual")
	await frames();team_check(view.team_view,2,"actual manual initial")
	var c:Dictionary=Combat.battle_choice(session);var target:int=-1
	for s in c.get("skills",[]):
		if s.get("id")=="basic" and not s.get("target_indices",[]).is_empty():target=int(s.target_indices[0]);break
	check(target>=0,"actual manual legal target")
	if target>=0:
		check(Combat.battle_step(session,target,"basic").get("ok",false),"actual manual canonical step")
		var next:Dictionary=Combat.battle_snapshot(session);var digest:String=Worker.digest(next)
		view.show_snapshot(next,"grounded-qamanual");await frames();team_check(view.team_view,2,"actual manual appended prefix")
		await capture("manual_actual")
		check(Worker.digest(next)==digest,"manual snapshot untouched by grounding")
	view.queue_free();await frames()
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	if not capture_dir.is_empty() and DisplayServer.get_name()=="headless":printerr("Actual capture requires native display");quit(2);return
	root.borderless=not capture_dir.is_empty();root.size=Vector2i(1920,1080);root.position=Vector2i.ZERO
	var game:Node=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.save_path="user://grounded_actor_qa.save"
	var initial_rng:int=game.rng.state
	for i in CLASSES.size():await solo_replay(CLASSES[i],i)
	await team_replay(5);await team_replay(30);await manual()
	check(game.rng.state==initial_rng,"grounding never consumes gameplay RNG")
	check(Grounded._sole_cache.size()<=128,"bounded actual sole anchor cache")
	print("GROUNDED_ACTOR_QA ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," native_frames=",native_frames," renderer=",DisplayServer.get_name()," save_enabled=",game.save_enabled)
	quit(0 if failures==0 else 1)
