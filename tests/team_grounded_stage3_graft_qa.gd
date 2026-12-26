extends SceneTree
## Stage3 team/manual/30x30 grounding and actual append-only prefix graft.
## Reuses accepted 7baa team geometry fixture, never exercises or activates
## either experimental solo painterly renderer. Real Combat, no saved world.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
const ArenaFloor=preload("res://scripts/arena_floor_projection.gd")
const View=preload("res://scripts/battle_view.gd")
const Team=preload("res://scripts/team_battle_view.gd")
const Presentation=preload("res://scripts/ability_event_presentation.gd")
const Painterly=preload("res://scripts/ability_painterly_fx.gd")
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
# Independently project a real fitted sole through the actual stage CanvasItem
# transform and the actual AtlasTexture region, then compare to the conservative
# floor band authored from the existing painting. This does not read the actor's
# self-referential ground_floor metadata or merely assert parent-child alignment.
func painted_source_uv(view:TeamBattleView,p:Vector2)->Vector2:
	var t:Texture2D=view.stage.background
	var region:=Rect2(Vector2.ZERO,t.get_size())
	if t is AtlasTexture:
		var atlas:AtlasTexture=t as AtlasTexture
		region=atlas.region;t=atlas.atlas
	var local:Vector2=view.stage.get_global_transform_with_canvas().affine_inverse()*p
	return (region.position+(local/view.arena_dimensions())*region.size)/t.get_size()
func painted_ground_ok(view:TeamBattleView,body:Node2D,sprite:Sprite2D)->bool:
	var sole:Vector2=sprite.get_global_transform_with_canvas()*Vector2(sprite.get_meta("foot_offset",Vector2.ZERO))
	var parent_floor:Vector2=body.get_global_transform_with_canvas()*Vector2.ZERO
	if sole.distance_to(parent_floor)>.10:return false
	var uv:Vector2=painted_source_uv(view,sole)
	# Existing arena source-art limits (exclude railing, pillars, sky, walls).
	# Fixed independent visual bounds for this specific painting only.
	if view._ground_scene!="arena":return false # no universal terrain claim
	var safe:=Rect2(.045,.445,.910,.412)
	return safe.has_point(uv) and view.ground_contains(view.stage.get_global_transform_with_canvas().affine_inverse()*parent_floor)
func motion_frame(label:String,view:TeamBattleView,id:int,event_index:int)->bool:
	if capture_dir.is_empty():return true
	var exact_end:int=view.event_ndx
	await RenderingServer.frame_post_draw
	if view.event_ndx!=exact_end:return false
	var body:Node2D=view.bodies[id];var sprite:Sprite2D=body.get_node_or_null("BaseSprite")
	# Actual frame includes an observed nonzero movement, not an earlier or
	# later image merely named 'moving'. Keep observing if this tween settled.
	if body.position.distance_to(Vector2(view.positions[id]))<=1.0:return false
	check(painted_ground_ok(view,body,sprite),label+" actual moving sole on visible painted floor")
	var img:Image=root.get_texture().get_image()
	check(img!=null and not img.is_empty() and img.get_size()==root.size,label+" exact native moving image")
	if img==null or img.is_empty():return false
	var path:String=capture_dir.path_join("grounded_%dx%d_%s.png"%[root.size.x,root.size.y,label])
	check(img.save_png(path)==OK,label+" raw native moving PNG")
	native_frames+=1;print("GROUNDED_RAW_MOTION_FRAME ",path," actor=",id," raw_event=",event_index," delta=",body.position-Vector2(view.positions[id])," source_uv=",painted_source_uv(view,sprite.get_global_transform_with_canvas()*Vector2(sprite.get_meta("foot_offset"))))
	return true

func team_check(view:TeamBattleView,want:int,label:String)->void:
	check(view.rows.size()==want and view.bodies.size()==want,label+" actual engine roster count")
	for id in view.bodies:
		var body:Node2D=view.bodies[id];var sprite:Sprite2D=body.get_node_or_null("BaseSprite")
		body_check(body,[sprite],label+" "+str(id))
		if is_instance_valid(sprite):
			check(Vector2(sprite.get_meta("ground_floor",Vector2.INF))==Vector2.ZERO,label+" actual depth floor from actor parent")
			check(sprite.flip_h==(int(view.rows[id].get("side",0))==1),label+" actual mirrored team side")
			if view._ground_scene=="arena":check(painted_ground_ok(view,body,sprite),label+" actual sole projects to visible floor of existing arena art")
			else:check(not view.stage.background is AtlasTexture,label+" other environment original painting preserved (no universal floor claim)")
func team_fixture(n:int)->Dictionary:
	var a:Array=[];var b:Array=[]
	for i in n:
		a.append(actor("A%d"%i,CLASSES[i%5],433+i));b.append(actor("B%d"%i,CLASSES[(i+2)%5],733+i))
	return Combat.team_fight(a,b,rng(97513+n),true)
func team_replay(n:int)->void:
	var raw:Dictionary=team_fixture(n);var digest:String=Worker.digest(raw)
	check(raw.get("ok",false) and raw.initial_units.size()==n*2,"actual team engine result "+str(n))
	var view:=Team.new();root.add_child(view);view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var seen:Dictionary={"count":0,"from":0,"terminal":false}
	view.visible_events_changed.connect(func(c:int,t:bool):
		if c>int(seen.count):seen.from=seen.count
		seen.count=c;seen.terminal=t
	)
	# Pause only the real replay presentation before its first event, so the
	# raw initial PNG/zoom sample cannot accidentally pass as settled while a
	# previous tween is moving. Raw Combat and its events remain unchanged.
	view.set_speed(.75);view.play(raw);view._t.pause();await frames()
	check(int(seen.count)==0,"actual paused initial raw prefix0")
	team_check(view,n*2,"actual %dx%d settled initial"%[n,n])
	await capture("%dx%d_initial"%[n,n])
	if n==30:
		check(view.mass_mode,"actual 30×30 mass renderer")
		check(view.stage.background is AtlasTexture,"actual mass floor-dominant source art crop")
		check(view.mass_nameplate_rect(0).size.x==174.0,"released compact two-line plate retained")
		if not capture_dir.is_empty():
			root.size=Vector2i(2560,1440);await frames(4)
			team_check(view,60,"actual mass 1440 projected depth floor")
			await capture("30x30_depth")
		var chosen:int=0;var sample:Node2D=view.bodies[chosen]
		var original_uv:Vector2=painted_source_uv(view,sample.get_global_transform_with_canvas()*Vector2.ZERO)
		view.zoom_at(1.75,view.size*Vector2(.51,.48));view.pan_camera(Vector2(-36,24));await frames()
		check(painted_source_uv(view,sample.get_global_transform_with_canvas()*Vector2.ZERO).distance_to(original_uv)<.00001,"actual floor UV fixed under stage zoom and pan")
		team_check(view,60,"actual mass zoom and pan projected floor")
		await capture("30x30_zoom_floor")
		view.set_zoom(1.0)
		if not capture_dir.is_empty():root.size=Vector2i(1920,1080);await frames(4)
		team_check(view,60,"actual mass fit restored")
	view._t.play()
	var deadline:int=Time.get_ticks_msec()+18000
	var ground_path_ok:bool=true;var active_ground_ok:bool=true;var motion_seen:bool=false;var motion_saved:bool=false
	var generic_seen:bool=false;var generic_only:bool=true
	var recover_seen:bool=false;var tracked:int=-1;var motion_event:int=-1
	while not bool(seen.terminal) and Time.get_ticks_msec()<deadline:
		await process_frame
		# Small team: exactly the in-flight raw event (event_ndx includes its
		# windup before publication). Mass: the exact latest emitted batch.
		if is_instance_valid(view._ability_layer):
			if view._ability_layer.clips.size()>(12 if view.mass_mode else 24):generic_only=false
			for clip in view._ability_layer.clips:
				generic_seen=true
				if Painterly.enabled(clip.cue) or bool(clip.cue.get("painterly",false)):generic_only=false
		var end:int=mini(raw.events.size(),view.event_ndx)
		var start:int=int(seen.from) if view.mass_mode else maxi(0,end-1)
		if tracked>=0 and view.bodies[tracked].position.distance_to(Vector2(view.positions[tracked]))<=1.0:recover_seen=true
		var capture_id:int=-1;var capture_event:int=-1
		for id in view.bodies:
			var body:Node2D=view.bodies[id];var sprite:Sprite2D=body.get_node_or_null("BaseSprite")
			var delta:Vector2=body.position-Vector2(view.positions[id])
			if not body.scale.is_equal_approx(Vector2.ONE):ground_path_ok=false
			if not painted_ground_ok(view,body,sprite):active_ground_ok=false
			if delta.length()<=1.0:continue
			var valid:bool=false
			for k in range(start,end):
				var ev:Dictionary=raw.events[k]
				if int(ev.actor)==int(id) and str(ev.kind) in ["attack","miss"] and view.positions.has(int(ev.target)):
					var direction:Vector2=(Vector2(view.positions[int(ev.target)])-Vector2(view.positions[id])).normalized()
					if not direction.is_zero_approx() and absf(delta.cross(direction))<=1.5 and delta.dot(direction)>=-10.0 and delta.length()<=(36.0 if n==30 else 105.0):
						valid=true
						if tracked<0:tracked=int(id);motion_event=k;motion_seen=true
						if capture_id<0:capture_id=int(id);capture_event=k
						break
				if int(ev.target)==int(id) and int(ev.damage)>0 and absf(delta.y)<=.10 and absf(delta.x)<=9.0:valid=true;break
			if not valid:ground_path_ok=false
		if capture_id>=0 and not motion_saved:
			motion_saved=await motion_frame("%dx%d_actual_motion"%[n,n],view,capture_id,capture_event)
		if motion_seen and recover_seen and (motion_saved or capture_dir.is_empty()) and int(seen.count)>=mini(12,raw.events.size()):break
	check(generic_seen and generic_only,"actual team visual cues bounded and no dormant painterly activation")
	check(ground_path_ok,"actual active team movement stays on current raw event/batch ground trajectory, no stretch/airborne recoil")
	check(active_ground_ok,"all actual moving team soles remain on the painted floor, not architecture")
	check(motion_seen and recover_seen,"actual nonzero attack-body motion observed and recovered, not vacuous")
	if not capture_dir.is_empty():check(motion_saved,"actual native frame caught nonzero motion")
	print("GROUNDED_TEAM_MOTION ",n," ground_path_ok=",ground_path_ok," active_floor_ok=",active_ground_ok," observed_motion=",motion_seen," recovered=",recover_seen," captured=",motion_saved," exact_event=",motion_event," actor=",tracked)
	check(int(seen.count)>0,"actual visible prefix advances %dx%d"%[n,n])
	team_check(view,n*2,"actual %dx%d visible prefix"%[n,n])
	await capture("%dx%d_prefix"%[n,n])
	view.skip();await frames()
	check(bool(seen.terminal) and int(seen.count)==raw.events.size(),"skip actual terminal boundary")
	check(not is_instance_valid(view._ability_layer) or view._ability_layer.clips.is_empty(),"team terminal clears actual presentation clips")
	for id in view.bodies:check(view.bodies[id].position==view.positions[id],"actual settled formation floor "+str(id))
	team_check(view,n*2,"actual %dx%d settled"%[n,n])
	check(Worker.digest(raw)==digest,"grounded visual never modifies raw full team result")
	print("GROUNDED_TEAM actual=",n*2," prefix=",seen.count," raw_events=",raw.events.size())
	view.queue_free();await frames()
# Same persistent cursor and three-argument wrapper used by UIManual, while
# each visual node is rebuilt exactly as the production manual surface does.
func new_manual_view(snapshot:Dictionary,token:String,start:int)->BattleView:
	var view:=View.new();root.add_child(view);view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.show_snapshot(snapshot,token,start)
	return view

func quiet(view:BattleView)->bool:
	return is_instance_valid(view.team_view) and view.team_view._effects.is_empty() and (not is_instance_valid(view.team_view._ability_layer) or view.team_view._ability_layer.clips.is_empty())

func snapshot_rows_exact(view:BattleView,snapshot:Dictionary,label:String)->void:
	var rows:Dictionary=view.team_view.rows
	check(rows.size()==snapshot.units.size(),label+" exact roster size")
	for row in snapshot.units:
		var id:int=int(row.index)
		check(rows.has(id),label+" actual stable index "+str(id))
		if rows.has(id):
			for field in ["hp","max_hp","shield","effects"]:
				check(rows[id].get(field)==row.get(field),label+" immediate exact current "+field)
	var allowed:Array=[]
	for target in snapshot.get("choice",{}).get("targets",[]):allowed.append(int(target.index))
	check(Array(view.team_view._valid_targets)==allowed,label+" actual legal target indices unchanged")

func manual()->void:
	var a:Dictionary=actor("manual-mage","mage",991);var b:Dictionary=foe("manual-defender")
	var session:Dictionary=Combat.begin_battle([a],[b],rng(6873),[a.id],true)
	var first:Dictionary=Combat.battle_snapshot(session);var first_hash:String=Worker.digest(first)
	var token:String="grounded-graft-actual-manual";var cursor=Presentation.new()
	var start:int=cursor.advance(first,token)
	check(start==first.events.size(),"first restore establishes quiet actual boundary")
	var view:=new_manual_view(first,token,start)
	await frames();team_check(view.team_view,2,"actual manual initial")
	check(quiet(view),"first actual snapshot creates no history FX")
	snapshot_rows_exact(view,first,"initial manual")
	view.queue_free();await frames()
	var c:Dictionary=Combat.battle_choice(session);var target:int=-1
	for skill in c.get("skills",[]):
		if skill.get("id")=="basic" and not skill.get("target_indices",[]).is_empty():target=int(skill.target_indices[0]);break
	check(target>=0,"actual manual legal target")
	if target<0:return
	check(Combat.battle_step(session,target,"basic").get("ok",false),"actual manual canonical step")
	var next:Dictionary=Combat.battle_snapshot(session);var next_hash:String=Worker.digest(next)
	start=cursor.advance(next,token)
	check(start==first.events.size() and next.events.size()>start,"exact appended actual event suffix only")
	var suffix:Array=Presentation.prefix_cues(next,start)
	check(suffix.size()==next.events.size()-start,"actual appended event descriptors cover raw suffix")
	view=new_manual_view(next,token,start);await frames(1)
	team_check(view.team_view,2,"actual manual appended prefix")
	snapshot_rows_exact(view,next,"actual appended manual")
	check(not quiet(view) and is_instance_valid(view.team_view._ability_layer) and not view.team_view._ability_layer.clips.is_empty(),"new actual suffix emits bounded real visual cues")
	if is_instance_valid(view.team_view._ability_layer):
		check(view.team_view._ability_layer.clips.size()<=24,"manual transient visual cap")
		for clip in view.team_view._ability_layer.clips:
			check(not Painterly.enabled(clip.cue) and not bool(clip.cue.get("painterly",false)),"manual never activates dormant painterly styles")
			var found:bool=false
			for i in range(start,next.events.size()):
				var ev:Dictionary=next.events[i];var cue:Dictionary=clip.cue
				if ev.actor==cue.actor and ev.target==cue.target and ev.kind==cue.kind and ev.skill==cue.skill and ev.damage==cue.damage and ev.absorbed==cue.absorbed:found=true;break
			check(found,"manual emitted cue is from actual appended raw suffix, no invented hit/status")
	await capture("manual_actual")
	view.queue_free();await frames()
	start=cursor.advance(next,token);check(start==next.events.size(),"same raw snapshot cursor starts at end")
	view=new_manual_view(next,token,start);await frames(1)
	check(quiet(view),"recreated visual for same snapshot stays quiet (meter/resize rebuild)")
	snapshot_rows_exact(view,next,"same rebuilt manual")
	view.queue_free();await frames()
	start=cursor.advance(first,token);check(start==first.events.size(),"rewound actual snapshot establishes quiet boundary")
	view=new_manual_view(first,token,start);await frames(1)
	check(quiet(view),"failed-save/rewind snapshot does not replay old effects")
	snapshot_rows_exact(view,first,"rewound actual manual")
	view.queue_free();await frames()
	var other:String="grounded-graft-restored-session"
	start=cursor.advance(next,other);check(start==next.events.size(),"different canonical session identity quiet")
	view=new_manual_view(next,other,start);await frames(1)
	check(quiet(view),"restored actual session identity no history effects")
	view.queue_free();await frames()
	# Also validate the backwards-compatible two-argument wrapper owns its
	# cursor (direct QA/native callers), without changing solo replay code.
	view=View.new();root.add_child(view);view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.show_snapshot(first,token);await frames(1);check(quiet(view),"standalone wrapper first actual session quiet")
	view.show_snapshot(next,token);await frames(1);check(not quiet(view),"standalone wrapper actual append emits visual")
	view.show_snapshot(next,token);await frames(1);check(quiet(view),"standalone wrapper repeated actual snapshot quiet")
	check(Worker.digest(first)==first_hash and Worker.digest(next)==next_hash,"all manual renders leave actual snapshot/event digests unchanged")
	print("GROUNDED_GRAFT_MANUAL exact_events_initial=",first.events.size()," appended=",next.events.size()-first.events.size()," quiet_restore_rebuild_rewind=true")
	view.queue_free();await frames()

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	if not capture_dir.is_empty() and DisplayServer.get_name()=="headless":printerr("Actual capture requires native display");quit(2);return
	root.borderless=not capture_dir.is_empty();root.size=Vector2i(1920,1080);root.position=Vector2i.ZERO
	var game:Node=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.save_path="user://grounded_stage3_team_graft_qa.save"
	var initial_rng:int=game.rng.state
	await team_replay(5);await team_replay(30);await manual()
	check(game.rng.state==initial_rng,"grounding never consumes gameplay RNG")
	check(Grounded._sole_cache.size()<=128,"bounded actual sole anchor cache")
	print("GROUNDED_STAGE3_TEAM_GRAFT_QA ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," native_frames=",native_frames," renderer=",DisplayServer.get_name()," save_enabled=",game.save_enabled)
	quit(0 if failures==0 else 1)
