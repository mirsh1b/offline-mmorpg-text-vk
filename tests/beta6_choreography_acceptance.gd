extends RefCounted
## Same native gate, renderer-only current detailed Combat results generated
## from actual persistent QA roster. No fabricated events or matchmaking claim.
const Combat=preload("res://scripts/combat.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
const Art=preload("res://scripts/art.gd")
const Presentation=preload("res://scripts/ability_event_presentation.gd")

static func roster(game:Node,mass_initial:Array,side:int,classes:Array)->Array:
	var out:Array=[]
	for cls in classes:
		for row in mass_initial:
			if int(row.get("side",-1))!=side or str(row.get("class_id",""))!=cls:continue
			var actor:Dictionary=game.get_actor(str(row.get("id","")))
			if not actor.is_empty() and str(actor.get("class_id",""))==cls:out.append(actor.duplicate(true));break
	return out

# Focused repair: two actual existing level-one NPCs from the current
# disposable world, no synthetic event or matchmaking claim.
static func focused_duel(test:Variant,game:Node,folder:String)->bool:
	var selected:Array=[]
	var classes:Array=["berserker","warrior"]
	for side in 2:
		for actor in game.npcs:
			if str(actor.get("class_id",""))!=classes[side]:continue
			selected.append({"id":actor.id,"class_id":classes[side],"side":side});break
	if selected.size()!=2:return false
	return await run(test,game,selected,folder,[1])

static func run(test:Variant,game:Node,mass_initial:Array,folder:String,modes:Array=[1,2,5])->bool:
	var configurations:Array=[
		[["berserker"],["warrior"]],
		[["archer","mage"],["assassin","warrior"]],
		[["berserker","archer","warrior","mage","assassin"],["assassin","warrior","mage","archer","berserker"]]
	]
	var all_ok:bool=true
	for cfg in configurations:
		var n:int=cfg[0].size()
		if not n in modes:continue
		var left:Array=roster(game,mass_initial,0,cfg[0]);var right:Array=roster(game,mass_initial,1,cfg[1])
		if left.size()!=n or right.size()!=n:
			print("BETA6_SMALL_RENDERER mode=",n," roster_missing=true")
			all_ok=false;continue
		var rng:=RandomNumberGenerator.new();rng.seed=612260+n
		var battle:Dictionary=Combat.fight(left[0],right[0],rng,true) if n==1 else Combat.team_fight(left,right,rng,true)
		var recorded:Array=battle.get("events",[])
		if not battle.get("ok",false) or battle.get("initial_units",[]).size()!=2*n or recorded.is_empty():
			all_ok=false;continue
		var digest:String=Worker.digest(battle)
		var screen:=CanvasLayer.new();screen.layer=110;test.root.add_child(screen)
		var backdrop:=ColorRect.new();backdrop.color=Color("111820");backdrop.size=Vector2(1920,1080);screen.add_child(backdrop)
		var view:=BattleView.new();view.position=Vector2(96,100);view.size=Vector2(1728,856);screen.add_child(view)
		view.set_speed(.50);view.play(battle)
		var seen:Dictionary={};var class_seen:Dictionary={};var native:bool=false
		var floor:float=0.0;var motion:float=0.0;var live_label:bool=false;var raw_ok:bool=true;var recovery:bool=false
		var linked_error:float=INF;var rendered_motion:float=0.0
		var deadline:int=Time.get_ticks_msec()+20000
		while Time.get_ticks_msec()<deadline:
			await test.process_frame
			var field:TeamBattleView=view.team_view as TeamBattleView
			if not is_instance_valid(field):continue
			if field.complete:break
			for id in field.bodies:
				var body:Node2D=field.bodies[id];var sp:Sprite2D=body.get_node("BaseSprite")
				floor=maxf(floor,Grounded.planted_error(sp))
				var idx:int=int(body.get_meta("motion_event",-1));var phase:String=str(body.get_meta("motion_phase",""))
				if idx<0:continue
				if idx>=recorded.size() or int(recorded[idx].actor)!=int(id) or not Presentation.DIRECT.has(recorded[idx].get("skill")):raw_ok=false;continue
				if phase=="contact" and idx>=field._preview_meter.consumed:raw_ok=false
				if not seen.has(idx):seen[idx]=[]
				if not seen[idx].has(phase):seen[idx].append(phase)
				var cls:String=str(field.rows[id].get("class_id",""))
				var distance:float=body.position.distance_to(field.positions[id]);motion=maxf(motion,distance)
				if phase in ["strike","release"]:
					class_seen[cls]=true
					if not native and distance>(20.0 if n==1 else 8.0):
						await RenderingServer.frame_post_draw
						if not field.complete:
							var actual_error:float=field.small_plate_render_error(int(id))
							var actual_travel:float=body.position.distance_to(field.positions[id])
							if actual_error<=.05 and actual_travel>8.0:
								linked_error=actual_error;rendered_motion=actual_travel
								native=test._snapshot(folder.path_join("beta6-renderer-%dx%d.png"%[n,n]))
				if phase=="recovery" and seen[idx].has("anticipation") and seen[idx].has("strike"):recovery=true
				if distance>4.0:
					var anchor:Vector2=field.small_nameplate_anchor(int(id))
					var point:Vector2=body.position-Vector2(0,float(field.sizes[id])*.42)
					if absf(anchor.x-body.position.x)<=.01 and field._unit_at(point)==id:live_label=true
			if native and recovery and live_label and (class_seen.has("berserker") if n==1 else (class_seen.has("mage") or class_seen.has("archer")) if n==2 else class_seen.size()>=2):break
		view.skip()
		var ok:bool=native and recovery and live_label and linked_error<=.05 and rendered_motion>8.0 and floor<=.05 and raw_ok and Worker.digest(battle)==digest
		ok=ok and (class_seen.has("berserker") if n==1 else (class_seen.has("mage") or class_seen.has("archer")) if n==2 else class_seen.size()>=2)
		print("BETA6_SMALL_RENDERER mode=",n,"x",n," passed=",ok," actual_events=",recorded.size()," phase_events=",seen.size()," class_samples=",class_seen.keys()," max_motion=",motion," floor_error=",floor," live_name_and_hit=",live_label," recovered=",recovery," drawn_link_error=",linked_error," rendered_motion=",rendered_motion," renderer_only=true")
		all_ok=all_ok and ok
		screen.queue_free();await test.process_frame
	return all_ok
