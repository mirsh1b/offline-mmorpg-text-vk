extends SceneTree
## Actual solo-only painterly proof. Same canonical class fixtures as the old
## 15-skill showcase; never substitute a hit, actor, pose or event. Optional
## silent native recorder at ×1 and focused headless ×8/×16 actual prefix gate.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Presentation=preload("res://scripts/ability_event_presentation.gd")
const Painterly=preload("res://scripts/ability_painterly_fx.gd")
const Choreography=preload("res://scripts/ability_choreography.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
const Art=preload("res://scripts/art.gd")
const CLASSES=["warrior","assassin","mage","berserker","archer"]
const TITLES={"warrior":"ВОИН","assassin":"УБИЙЦА","mage":"МАГ","berserker":"БЕРСЕРК","archer":"ЛУЧНИК"}
class Probe extends BattleView:
	signal actual_event_started(event_index:int,raw:Dictionary)
	signal actual_impact_finished(event_index:int,raw:Dictionary)
	signal actual_windup_started(event_index:int,cue:Dictionary)
	func _step()->void:
		if running and not completed and index<events.size():actual_event_started.emit(index,events[index])
		super._step()
	func _impact(ev:Dictionary)->void:
		super._impact(ev)
		actual_impact_finished.emit(index-1,ev)
	func _ability_emit(cue:Dictionary,phase:String)->void:
		super._ability_emit(cue,phase)
		if phase=="windup" and Painterly.enabled(cue):actual_windup_started.emit(index-1,cue)
var ready_path:String=""
var recorder_path:String=""
var proof_dir:String=""
var source_sha:String=""
var headless_only:bool=false
var video_only:bool=false
var miss_diagnostic_only:bool=false
var heading:Label
var progress_label:Label
var checks:int=0
var failures:int=0
var raw_results:Array[Dictionary]=[]
var visible_styles:Dictionary={}
var actual_statuses:Dictionary={}
var actual_passives:Dictionary={}
var native_windup_count:int=0
var native_windup_markers:int=0
var mirror_proofs:int=0
var ranged_miss_proofs:int=0
var _qa_images:Dictionary={}
var _qa_support_contours:Dictionary={}
var native_impact_count:int=0
var video_start:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("GROUNDED_ALL15_FAIL ",msg)
func rng(seed:int)->RandomNumberGenerator:
	var r:=RandomNumberGenerator.new();r.seed=seed;return r
func make_actor(id:String,cls:String,seed:int)->Dictionary:
	var a:Dictionary=Economy.init_player({"id":id,"nick":str(Combat.CLASS_DATA[cls]["name"]),"class_id":cls,"level":35,"avatar":0},"f2p",rng(seed))
	# Explicit ordinary detached QA actor, no fabricated tier or pose. The
	# real equipped/base-raster selection is whatever the game normally uses.
	return a
func legal_choice(s:Dictionary,preferred:String)->Dictionary:
	var c:Dictionary=Combat.battle_choice(s)
	for key in [preferred,"utility","primary","basic"]:
		for skill in c.get("skills",[]):
			if skill.get("id")==key and not skill.get("target_indices",[]).is_empty():return {"id":key,"target":skill["target_indices"][0]}
	return {}
func fixture(cls:String,i:int)->Dictionary:
	var a:Dictionary=make_actor("showcase_"+cls,cls,341+i)
	# A real enemy built by the same combat engine with durable QA HP and
	# weak attack. This is a training encounter, not a fictional live match.
	var b:Dictionary=Combat._make_enemy("showcase_guard_"+cls,{"enemy":"Страж испытания","class_id":"warrior","level":35,"boss":true,"hp_scale":5.5,"attack_scale":.14,"group_size":1,"traits":[],"art_variant":"tower_guard"})
	var session:Dictionary=Combat.begin_battle([a],[b],rng(72119+i),[a["id"]],true)
	var selected:Dictionary={}
	for turn in range(18):
		if not Combat.battle_choice(session).get("waiting",false):break
		var choice:Dictionary=legal_choice(session,"primary" if not selected.has("primary") else ("utility" if not selected.has("utility") else "basic"))
		if choice.is_empty():break
		if not Combat.battle_step(session,int(choice["target"]),str(choice["id"])).get("ok",false):break
		selected[choice["id"]]=true
	return Combat.battle_result(session) if session.get("finished",false) else Combat.battle_auto(session)
func marker(path:String)->bool:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	f.store_string("ready\n");f.flush();return true
func cue_clip(view:BattleView,index:int,phase:String)->Dictionary:
	if not is_instance_valid(view._ability_layer):return {}
	for clip in view._ability_layer.clips:
		if clip.get("phase")==phase and int(clip.cue.get("visual_event_index",-1))==index+1:return clip
	return {}
func ground_ok(view:BattleView)->bool:
	if view.fighters.size()!=2:return false
	for j in 2:
		var body:Node2D=view.fighters[j]
		if not is_equal_approx(body.position.y,358.0) or not body.scale.is_equal_approx(Vector2.ONE):return false
		for sp in view.group_sprites[j]:
			if Grounded.planted_error(sp)>.05 or float(sp.get_meta("foot_alpha",0.0))<.42:return false
	return true
# Independent actual fitted texture/mask samples: use real pixels and actual
# displayed transform, not the presentation metadata's own alpha value.
func qa_image(texture:Texture2D)->Image:
	if texture==null:return null
	var id:int=texture.get_instance_id()
	if _qa_images.has(id):return _qa_images[id]
	var im:Image=texture.get_image()
	if im==null or im.is_empty():return null
	if im.is_compressed():im.decompress()
	if _qa_images.size()>=10:_qa_images.erase(_qa_images.keys()[0])
	_qa_images[id]=im;return im
func alpha_at(view:BattleView,sprite:Sprite2D,texture:Texture2D,point:Vector2)->float:
	var im:Image=qa_image(texture)
	if im==null or not is_instance_valid(sprite):return -1.0
	var local:Vector2=sprite.to_local(view.stage.to_global(point))
	if sprite.flip_h:local.x=-local.x
	if sprite.flip_v:local.y=-local.y
	local+=texture.get_size()*.5
	var pixel:=Vector2i(floori(local.x),floori(local.y))
	return im.get_pixelv(pixel).a if Rect2i(Vector2i.ZERO,im.get_size()).has_point(pixel) else 0.0
func origin_alpha(view:BattleView,clip:Dictionary,raw:Dictionary)->float:
	var actor:int=int(clip.cue.actor);var sprite:Sprite2D=view._prototype_sprite(actor)
	if not is_instance_valid(sprite):return -1.0
	var source:String=str(clip.cue.get("visual_origin_source","unverified"))
	if source=="weapon_mask":
		var data:Dictionary=raw.a if actor==0 else raw.b
		var mask:Texture2D=Art.weapon_mask(data,int(sprite.get_meta("pose_size",290)),int(data.get("avatar",0)),str(sprite.get_meta("visual_pose","idle")))
		return alpha_at(view,sprite,mask,clip.a)
	if source=="arm_height_contour":return alpha_at(view,sprite,sprite.texture,Vector2(clip.cue.get("visual_release_anchor",clip.a)))
	return alpha_at(view,sprite,sprite.texture,clip.a) if source=="body_contour_fallback" else -1.0
# Check the actual fitted idle texture on the living sprite, not just a
# pose string, while the real arrow is airborne. Approved idle has no baked
# nocked shaft. Prelaunch mask opacity is verified separately on draw art.
func shaft_free_pose(view:BattleView,raw:Dictionary,actor:int,event_index:int)->bool:
	var sprite:Sprite2D=view._prototype_sprite(actor);var data:Dictionary=raw.a if actor==0 else raw.b
	if not is_instance_valid(sprite):return false
	var idle:Texture2D=Art.base_sprite(data,int(sprite.get_meta("pose_size",290)),int(data.get("avatar",0)))
	return sprite.texture==idle and str(sprite.get_meta("visual_pose",""))=="idle" and int(sprite.get_meta("solo_release_event",-1))==event_index and Grounded.planted_error(sprite)<=.05

func support_delta(view:BattleView,actor:int,raw:Dictionary)->float:
	var sprite:Sprite2D=view._prototype_sprite(actor);var data:Dictionary=raw.a if actor==0 else raw.b
	if not is_instance_valid(sprite) or sprite.texture==null:return INF
	var im:Image=qa_image(sprite.texture)
	if im==null:return INF
	var used:Rect2i=im.get_used_rect();var left:int=used.position.x;var right:int=used.end.x
	# Full actual lower opaque contour by column, not arbitrary bottom 8%
	# of alpha>0 bounding box. Existing guard art has >11% translucent
	# fringe below actual opaque sole. Still independent actual pixels and
	# the unchanged alpha cutoff .44 / absolute 7px floor tolerance.
	var top:int=used.position.y;var bottom:int=used.end.y
	var pose:String=str(sprite.get_meta("visual_pose","idle"))
	var layout:Dictionary=Art.hero_render_layout(data,int(sprite.get_meta("pose_size",290)),int(data.get("avatar",0)),pose) if not bool(data.get("is_enemy",false)) else {}
	if not layout.is_empty() and Vector2(layout.get("canvas_size",Vector2i.ZERO))==sprite.texture.get_size():
		var h:float=float(layout.visible_body_h);var x:float=float(layout.body_x_canvas);var y:float=float(layout.feet_y)
		left=maxi(left,floori(x-h*.58));right=mini(right,ceili(x+h*.58));top=maxi(used.position.y,floori(y-h*.11));bottom=mini(used.end.y,ceili(y+maxf(4.0,h*.028))+1)
	var key:String="%d:%s:%d:%d:%d:%d"%[sprite.texture.get_instance_id(),pose,left,right,top,bottom]
	var points:PackedVector2Array=PackedVector2Array()
	if _qa_support_contours.has(key):points=_qa_support_contours[key]
	else:
		for x in range(left,right):
			for y in range(bottom-1,top-1,-1):
				if im.get_pixel(x,y).a<.44:continue
				points.append(Vector2(x+.5,y+.5));break # actual lowest opaque sample in this column
		if _qa_support_contours.size()>=16:_qa_support_contours.erase(_qa_support_contours.keys()[0])
		_qa_support_contours[key]=points
	var lowest:float=-INF
	for point in points:
		var local:Vector2=point-sprite.texture.get_size()*.5
		if sprite.flip_h:local.x=-local.x
		if sprite.flip_v:local.y=-local.y
		lowest=maxf(lowest,view.stage.to_local(sprite.to_global(local)).y)
	return absf(lowest-358.0) if is_finite(lowest) else INF
func check_support(view:BattleView,raw:Dictionary,label:String)->void:
	# Evaluate BOTH sides independent of the result; log actual deltas, no
	# hidden infinity/short-circuit and no threshold relaxation.
	var a:float=support_delta(view,0,raw);var b:float=support_delta(view,1,raw)
	print("GROUNDED_ACTUAL_SUPPORT ",label," actor0_delta_px=",a," actor1_delta_px=",b," floor=358 threshold=7 alpha=.44")
	check(a<=7.0 and b<=7.0,"actual projected opaque support pixels on floor "+label)

func check_miss(view:BattleView,clip:Dictionary,ranged:bool)->void:
	var target:Sprite2D=view._prototype_sprite(int(clip.cue.target))
	check(not clip.cue.contact and clip.cue.damage==0 and clip.cue.label=="ПРОМАХ","actual miss no hit or HP damage")
	check(bool(clip.cue.get("visual_miss_verified",false)) and float(clip.cue.get("visual_miss_clearance",0))>=43.9 and alpha_at(view,target,target.texture,clip.b)<.01,"actual off-silhouette endpoint sampled transparent")
	# Independently project the real target's actual opaque bounding rectangle.
	# Check the ENTIRE forward pigment envelope, not only centerline samples.
	var im:Image=qa_image(target.texture);var used:Rect2i=im.get_used_rect()
	var face:float=float(clip.cue.visual_facing);var edge:float=INF if face>0.0 else -INF
	for corner in [Vector2(used.position),Vector2(used.end.x,used.position.y),Vector2(used.position.x,used.end.y),Vector2(used.end)]:
		var q:Vector2=corner-target.texture.get_size()*.5
		if target.flip_h:q.x=-q.x
		if target.flip_v:q.y=-q.y
		var x:float=view.stage.to_local(target.to_global(q)).x
		edge=minf(edge,x) if face>0.0 else maxf(edge,x)
	var scale_factor:float=float(clip.get("size",1.0));var forward:float=38.0*scale_factor if str(clip.cue.style)=="fire_wave" else 28.0*scale_factor
	check((edge-Vector2(clip.b).x)*face>=forward,"actual target opaque bbox excludes entire projected forward plume/whiff envelope")
	if ranged:
		for j in 9:check(alpha_at(view,target,target.texture,Vector2(clip.a).lerp(Vector2(clip.b),float(j)/8.0))<.01,"actual ranged miss segment stays outside target raster")
	else:
		check(alpha_at(view,target,target.texture,clip.a)<.01,"actual melee whiff weapon tip stays outside target raster")
		check((edge-Vector2(clip.a).x)*face>=70.0*scale_factor,"actual melee miss leaves the whole broad pigment sweep off target")

func actual_frame(view:BattleView,cls:String,index:int,style:String,phase:String)->bool:
	if headless_only:return true
	await RenderingServer.frame_post_draw
	var clip:Dictionary=cue_clip(view,index,phase)
	if clip.is_empty():return false
	if video_only:
		# Proof of a real rendered frame, without synchronous viewport GPU
		# readback or PNG compression while the live x1 recorder is running.
		# Original 602f raw viewport PNGs remain separate durable evidence.
		check(root.size==Vector2i(1920,1080),"actual native rendered frame resolution "+style+" "+phase)
		print("GROUNDED_ALL15_RENDERED_FRAME ",cls," style=",style," exact_event=",index," phase=",phase," age=",clip.age," from=",clip.a," to=",clip.b," video_ms=",Time.get_ticks_msec()-video_start," viewport_readback=false")
		return true
	var img:Image=root.get_texture().get_image()
	check(img!=null and not img.is_empty() and img.get_size()==Vector2i(1920,1080),"actual native PNG "+style+" "+phase)
	if img==null or img.is_empty():return false
	var path:String=proof_dir.path_join("native_grounded_%s_%s_%s.png"%[cls,style,phase])
	check(img.save_png(path)==OK,"actual raw PNG saved "+style+" "+phase)
	print("GROUNDED_ALL15_RAW_FRAME ",path," exact_event=",index," phase=",phase," age=",clip.age," from=",clip.a," to=",clip.b)
	return true
func replay_class(shell:Control,raw:Dictionary,cls:String,rate:float)->void:
	var needed:Dictionary={}
	for skill in Presentation.DIRECT:
		if str(Presentation.DIRECT[skill][0])==cls:needed[skill]=false
	var result_hash:String=Worker.digest(raw);var pre:Dictionary=Presentation.initial_rows(raw)
	var view:=Probe.new();view.size_flags_vertical=Control.SIZE_EXPAND_FILL;view.size_flags_horizontal=Control.SIZE_EXPAND_FILL;shell.add_child(view)
	var state:Dictionary={"count":0,"terminal":false,"started":-1,"windup":false,"all_ground":true,"arrows_ok":true,"arrow_seen":false,"motion_seen":false,"last_own_skill":"","recovered":{},"windups":{},"archer_prelaunch":{},"release_flights":{}}
	var class_seen:Dictionary={};var pending:Array=[];var images:Dictionary={}
	view.actual_event_started.connect(func(i:int,ev:Dictionary):
		if not str(state.last_own_skill).is_empty():
			var previous:String=str(state.last_own_skill)
			var returned:bool=view.fighters[0].position.distance_to(Vector2(305,358))<.05 and ground_ok(view)
			if cls in ["archer","berserker"]:returned=returned and str(view._prototype_sprite(0).get_meta("visual_pose","idle"))=="idle"
			check(returned,"actual normal recovery before next event "+previous)
			if returned:state.recovered[previous]=true
			state.last_own_skill=""
		state.started=i
		heading.text="%s · %s%s"%[TITLES[cls],"" if int(ev.actor)==0 else "Соперник: ",str(ev.skill)]
	)
	view.visible_events_changed.connect(func(c:int,t:bool):state.count=c;state.terminal=t)
	view.actual_windup_started.connect(func(i:int,_cue:Dictionary):
		if i<0 or i>=raw.events.size():return
		var ev:Dictionary=raw.events[i];var clip:Dictionary=cue_clip(view,i,"windup")
		check(not clip.is_empty() and int(state.count)==i,"actual windup release before visible prefix")
		if clip.is_empty():return
		if str(ev.kind)=="miss":check_miss(view,clip,str(clip.cue.style) in Painterly.RANGED)
		var skill:String=str(ev.skill)
		if int(ev.actor)!=0 or str(ev.kind)!="attack" or int(ev.damage)<=0 or not needed.has(skill) or state.windups.has(skill):return
		var style:String=str(clip.cue.style)
		check(absf(float(clip.span)-float(Choreography.profile(style).strike))<.001,"actual exact release span "+skill)
		check(origin_alpha(view,clip,raw)>=.44,"independently sampled real origin alpha "+skill)
		if style in Painterly.BLADES or style in Painterly.ARCHER:check(str(clip.cue.visual_origin_source)=="weapon_mask","approved actual fitted weapon mask origin "+skill)
		if style in Painterly.ARCHER:
			var sp:Sprite2D=view._prototype_sprite(0)
			var sampled:float=origin_alpha(view,clip,raw)
			check(str(sp.get_meta("visual_pose",""))=="attack" and str(clip.cue.get("visual_prelaunch_pose",""))=="attack" and int(clip.cue.get("visual_launch_event",-1))==i and sampled>=.44,"actual approved draw pose + independently sampled opaque prelaunch bow "+skill)
			state.archer_prelaunch[skill]={"i":i,"a":clip.a,"b":clip.b,"alpha":sampled}
			var arrows:Array=[]
			for node in view.stage.get_children():
				if node.has_meta("solo_arrow_event") and not node.is_queued_for_deletion():arrows.append(node)
			check(arrows.size()==1,"one actual arrow at each real release "+skill)
			if arrows.size()==1:
				check(int(arrows[0].get_meta("solo_arrow_event"))==i and str(arrows[0].get_meta("solo_arrow_prelaunch_pose",""))=="attack" and float(arrows[0].get_meta("solo_arrow_origin_alpha",0))>=.44 and Vector2(arrows[0].get_meta("solo_arrow_from")).distance_to(Vector2(clip.a))<.05 and Vector2(arrows[0].get_meta("solo_arrow_to")).distance_to(Vector2(clip.b))<.05 and arrows[0].position.distance_to(Vector2(clip.a))<.05,"actual shaft, opaque prelaunch bow and pigment share exact endpoints "+skill)
		if rate==1.0:
			check_support(view,raw,"during release "+skill)
			native_windup_markers+=1
			print("GROUNDED_ALL15_WINDUP_MARKER ",cls," skill=",skill," event=",i," time_ms=",Time.get_ticks_msec()-video_start," origin_alpha=",origin_alpha(view,clip,raw)," span=",clip.span)
		state.windups[skill]=true
	)
	view.actual_impact_finished.connect(func(i:int,ev:Dictionary):
		var skill:String=str(ev.skill)
		var a:int=int(ev.actor);var b:int=int(ev.target)
		var expected:Dictionary=Presentation.describe(ev,pre.get(a,{}),pre.get(b,{}))
		Presentation.observe(pre,ev)
		var clip:Dictionary=cue_clip(view,i,"impact")
		if str(ev.kind)=="miss" and not clip.is_empty() and Painterly.enabled(clip.cue):check_miss(view,clip,str(clip.cue.style) in Painterly.RANGED)
		if not expected.is_empty() and not expected.direct and str(expected.style) in Painterly.STATUSES:
			check(not clip.is_empty() and Painterly.status_enabled(clip.get("cue",{})),"actual separate status painterly cue "+str(ev.kind)+" "+skill)
			if not clip.is_empty():
				check(clip.cue.label==expected.label and clip.cue.damage==ev.damage and clip.cue.absorbed==ev.absorbed,"actual status label, HP and absorbed exact")
				actual_statuses[expected.style]=true
		if not clip.is_empty():
			check(clip.cue.passives==expected.get("passives",[]),"actual sequential passive metadata only")
			for passive in clip.cue.passives:actual_passives[str(passive.style)]=true
		if int(ev.actor)!=0 or str(ev.kind)!="attack" or int(ev.damage)<=0 or not needed.has(skill) or class_seen.has(skill):return
		check(not clip.is_empty() and Painterly.enabled(clip.get("cue",{})),"actual painterly impact "+cls+" "+skill+" x"+str(rate))
		if not clip.is_empty():
			var c:Dictionary=clip.cue
			check(c.style==Presentation.DIRECT[skill][1] and c.actor==ev.actor and c.target==ev.target,"actual distinct exact class/skill/actor/target "+skill)
			check(c.damage==ev.damage and c.absorbed==ev.absorbed and int(state.count)==i+1,"actual exact damage/absorb/visible prefix "+skill)
			check(cue_clip(view,i,"windup").is_empty(),"actual matching stale windup removed "+skill)
			check(float(c.get("visual_contact_alpha",0.0))>=.44 and alpha_at(view,view._prototype_sprite(int(c.target)),view._prototype_sprite(int(c.target)).texture,clip.b)>=.44,"actual independently sampled opaque target contour "+skill)
			if cls=="archer":
				var launch:Dictionary=state.archer_prelaunch.get(skill,{})
				check(not launch.is_empty() and int(launch.get("i",-1))==i and float(launch.get("alpha",0))>=.44 and str(c.get("visual_origin_source",""))=="weapon_mask" and int(c.get("visual_launch_event",-1))==i and str(c.get("visual_prelaunch_pose",""))=="attack","actual same-event independent prelaunch opaque source retained at impact "+skill)
				if not launch.is_empty():check(Vector2(launch.a).distance_to(Vector2(clip.a))<.05 and Vector2(launch.b).distance_to(Vector2(clip.b))<.05 and absf(float(launch.alpha)-float(c.visual_origin_alpha))<.01,"same actual launch endpoint and source alpha through impact "+skill)
				check(str(c.get("visual_release_pose",""))=="idle" and shaft_free_pose(view,raw,0,i),"actual approved shaft-free released texture and planted sole at impact "+skill)
			else:check(origin_alpha(view,clip,raw)>=.44,"actual independently sampled release/weapon/body origin at impact "+skill)
			if rate==1.0:check_support(view,raw,"at contact "+skill)
			if cls=="mage":check(float(c.get("visual_release_alpha",0.0))>=.44,"actual forward arm-height alpha release "+skill)
			if not str(c.style) in Painterly.RANGED:check(Vector2(clip.a).distance_to(Vector2(clip.b))<=60.0,"actual grounded physical contact range "+skill)
			if cls=="berserker":check(str(view._prototype_sprite(0).get_meta("visual_pose","idle"))=="attack","actual approved Berserker attack pose at contact "+skill)
			if cls!="archer":check(view.fighters[0].position.distance_to(Vector2(305,358))>1.0 or absf(view._prototype_sprite(0).rotation)>.025,"actual nonzero grounded approach/cast at contact "+skill)
			check(view._ability_layer.clips.size()<=24,"bounded active effects")
			visible_styles["%d:%s"%[roundi(rate),str(c.style)]]=true
			print("GROUNDED_ALL15_VISIBLE class=",cls," rate=",rate," exact_event=",i," skill=",skill," style=",c.style," raw_damage=",ev.damage," raw_absorbed=",ev.absorbed," contact_alpha=",c.get("visual_contact_alpha",0)," distance=",Vector2(clip.a).distance_to(Vector2(clip.b))," time_ms=",Time.get_ticks_msec()-video_start)
		class_seen[skill]=true;state.last_own_skill=skill;pending.append({"i":i,"style":Presentation.DIRECT[skill][1]})
		progress_label.text="QA · ×%d · %d/15"%[roundi(rate),class_seen.size()]
	)
	view.set_speed(rate);view.play(raw)
	var deadline:int=Time.get_ticks_msec()+(30000 if rate==1.0 else 9000)
	while not bool(state.terminal) and Time.get_ticks_msec()<deadline:
		await process_frame
		if not ground_ok(view):state.all_ground=false
		var active:int=int(state.started)
		if active>=0 and active<raw.events.size() and int(raw.events[active].actor)==0 and needed.has(str(raw.events[active].skill)):
			var style:String=Presentation.DIRECT[str(raw.events[active].skill)][1]
			if view.fighters[0].position.distance_to(Vector2(305,358))>1.0:state.motion_seen=true
			var wind:Dictionary=cue_clip(view,active,"windup")
			if not wind.is_empty():
				check(int(state.count)==active,"windup cannot expose future event")
				check(absf(float(wind.span)-float(Choreography.profile(style).strike))<.001,"actual windup progress clock matches real presentation release span")
				if cls=="archer":
					var n:int=0
					for node in view.stage.get_children():
						if node.has_meta("solo_arrow_event") and not node.is_queued_for_deletion():
							n+=1
							if int(node.get_meta("solo_arrow_event"))!=active or not bool(node.get_meta("solo_arrow_released",false)):state.arrows_ok=false
					if n>1:state.arrows_ok=false
					if n==1:
						state.arrow_seen=true
						if not shaft_free_pose(view,raw,0,active):state.arrows_ok=false
						elif not state.release_flights.has(style):
							state.release_flights[style]=true
							if rate==1.0:print("GROUNDED_ARCHER_REAL_FLIGHT_RELEASED ",style," event=",active," idle_exact=true one_actual_arrow=true time_ms=",Time.get_ticks_msec()-video_start)
				if not headless_only and not bool(state.windup) and float(wind.age)/float(wind.span)>.21:
					if await actual_frame(view,cls,active,style,"windup"):state.windup=true;native_windup_count+=1
		if not headless_only and not pending.is_empty():
			var item:Dictionary=pending.pop_front()
			if await actual_frame(view,cls,int(item.i),str(item.style),"impact"):images[item.style]=true;native_impact_count+=1
		elif headless_only:pending.clear()
		if class_seen.size()==3 and pending.is_empty() and state.recovered.size()==3:break
	check(class_seen.size()==3,"all three actual positive direct events "+cls+" ×"+str(rate))
	check(state.recovered.size()==3,"all three actual normal recoveries observed "+cls+" ×"+str(rate))
	check(state.windups.size()==3,"three distinct actual windup markers "+cls+" ×"+str(rate))
	check(bool(state.all_ground),"all visible actual actors stay on independent floor y358, no stretch "+cls)
	check(bool(state.arrows_ok),"no duplicate actual Archer projectile")
	if not headless_only:
		check(bool(state.windup),"native actual class rendered windup frame "+cls)
		check(images.size()==3,"three native actual class rendered impact frames "+cls)
		if cls=="archer":check(bool(state.arrow_seen) and state.release_flights.size()==3,"native all three actual Archer styles show one arrow and actual shaft-free idle texture during flight")
		else:check(bool(state.motion_seen),"native actual nonzero grounded approach/cast observed")
	await create_timer(.30 if not headless_only else .02).timeout
	view.skip();await process_frame
	check(view._ability_layer.clips.is_empty() and view._prototype_active_actor==-1 and view._solo_arrow_launch.is_empty(),"skip clears actual clips, active approach and matching launch history")
	check(ground_ok(view) and Worker.digest(raw)==result_hash,"grounded restored pose and immutable raw result")
	view.queue_free();await process_frame
func mirror_fixture(cls:String,avatar:int,seed:int)->Dictionary:
	var a:Dictionary=Economy.init_player({"id":"mirror-left","nick":"QA left","class_id":"assassin","level":35,"avatar":0},"f2p",rng(seed+17))
	var b:Dictionary=Economy.init_player({"id":"mirror-right","nick":"QA right","class_id":cls,"level":35,"avatar":avatar},"f2p",rng(seed+29))
	return Combat.fight(a,b,rng(seed),true)
func mirror_replay(shell:Control,raw:Dictionary,ndx:int,label:String)->void:
	var view:=Probe.new();view.size_flags_vertical=Control.SIZE_EXPAND_FILL;shell.add_child(view)
	var before:String=Worker.digest(raw);var hit:=[false];var wind:=[false];var launch:Dictionary={}
	view.actual_windup_started.connect(func(i:int,_c:Dictionary):
		if i!=ndx:return
		var clip:Dictionary=cue_clip(view,i,"windup")
		check(not clip.is_empty(),label+" actual mirrored windup")
		if clip.is_empty():return
		var sp:Sprite2D=view._prototype_sprite(1)
		check(sp.flip_h and str(clip.cue.visual_origin_source)=="weapon_mask" and origin_alpha(view,clip,raw)>=.44,label+" mirrored actual fitted weapon/bow mask sample")
		if str(clip.cue.style) in Painterly.ARCHER:
			check(str(sp.get_meta("visual_pose",""))=="attack" and str(clip.cue.get("visual_prelaunch_pose",""))=="attack",label+" actual mirrored approved draw prelaunch")
			launch.merge({"i":i,"a":clip.a,"b":clip.b,"alpha":origin_alpha(view,clip,raw)},true)
		if str(raw.events[i].kind)=="miss":check_miss(view,clip,true)
		wind[0]=true
	)
	view.actual_impact_finished.connect(func(i:int,ev:Dictionary):
		if i!=ndx:return
		var clip:Dictionary=cue_clip(view,i,"impact")
		check(not clip.is_empty() and clip.cue.damage==ev.damage and clip.cue.absorbed==ev.absorbed,label+" actual mirrored raw impact boundary")
		if not clip.is_empty() and str(clip.cue.style) in Painterly.ARCHER:
			check(int(launch.get("i",-1))==i and float(launch.get("alpha",0))>=.44 and str(clip.cue.get("visual_release_pose",""))=="idle" and shaft_free_pose(view,raw,1,i),label+" actual mirrored same-event prelaunch proof and shaft-free release")
			if not launch.is_empty():check(Vector2(launch.a).distance_to(Vector2(clip.a))<.05 and Vector2(launch.b).distance_to(Vector2(clip.b))<.05,label+" actual mirrored exact launch endpoints at impact")
		if not clip.is_empty() and str(ev.kind)=="miss":check_miss(view,clip,true);ranged_miss_proofs+=1
		hit[0]=true
	)
	view.set_speed(8.0);view.play(raw)
	var deadline:int=Time.get_ticks_msec()+9000
	while not bool(hit[0]) and view.running and Time.get_ticks_msec()<deadline:await process_frame
	check(wind[0] and hit[0],label+" actual recorded mirrored event reached")
	if wind[0] and hit[0]:mirror_proofs+=1
	view.skip();await process_frame
	check(Worker.digest(raw)==before and ground_ok(view) and view._solo_arrow_launch.is_empty(),label+" raw unchanged, grounded restored and launch cleared")
	view.queue_free();await process_frame
func mirror_checks(shell:Control)->void:
	var ranged_miss:Dictionary={}
	for pair in [["assassin",1],["berserker",3],["archer",2]]:
		var cls:String=pair[0];var avatar:int=int(pair[1]);var chosen:Dictionary={}
		for n in 12:
			var raw:Dictionary=mirror_fixture(cls,avatar,91511+avatar*100+n)
			for j in raw.get("events",[]).size():
				var ev:Dictionary=raw.events[j]
				if int(ev.actor)!=1 or not Presentation.DIRECT.has(str(ev.skill)) or Presentation.DIRECT[str(ev.skill)][0]!=cls:continue
				if str(ev.kind)=="attack" and int(ev.damage)>0 and chosen.is_empty():chosen={"raw":raw,"index":j}
				if cls=="archer" and str(ev.kind)=="miss" and ranged_miss.is_empty():ranged_miss={"raw":raw,"index":j}
			if not chosen.is_empty() and (cls!="archer" or not ranged_miss.is_empty()):break
		check(not chosen.is_empty(),"actual mirrored class event "+cls)
		if not chosen.is_empty():await mirror_replay(shell,chosen.raw,int(chosen.index),"actual mirrored avatar "+str(avatar)+" "+cls)
	check(not ranged_miss.is_empty(),"actual mirrored ranged miss fixture")
	if not ranged_miss.is_empty():await mirror_replay(shell,ranged_miss.raw,int(ranged_miss.index),"actual mirrored ranged miss")
	check(mirror_proofs==4 and ranged_miss_proofs>=1,"actual mirrored mask and off-silhouette ranged miss coverage")

# One bounded real native fire-wave miss (mirror mage vs actual assassin),
# to show the full warm plume stays beside the target, not a centerline-only
# numerical pass. This is diagnostic footage after the 15 actual styles.
func native_fire_miss(shell:Control)->void:
	var chosen:Dictionary={};var earliest:int=100000
	for n in 24:
		var raw:Dictionary=mirror_fixture("mage",2,93811+n)
		for j in raw.get("events",[]).size():
			var ev:Dictionary=raw.events[j]
			if int(ev.actor)==1 and str(ev.skill)=="Огненная волна" and str(ev.kind)=="miss" and j<earliest:chosen={"raw":raw,"index":j};earliest=j;break
		if earliest<=6:break
	check(not chosen.is_empty(),"actual native mage fire-wave miss fixture found")
	if chosen.is_empty():return
	var raw:Dictionary=chosen.raw;var ndx:int=int(chosen.index);var before:String=Worker.digest(raw)
	var view:=Probe.new();view.size_flags_vertical=Control.SIZE_EXPAND_FILL;shell.add_child(view)
	var state:Dictionary={"released":false,"hit":false,"wind_frame":false,"impact_frame":false,"target_position":Vector2.ZERO,"target_modulate":Color.WHITE}
	view.actual_event_started.connect(func(i:int,ev:Dictionary):
		heading.text="QA · МАГ · "+str(ev.skill)+( " · реальный промах" if i==ndx else "")
	)
	view.actual_windup_started.connect(func(i:int,_cue:Dictionary):
		if i!=ndx:return
		var clip:Dictionary=cue_clip(view,i,"windup")
		check(not clip.is_empty(),"native actual fire miss windup")
		if clip.is_empty():return
		check_miss(view,clip,true);state.released=true
		state.target_position=view.fighters[int(clip.cue.target)].position;state.target_modulate=view.fighters[int(clip.cue.target)].modulate
		print("GROUNDED_FIRE_MISS_RELEASE actual_event=",i," clear=",clip.cue.visual_miss_clearance," from=",clip.a," to=",clip.b," elapsed=",Time.get_ticks_msec()-video_start)
	)
	view.actual_impact_finished.connect(func(i:int,ev:Dictionary):
		if i!=ndx:return
		var clip:Dictionary=cue_clip(view,i,"impact")
		check(not clip.is_empty(),"native actual fire miss impact boundary")
		if clip.is_empty():return
		check_miss(view,clip,true)
		var target:Node2D=view.fighters[int(ev.target)]
		check(target.position==state.target_position and target.modulate==state.target_modulate,"actual fire miss causes no target hurt or recoil")
		state.hit=true
	)
	view.set_speed(1.0);view.play(raw)
	var deadline:int=Time.get_ticks_msec()+18000
	while view.running and Time.get_ticks_msec()<deadline:
		await process_frame
		if bool(state.released) and not bool(state.wind_frame):
			var wind:Dictionary=cue_clip(view,ndx,"windup")
			if not wind.is_empty() and float(wind.age)/float(wind.span)>=.50:
				state.wind_frame=await actual_frame(view,"mage_actual_miss",ndx,"fire_wave","windup")
		if bool(state.hit) and not bool(state.impact_frame):state.impact_frame=await actual_frame(view,"mage_actual_miss",ndx,"fire_wave","impact")
		if bool(state.hit) and bool(state.impact_frame):break
	check(bool(state.released) and bool(state.hit) and bool(state.wind_frame) and bool(state.impact_frame),"actual native full-size fire plume miss and noncontact whiff rendered samples, recorder proof")
	view.skip();await process_frame
	check(Worker.digest(raw)==before and ground_ok(view),"actual native fire miss raw immutable and grounded reset")
	view.queue_free();await process_frame

# Strict event-local native diagnostic. The original full showcase gate above
# remains unchanged (including its prior failed >=.50 sampling assertion).
# Observe every actual frame-post-draw instead of waiting for an age then
# yielding again. No GPU readback, alpha scan, stdout, PNG or replay-clock
# intervention during the selected windup/contact. Audit only afterward.
func native_fire_miss_diagnostic(shell:Control)->void:
	var chosen:Dictionary={};var earliest:int=100000
	for n in 24: # identical deterministic fixture selection to native_fire_miss
		var seed:int=93811+n;var raw:Dictionary=mirror_fixture("mage",2,seed)
		for j in raw.get("events",[]).size():
			var ev:Dictionary=raw.events[j]
			if int(ev.actor)==1 and str(ev.skill)=="Огненная волна" and str(ev.kind)=="miss" and j<earliest:chosen={"raw":raw,"index":j,"seed":seed};earliest=j;break
		if earliest<=6:break
	check(not chosen.is_empty(),"diagnostic identical actual mage fire-wave miss fixture found")
	if chosen.is_empty():return
	var raw:Dictionary=chosen.raw;var ndx:int=int(chosen.index);var before:String=Worker.digest(raw)
	check(ndx==9 and int(raw.events[ndx].actor)==1 and str(raw.events[ndx].kind)=="miss","diagnostic same mirrored raw miss event9 as frozen 64d evidence")
	print("GROUNDED_FIRE_DIAGNOSTIC_FIXTURE seed=",chosen.seed," event=",ndx," hash=",before," rate=1.0 source=",source_sha)
	var view:=Probe.new();view.size_flags_vertical=Control.SIZE_EXPAND_FILL;shell.add_child(view)
	var state:Dictionary={"released":false,"hit":false,"next":false,"wind":{},"impact":{},"frames":[],"release_us":0,"impact_us":0,"target_position":Vector2.ZERO,"target_modulate":Color.WHITE,"target_transform":Transform2D.IDENTITY,"target_texture":null,"target_hp":-1,"contact_unchanged":false}
	view.actual_event_started.connect(func(i:int,ev:Dictionary):
		heading.text="QA · МАГ · "+str(ev.skill)+( " · реальный промах" if i==ndx else "")
		if i>ndx:state.next=true
	)
	view.actual_windup_started.connect(func(i:int,_cue:Dictionary):
		if i!=ndx:return
		var clip:Dictionary=cue_clip(view,i,"windup")
		if clip.is_empty():return
		var actor:int=int(clip.cue.target);var target:Node2D=view.fighters[actor];var sprite:Sprite2D=view._prototype_sprite(actor)
		state.wind=clip.duplicate(true);state.released=true;state.release_us=Time.get_ticks_usec()
		state.target_position=target.position;state.target_modulate=target.modulate;state.target_transform=sprite.global_transform;state.target_texture=sprite.texture;state.target_hp=int(view.stage.hp[actor])
	)
	view.actual_impact_finished.connect(func(i:int,ev:Dictionary):
		if i!=ndx:return
		var clip:Dictionary=cue_clip(view,i,"impact")
		if clip.is_empty():return
		var actor:int=int(ev.target);var target:Node2D=view.fighters[actor];var sprite:Sprite2D=view._prototype_sprite(actor)
		state.impact=clip.duplicate(true);state.hit=true;state.impact_us=Time.get_ticks_usec()
		state.contact_unchanged=target.position==state.target_position and target.modulate==state.target_modulate and sprite.global_transform==state.target_transform and sprite.texture==state.target_texture and int(view.stage.hp[actor])==int(state.target_hp)
	)
	# The real renderer signal, not an inferred process-frame/clip creation.
	# Store bounded metadata only; even the print happens after the rendered
	# window so instrumentation cannot stall the two hundred ms authored cast.
	var rendered:Callable=func():
		if not bool(state.released) or bool(state.next) or state.frames.size()>=96:return
		var phase:String="impact" if bool(state.hit) else "windup"
		var clip:Dictionary=cue_clip(view,ndx,phase)
		if clip.is_empty():return
		var frame:int=Engine.get_frames_drawn()
		if not state.frames.is_empty() and int(state.frames.back().frame)==frame:return
		var now:int=Time.get_ticks_usec()
		state.frames.append({"frame":frame,"phase":phase,"age":float(clip.age),"span":float(clip.span),"progress":float(clip.age)/maxf(float(clip.span),.001),"from":Vector2(clip.a),"to":Vector2(clip.b),"release_ms":float(now-int(state.release_us))/1000.0,"video_ms":Time.get_ticks_msec()-video_start,"viewport":root.size})
	RenderingServer.frame_post_draw.connect(rendered)
	progress_label.text="QA · ×1 · фактический промах"
	view.set_speed(1.0);view.play(raw)
	var deadline:int=Time.get_ticks_msec()+18000
	while view.running and not bool(state.next) and Time.get_ticks_msec()<deadline:
		await process_frame
		if bool(state.hit) and Time.get_ticks_usec()-int(state.impact_us)>=160000:break
	RenderingServer.frame_post_draw.disconnect(rendered)
	var winds:Array=[];var impacts:Array=[];var nearest_half:float=-1.0;var nearest_late:float=-1.0;var max_progress:float=-1.0;var max_frame_gap:float=0.0
	for sample in state.frames:
		check(sample.viewport==Vector2i(1920,1080),"diagnostic actual native frame resolution")
		print("GROUNDED_FIRE_DIAGNOSTIC_RENDERED event=",ndx," frame=",sample.frame," phase=",sample.phase," age=",sample.age," span=",sample.span," progress=",sample.progress," release_ms=",sample.release_ms," video_ms=",sample.video_ms," from=",sample.from," to=",sample.to," viewport_readback=false")
		if sample.phase=="windup":
			if not winds.is_empty():max_frame_gap=maxf(max_frame_gap,float(sample.release_ms)-float(winds.back().release_ms))
			winds.append(sample);var q:float=float(sample.progress);max_progress=maxf(max_progress,q)
			if nearest_half<0.0 or absf(q-.50)<absf(nearest_half-.50):nearest_half=q
			if nearest_late<0.0 or absf(q-.80)<absf(nearest_late-.80):nearest_late=q
		else:impacts.append(sample)
	check(bool(state.released) and bool(state.hit) and bool(state.contact_unchanged),"diagnostic actual raw miss release and unchanged target HP, position, transform, texture, modulate at contact")
	# Strict: preserve the old >=.50 requirement AND require three distinct
	# rendered launch samples plus a genuinely late >=.70 sample. The nearest
	# age is reported even on FAIL; a missed late phase is never promoted.
	check(winds.size()>=3 and max_progress>=.70 and not impacts.is_empty(),"diagnostic actual >=3 distinct windup frames including late >=.70 and rendered whiff")
	var monotonic:bool=true
	for j in range(1,winds.size()):
		if float(winds[j].age)<=float(winds[j-1].age):monotonic=false
	check(monotonic,"diagnostic authored windup progresses across actual rendered frames")
	# The target is independently verified at release/contact above. Only now
	# read its fitted alpha and support texture; no synchronous capture work
	# during flight. If a new event moved it, fail instead of inventing proof.
	if bool(state.released) and bool(state.hit):
		var actor:int=int(raw.events[ndx].target);var sprite:Sprite2D=view._prototype_sprite(actor);var target:Node2D=view.fighters[actor]
		var unchanged:bool=sprite.global_transform==state.target_transform and sprite.texture==state.target_texture and target.position==state.target_position and target.modulate==state.target_modulate and not bool(state.next)
		check(unchanged,"diagnostic exact release target transform retained for deferred alpha-envelope verification")
		if unchanged:check_miss(view,state.wind,true);check_miss(view,state.impact,true)
	var release_to_impact:float=float(int(state.impact_us)-int(state.release_us))/1000.0 if bool(state.hit) else -1.0
	var first_sample_delay:float=float(winds.front().release_ms) if not winds.is_empty() else -1.0
	var last_sample_to_impact:float=release_to_impact-float(winds.back().release_ms) if not winds.is_empty() and bool(state.hit) else -1.0
	print("GROUNDED_FIRE_DIAGNOSTIC_METRICS event=",ndx," windup_frames=",winds.size()," impact_frames=",impacts.size()," nearest_half=",nearest_half," nearest_late=",nearest_late," max_progress=",max_progress," max_windup_frame_gap_ms=",max_frame_gap," release_to_first_render_ms=",first_sample_delay," last_render_to_impact_ms=",last_sample_to_impact," release_to_impact_ms=",release_to_impact," viewport_pngs=0 authored_clock_unchanged=true")
	view.skip();await process_frame
	check(Worker.digest(raw)==before and ground_ok(view),"diagnostic raw immutable and grounded reset")
	view.queue_free();await process_frame

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ready="):ready_path=arg.trim_prefix("--ready=")
		if arg.begins_with("--recording="):recorder_path=arg.trim_prefix("--recording=")
		if arg.begins_with("--proof-dir="):proof_dir=arg.trim_prefix("--proof-dir=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
		if arg=="--headless-only":headless_only=true
		if arg=="--video-only":video_only=true
		if arg=="--miss-diagnostic-only":miss_diagnostic_only=true
	if source_sha.is_empty() or (not headless_only and (DisplayServer.get_name()=="headless" or ready_path.is_empty() or recorder_path.is_empty() or proof_dir.is_empty())):printerr("Exact source SHA + native recorder or headless flag required");quit(2);return
	if miss_diagnostic_only and (headless_only or not video_only):printerr("Event-local fire diagnostic requires actual native video-only recorder");quit(2);return
	root.borderless=not headless_only;root.size=Vector2i(1920,1080);root.position=Vector2i.ZERO
	var game:Node=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.save_path="user://native_grounded_all15_isolated.save"
	var initial_rng:int=game.rng.state
	Painterly.prepare()
	check(Painterly.STYLES.size()==15 and Choreography.PROFILES.size()==15,"15 distinct class presentation profiles")
	if not miss_diagnostic_only:
		for i in CLASSES.size():
			var raw:Dictionary=fixture(CLASSES[i],i)
			check(raw.get("ok",false),"actual canonical raw fixture "+CLASSES[i]);raw_results.append(raw)
			print("GROUNDED_ALL15_RAW_FIXTURE ",CLASSES[i]," hash=",Worker.digest(raw)," events=",raw.get("events",[]).size())
	var shell:=VBoxContainer.new();shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shell.add_theme_constant_override("separation",0);root.add_child(shell)
	var bar:=PanelContainer.new();bar.custom_minimum_size.y=58;shell.add_child(bar)
	var skin:=StyleBoxFlat.new();skin.bg_color=Color("141f28");skin.border_color=Color("5a6c76");skin.border_width_bottom=1;skin.content_margin_left=22;skin.content_margin_right=22;bar.add_theme_stylebox_override("panel",skin)
	var h:=HBoxContainer.new();bar.add_child(h)
	heading=Label.new();heading.add_theme_font_override("font",Art.battle_font());heading.add_theme_font_size_override("font_size",27);heading.add_theme_color_override("font_color",Color("e8d1a0"));heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL;heading.text="Рубеж · живописные умения · фактические события";h.add_child(heading)
	progress_label=Label.new();progress_label.add_theme_font_override("font",Art.battle_font());progress_label.add_theme_font_size_override("font_size",19);progress_label.add_theme_color_override("font_color",Color("c3d6e0"));progress_label.text="QA · 0/15";h.add_child(progress_label)
	await process_frame
	if not headless_only:
		await RenderingServer.frame_post_draw
		if not marker(ready_path):quit(2);return
		var limit:int=Time.get_ticks_msec()+15000
		while not FileAccess.file_exists(recorder_path) and Time.get_ticks_msec()<limit:await process_frame
		if not FileAccess.file_exists(recorder_path):quit(2);return
	video_start=Time.get_ticks_msec()
	if miss_diagnostic_only:
		await native_fire_miss_diagnostic(shell)
		check(game.rng.state==initial_rng,"diagnostic visual-only Game RNG unchanged")
		print("GROUNDED_FIRE_DIAGNOSTIC ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," source=",source_sha," save_enabled=",game.save_enabled," viewport_pngs=0")
		quit(0 if failures==0 else 1);return
	for rate in ([8.0,16.0] if headless_only else [1.0]):
		for i in CLASSES.size():await replay_class(shell,raw_results[i],CLASSES[i],rate)
	if headless_only:await mirror_checks(shell)
	else:
		check(native_windup_markers==15,"15 actual native windup event markers, continuous recorder review")
		await native_fire_miss(shell)
	check(visible_styles.size()==(30 if headless_only else 15),"all 15 actual direct styles per requested replay speed")
	check(game.rng.state==initial_rng,"visual-only Game RNG unchanged")
	check(Painterly._stamps.size()==4 and Painterly._anchors.size()<=96 and Painterly._contact_images.size()<=8,"bounded painterly caches")
	print("GROUNDED_ALL15_STATUS ",actual_statuses.keys()," PASSIVES ",actual_passives.keys())
	print("GROUNDED_ALL15_SHOWCASE ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," style_speed_pairs=",visible_styles.size()," native_rendered_windup_samples=",native_windup_count," native_windup_markers=",native_windup_markers," native_rendered_impacts=",native_impact_count," video_only=",video_only," viewport_pngs=",0 if video_only or headless_only else native_windup_count+native_impact_count+2," mirrored=",mirror_proofs," ranged_miss=",ranged_miss_proofs," source=",source_sha," save_enabled=",game.save_enabled)
	quit(0 if failures==0 else 1)
