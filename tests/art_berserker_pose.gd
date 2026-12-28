extends SceneTree
## True replay routing and mandatory final seven attacking raster slots.
## `--allow-missing-art` is a development fallback smoke, not the release gate.
const View=preload("res://scripts/battle_view.gd")
const Art=preload("res://scripts/art.gd")
const Combat=preload("res://scripts/combat.gd")
var failures:int=0
var missing:int=0

func _initialize()->void:_run.call_deferred()

func check(ok:bool,label:String)->void:
	if not ok:failures+=1;push_error("FAIL "+label)

func _actor(id:String,cls:String,fast:bool=false)->Dictionary:
	# Explicit engine fixture with no equipment/appearance override.
	return {"id":id,"nick":id,"class_id":cls,"level":1,"avatar":0,"equipment":{},"base_stats":{"hp":1200.0,"atk":35.0,"matk":20.0,"def":8.0,"speed":320.0 if fast else 30.0,"crit":0.0,"crit_dmg":1.8,"dodge":0.0,"lifesteal":0.0}}

func _hash(t:Texture2D)->int:
	if t==null:return -1
	var i:=t.get_image()
	if i==null or i.is_empty():return -1
	if i.is_compressed():i.decompress()
	return hash(i.get_data())

func _first_attack(result:Dictionary,actor_id:int)->int:
	var events:Array=result.get("events",[])
	for i in events.size():
		if int(events[i].get("actor",-1))==actor_id and str(events[i].get("kind","")) in ["attack","miss"]:return i
	return -1

func _same_as_pose(sprite:Sprite2D,actor:Dictionary,size:int,pose:String)->bool:
	if sprite==null:return false
	var expected:Texture2D=Art.sprite_pose(actor,pose,size,int(actor.get("avatar",0))) if pose!="idle" and Art.has_pose(actor,pose,int(actor.get("avatar",0))) else Art.base_sprite(actor,size,int(actor.get("avatar",0)))
	return _hash(sprite.texture)==_hash(expected)

func _run()->void:
	var dev:bool=OS.get_cmdline_user_args().has("--allow-missing-art")
	for tier in range(7):
		var a:Dictionary={"class_id":"berserker","gear_visual_tier":tier,"avatar":0}
		var path:String="res://assets/art/generated/"+Art.hero_asset_key("berserker",tier)+"_attack.png"
		if not ResourceLoader.exists(path) or not Art.has_pose(a,"attack",0):
			missing+=1
			if not dev:check(false,"mandatory same-tier attacking raster missing: "+path)
			check(_hash(Art.sprite_pose(a,"attack",288,0))==_hash(Art.base_sprite(a,288,0)),"missing exact tier uses same-tier idle, never substitute "+str(tier))
		else:
			var idle:Texture2D=Art.base_sprite(a,288,0)
			var pose:Texture2D=Art.sprite_pose(a,"attack",288,0)
			# Authored wide lunge expands only horizontal canvas; same physical
			# body/head scale and feet baseline, complete genuine blade.
			check(idle.get_height()==pose.get_height() and _hash(idle)!=_hash(pose),"distinct same-height idle/attack texture tier "+str(tier))
			var attack_layout:Dictionary=Art.hero_render_layout(a,288,0,"attack")
			check(not attack_layout.is_empty() and not bool(attack_layout.get("clips",true)),"authored attack content does not clip tier "+str(tier))
			var mask:Texture2D=Art.weapon_mask(a,288,0,"attack")
			check(mask!=null and mask.get_size()==pose.get_size(),"exact weapon mask shares rectangular pose canvas tier "+str(tier))
			check(pose.get_image().get_used_rect().has_area(),"visible attack texture tier "+str(tier))
	var view:=View.new()
	view.size=Vector2(960,476)
	root.add_child(view)
	var rng:=RandomNumberGenerator.new();rng.seed=850291
	# Duel replay consumes a real recorded attack event, not an invented frame.
	var duel:Dictionary=Combat.fight(_actor("b","berserker",true),_actor("w","warrior"),rng,true)
	var strike:int=_first_attack(duel,0)
	check(strike>=0 and not duel.get("team_mode",false),"real 1v1 berserker strike available")
	if strike>=0:
		view.play(duel)
		var tv:TeamBattleView=view.team_view as TeamBattleView
		if is_instance_valid(tv._t):tv._t.kill()
		tv.event_ndx=strike;tv._step()
		var sp:Sprite2D=tv.bodies[0].get_node("BaseSprite")
		var pose_size:int=roundi(float(tv.sizes[0])*2)
		# Delayed attack appearance now follows the actual anticipation;
		# sample its true release state, not the moment of dispatch.
		var deadline:int=Time.get_ticks_msec()+500
		while Time.get_ticks_msec()<deadline and not _same_as_pose(sp,tv.rows[0],pose_size,"attack"):
			await process_frame
		check(_same_as_pose(sp,tv.rows[0],pose_size,"attack"),"duel dispatches exact attack or honest fallback")
		view.skip()
		check(_same_as_pose(sp,tv.rows[0],pose_size,"idle") and is_zero_approx(tv.bodies[0].rotation),"duel skip restores idle and body rotation")

	# Ordinary party replay (same actual target semantics as before).
	var left:Array=[_actor("b0","berserker",true),_actor("w0","warrior"),_actor("a0","assassin")]
	var right:Array=[_actor("w1","warrior"),_actor("m1","mage"),_actor("a1","assassin")]
	var team_result:Dictionary=Combat.team_fight(left,right,rng,true)
	strike=_first_attack(team_result,0)
	check(strike>=0 and team_result.get("team_mode",false),"real team strike")
	if strike>=0:
		view.play(team_result)
		var team=view.team_view
		if is_instance_valid(team._t):team._t.kill()
		team.event_ndx=strike;team._step()
		var sp:Sprite2D=team.bodies[0].get_node("BaseSprite")
		var size:int=roundi(float(team.sizes[0])*2)
		var deadline:int=Time.get_ticks_msec()+500
		while Time.get_ticks_msec()<deadline and not _same_as_pose(sp,team.rows[0],size,"attack"):await process_frame
		check(_same_as_pose(sp,team.rows[0],size,"attack"),"party dispatches same-tier attack or fallback")
		view.skip()
		check(_same_as_pose(sp,team.rows[0],size,"idle"),"party skip restores idle")
	# 30x30 uses actual recorded compact events; the animation is visual only.
	left=[];right=[]
	for i in range(30):
		left.append(_actor("L%d"%i,"berserker" if i==0 else "warrior",i==0))
		right.append(_actor("R%d"%i,"warrior"))
	var mass:Dictionary=Combat.team_fight(left,right,rng,true)
	strike=_first_attack(mass,0)
	check(strike>=0 and mass.get("mass_mode",false) and mass["initial_units"].size()==60,"real 30x30 strike and actors")
	if strike>=0:
		view.play(mass)
		var team=view.team_view
		if is_instance_valid(team._t):team._t.kill()
		team.event_ndx=strike;team._mass_step()
		var sp:Sprite2D=team.bodies[0].get_node("BaseSprite")
		var size:int=roundi(float(team.sizes[0])*2)
		check(_same_as_pose(sp,team.rows[0],size,"attack"),"mass dispatches exact attack or fallback")
		view.skip()
		check(_same_as_pose(sp,team.rows[0],size,"idle"),"mass skip restores idle")
		for u in mass["units"]:
			var id:int=int(u["index"])
			check(int(team.rows[id]["hp"])==int(u["hp"]),"mass final HP unchanged by pose")
	# Manual visual describes its last real recorded event, not a fictional strike.
	var session:Dictionary=Combat.begin_battle([_actor("manual_b","berserker",true)],[_actor("manual_w","warrior")],rng,["manual_b"],true)
	var choice:Dictionary=Combat.battle_choice(session)
	if choice.get("waiting",false):Combat.battle_step(session,int(choice.get("recommended_target",1)),"basic")
	var snapshot:Dictionary=Combat.battle_snapshot(session)
	var es:Array=snapshot.get("events",[])
	# Reflect or lifesteal may follow the actual player's hit in the same
	# recorded round. The visible swing must correspond to this real attack.
	var latest_strike:Dictionary={}
	if not es.is_empty():
		var latest_round:int=int(es.back().get("round",-1))
		for i in range(es.size()-1,-1,-1):
			var recent:Dictionary=es[i]
			if int(recent.get("round",-1))!=latest_round:break
			if int(recent.get("actor",-1))==0 and str(recent.get("kind","")) in ["attack","miss"]:latest_strike=recent;break
	check(not latest_strike.is_empty(),"manual latest real round contains berserker strike")
	if not latest_strike.is_empty():
		view.show_snapshot(snapshot)
		var team=view.team_view
		var sp:Sprite2D=team.bodies[0].get_node("BaseSprite")
		var size:int=roundi(float(team.sizes[0])*2)
		check(_same_as_pose(sp,team.rows[0],size,"attack"),"manual last event dispatches pose or honest fallback")
		await create_timer(.30).timeout
		check(_same_as_pose(sp,team.rows[0],size,"idle"),"manual display returns idle")
	view.queue_free()
	await process_frame
	print("BERSERKER POSE ","DEV FALLBACK ONLY" if dev and missing>0 else "STRICT"," missing_attack_assets=",missing," failures=",failures)
	quit(0 if failures==0 else 1)
