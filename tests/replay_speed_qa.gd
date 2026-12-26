extends SceneTree
## Actual completed Combat result playback at each speed, plus real canonical
## saved dungeon and active UI input. No gameplay stubs or wall-clock overrides.
const Combat=preload("res://scripts/combat.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Speeds=[1,2,4,8,16]

class DuelProbe extends BattleView:
	var seen:Array=[]
	func _impact(ev:Dictionary)->void:
		seen.append(ev.duplicate(true))
		super._impact(ev)

class TeamProbe extends TeamBattleView:
	var seen:Array=[]
	var final_snapshots:int=0
	func _update_rows(snap:Array,instant:bool=false)->void:
		if instant:final_snapshots+=1
		else:seen.append(snap.duplicate(true))
		super._update_rows(snap,instant)

var checks:int=0
var failures:int=0
var clicks:int=0
var game:Node
var ui:Control
var durable:Array=[]
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String,detail:Variant="")->bool:
	checks+=1
	if not ok:
		failures+=1
		push_error("FAIL %s | %s"%[msg,detail])
	return ok
func frames(count:int=3)->void:
	for i in count:await process_frame
func button(n:Node,title:String)->Button:
	if n is Button and n.text==title and n.is_visible_in_tree():return n
	for c in n.get_children():
		var found:Button=button(c,title)
		if found!=null:return found
	return null
func click(b:Button,label:String)->bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"actual enabled control "+label):return false
	var count:=[0]
	b.pressed.connect(func():count[0]+=1,CONNECT_ONE_SHOT)
	var pos:Vector2=b.get_global_rect().get_center()
	var movement:=InputEventMouseMotion.new()
	movement.position=pos;movement.global_position=pos
	root.push_input(movement,true)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new()
		ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=pos;ev.global_position=pos
		root.push_input(ev,true)
		await process_frame
	if count[0]==1:clicks+=1
	return check(count[0]==1,"one real GUI input "+label,count[0])
func economy_digest()->String:
	return Worker.digest({"player":game.player,"activity":game.activity_data,"time":game.time_min,"scale":game.time_scale,"rng":game.rng.state,"last_battle":game.last_battle,"farm":game.farm_enabled})
func check_duel(v:DuelProbe,result:Dictionary,full:bool)->void:
	check(v.completed and not v.running,"duel completed")
	check(v.stage.hp==[result["a_hp"],result["b_hp"]] and v.stage.shown_hp==[float(result["a_hp"]),float(result["b_hp"])],"exact duel final numeric HP")
	check(v.stage.shields==[result["a_shield"],result["b_shield"]],"exact duel final shields")
	check(v.stage.round_n==result["rounds"] and v.stage.winner==result["winner"],"exact duel final round and winner")
	check(v.stage.log_text.contains(str(result["a_damage"])+" урона"),"exact duel summary damage")
	if full:
		check(v.index==result["events"].size(),"all duel events consumed")
		check(v.seen==result["events"],"every duel impact is same recorded event in order")
func check_team(v:TeamProbe,result:Dictionary,full:bool)->void:
	check(v.complete and not v.running,"team completed")
	check(v.rows.size()==result["units"].size(),"all actor identities retained")
	for u in result["units"]:
		var i:int=int(u["index"])
		check(v.rows[i]==u and v.shown_hp[i]==float(u["hp"]),"exact final actor HP/status/report "+str(u["id"]))
	check(v.round_n==result["rounds"] and v.final_snapshots==1,"one canonical final team snapshot")
	check(v.narration=="Ходов: %d · нанесено %d · выживших: %d"%[result["rounds"],result["a_damage"],result["left_remaining"]],"exact team summary metrics")
	if full:
		check(v.event_ndx==result["events"].size(),"all team events consumed")
		var expected:Array=[]
		for ev in result["events"]:expected.append(ev.get("units",[]))
		check(v.seen==expected,"every compact team snapshot consumed in recorded order",[v.seen.size(),expected.size()])
func replay(result:Dictionary,rate:int,group:bool,skip:bool=false)->int:
	var view:Control=TeamProbe.new() if group else DuelProbe.new()
	root.add_child(view);view.size=Vector2(1200,680)
	view.set_speed(float(rate))
	var finishes:=[0]
	view.finished.connect(func():finishes[0]+=1)
	var pristine:String=Worker.digest(result)
	view.play(result)
	var started:int=Time.get_ticks_msec()
	check(view.speed_multiplier==float(rate),"actual renderer speed x%d"%rate)
	if group:check(view.mass_mode==result["mass_mode"],"actual team/mass rendering mode")
	var previous:int=0
	while finishes[0]==0 and Time.get_ticks_msec()-started<35000:
		await process_frame
		var current:int=view.event_ndx if group else view.index
		if current<previous:check(false,"replay cursor monotone")
		previous=current
		if skip and current>0:
			check(current<result["events"].size(),"skip during genuine unfinished playback")
			view.skip();break
	var elapsed:int=Time.get_ticks_msec()-started
	check(finishes[0]==1,"finished exactly once",finishes[0])
	if finishes[0]==1:
		if group:check_team(view,result,not skip)
		else:check_duel(view,result,not skip)
		view.skip();await frames()
		check(finishes[0]==1,"repeated skip cannot finish twice")
	check(Worker.digest(result)==pristine,"recorded events, scoreboards and reward immutable")
	view.queue_free();await frames(3)
	return elapsed
func rate_series(result:Dictionary,group:bool,name:String)->void:
	check(result.get("ok",false) and result.get("events",[]).size()>1,"real Combat result "+name)
	var times:Dictionary={}
	for rate in [1,4,8,16]:
		times[rate]=await replay(result,rate,group)
	print("REPLAY_RATE ",name," events=",result["events"].size()," wall_ms=",times)
	check(times[4]<times[1] and times[8]<times[4] and times[16]<times[8],"×16 progresses faster than ×8/×4/×1 "+name,times)
	await replay(result,16,group,true)
func group_result(count:int)->Dictionary:
	# Explicit QA starting-health fixture: all real Combat identities stay in
	# the 5v5/30v30 result; short battles bound test wall-clock cost.
	# No character, reward, roster or production save is altered here.
	var lhs:Array=[];var rhs:Array=[];var hp:Array=[]
	for i in count:
		var a:Dictionary=game.npcs[i].duplicate(true)
		var b:Dictionary=game.npcs[count+i].duplicate(true)
		a["level"]=15;b["level"]=1
		lhs.append(a);rhs.append(b);hp.append(-1)
	for i in count:hp.append(1)
	var rng:=RandomNumberGenerator.new();rng.seed=591790+count
	return Combat.battle_result(Combat.begin_battle(lhs,rhs,rng,[],true,"normal",hp))
func ui_sizes(result:Dictionary,before:String)->void:
	for size in [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(2560,1440)]:
		root.size=size;await frames(4)
		ui.battle_speed=1
		ui._on_battle(result);await frames(3)
		check(root.size==size,"actual physical window resolution",root.size)
		var skip:Button=button(ui.center,"Пропустить")
		var prev:Rect2=Rect2()
		for rate in Speeds:
			var b:Button=button(ui.center,"×%d"%rate)
			if not check(is_instance_valid(b),"actual replay multiplier button x%d"%rate):continue
			var rect:Rect2=b.get_global_rect()
			var clip:Rect2=ui.center_scroll.get_global_rect()
			check(clip.encloses(rect),"button fully inside actual visible battle viewport",[size,rect,clip])
			check(prev.size==Vector2.ZERO or rect.position.x>=prev.end.x-0.1,"speed controls don't overlap")
			prev=rect
			await click(b,"%s ×%d"%[size,rate])
			check(ui.battle_speed==rate and ui.active_battle.speed_multiplier==float(rate),"UI speed applied to actual renderer")
			for other in Speeds:
				var choice:Button=button(ui.center,"×%d"%other)
				check(choice!=null and choice.button_pressed==(other==rate),"exclusive selected replay speed")
			check(economy_digest()==before,"selected playback rate does not change canonical state/time/reward")
		check(is_instance_valid(skip) and skip.get_global_rect().position.x>=prev.end.x,"skip remains separate from speed controls")
		if is_instance_valid(skip) and not skip.disabled:await click(skip,"%s skip"%size)
		await frames()
		check(ui.center.get_node_or_null("ResultPanel")!=null and ui.battle_result.get("ui_replay_complete",false),"actual settled result shown")
		check(economy_digest()==before,"rerender and skip never pay or schedule again")
		print("REPLAY_CONTROLS window=",root.size," logical=",ui.size," last_speed=",ui.battle_speed)
func _run()->void:
	Engine.max_fps=120
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false
	game.save_path="user://replay_speed_02_%d.save"%OS.get_process_id()
	game.activity_worker_count=1
	if not check(game.player.is_empty(),"isolated fresh Game world"):quit(2);return
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames()
	if not check(game.activity_scheduler_enabled(),"production canonical timing on"):quit(3);return
	if not check(game.create_character("Повтор QA",0,"warrior","QA replay","f2p",5193781).get("ok",false),"actual Game character/world"):quit(4);return
	game.set_speed(0);game.save_enabled=true
	if not check(game.save_game(),"real isolated durable initial save"):quit(5);return
	game.activity_completed.connect(func(o):durable.append(o.duplicate(true)))
	var request:Dictionary=game.player_dungeon(0,1,false)
	if not check(request.get("ok",false) and request.get("pending",false),"actual pending dungeon, no result yet"):quit(6);return
	var job:Dictionary=game.activity_status().get("active",{})
	if not check(str(job.get("job_id",""))==str(request.get("job_id","")),"actual canonical dungeon reservation"):quit(7);return
	if not check(game.activity_process_due_until(int(game.activity_status()["now_ms"])).get("ok",false),"actual pure compute at reservation boundary"):quit(8);return
	job=game.activity_status().get("active",{})
	if not check(job.get("status","")=="timed","actual computed battle duration",job):quit(8);return
	var due:int=int(job["due_ms"])
	if not check(game.activity_process_due_until(due).get("ok",false),"actual due canonical completion"):quit(8);return
	await frames()
	var outcome:Array=durable.filter(func(o):return o.get("job_id","")==job["job_id"] and o.get("durable",false))
	if not check(outcome.size()==1 and ui.current_tab=="battle" and game.last_battle.get("events",[]).size()>1,"one actual durable result with recorded events",[outcome.size(),ui.current_tab,game.last_battle.get("events",[]).size()]):quit(9);return
	var result:Dictionary=game.last_battle.duplicate(true)
	var before:String=economy_digest()
	await ui_sizes(result,before)
	ui.queue_free();await frames(3)
	await rate_series(result,false,"canonical dungeon duel")
	await rate_series(group_result(5),true,"actual five-versus-five")
	await rate_series(group_result(30),true,"actual sixty-actor mass replay")
	check(economy_digest()==before,"all completed/skip renderer tests preserve actor, ledger, RNG, clock, reward")
	check(durable.filter(func(o):return o.get("job_id","")==job["job_id"] and o.get("durable",false)).size()==1,"exactly one original durable completion after all replays")
	print("REPLAY_SPEED_QA ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," GUI_clicks=",clicks," display=",DisplayServer.get_name()," canonical_due=",due," durable_count=",outcome.size())
	quit(0 if failures==0 else 1)
