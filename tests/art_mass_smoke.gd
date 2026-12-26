extends SceneTree
const View=preload("res://scripts/battle_view.gd")
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Art=preload("res://scripts/art.gd")
var done:bool=false
func _initialize()->void:_run.call_deferred()
func _team(side:int,n:int,rng:RandomNumberGenerator)->Array:
	var a:Array=[]
	for i in n:
		var unit:Dictionary=Economy.init_player({"id":"unit_%d_%d"%[side,i],"nick":"Боец %d %d"%[side,i],"class_id":["warrior","assassin","mage"][i%3],"level":30,"avatar":i%4},"f2p",rng)
		for slot in Economy.SLOTS:unit.equipment[slot]=Economy.generate_item(30,[0,30,55,15,0,0],rng,"QA",slot,unit.class_id)
		a.append(unit)
	return a
func _run()->void:
	for key in ["hero_warrior","hero_assassin","hero_mage","enemy_goblin","enemy_undead","enemy_golem","enemy_fire","enemy_dragon","enemy_beast"]:
		var t:Texture2D=Art._asset(key)
		assert(t!=null,key)
		assert(t.get_image().get_used_rect().has_area())
	print("ART PRODUCTION PNG PASS: 3 heroes + 6 creature families")
	var v=View.new()
	v.size=Vector2(960,476)
	root.add_child(v)
	v.set_speed(8)
	v.finished.connect(func():done=true)
	var rng:=RandomNumberGenerator.new()
	rng.seed=121
	var l:Array=_team(0,30,rng)
	var r:Array=_team(1,30,rng)
	var result:Dictionary=Combat.team_fight(l,r,rng,true)
	assert(result.mass_mode and result.initial_units.size()==60)
	v.play(result)
	var team=v.team_view
	assert(team.mass_mode and team.rows.size()==60 and team.bodies.size()==60)
	var positions:Dictionary={}
	for id in team.positions:
		assert(not positions.has(team.positions[id]))
		positions[team.positions[id]]=true
	for t in range(500):
		if done:break
		if team.event_ndx>0 and team.running:
			assert(team.rows[0].nick==result.initial_units[0].nick)
			assert(team.rows[0].class_id==result.initial_units[0].class_id)
		await create_timer(.10).timeout
	assert(done)
	assert(team.event_ndx==result.events.size())
	for row in result.units:
		var id:int=int(row.index)
		assert(team.rows[id].hp==row.hp and team.rows[id].shield==row.shield and team.rows[id].nick==row.nick)
	print("MASS 30v30 FULL REPLAY PASS: ",result.events.size(), " real events, 60 distinct actual actors, exact final HP and preserved metadata")
	done=false
	# Tactical AI can legitimately kill an arbitrarily selected late unit
	# before its own turn. Find the first real left-side pending actor using
	# a cloned test RNG, then replay that exact start with only that actor
	# controlled. No production rule, RNG or fighter stat is changed.
	var original_rng_state:int=rng.state
	var fixture_rng=RandomNumberGenerator.new()
	fixture_rng.seed=rng.seed
	fixture_rng.state=original_rng_state
	var left_ids:Array=l.map(func(actor):return str(actor["id"]))
	var preview:Dictionary=Combat.begin_battle(l,r,fixture_rng,left_ids,true)
	var preview_snapshot:Dictionary=Combat.battle_snapshot(preview)
	assert(preview_snapshot.waiting)
	var actor_id:String=str(preview_snapshot.choice.actor_id)
	assert(actor_id in left_ids and rng.state==original_rng_state)
	var s:Dictionary=Combat.begin_battle(l,r,rng,[actor_id],true)
	var snap:Dictionary=Combat.battle_snapshot(s)
	assert(snap.waiting and str(snap.choice.actor_id)==actor_id)
	v.show_snapshot(snap)
	team=v.team_view
	assert(team.mass_mode and team.bodies.size()==60)
	var target:int=int(snap.choice.targets[0].index)
	v.set_target(target)
	assert(team.target_index==target)
	team.set_zoom(1.5,team.positions[target]);assert(team.zoom_level==1.5)
	team.set_zoom(1.0);assert(team.zoom_level==1.0)
	print("MASS MANUAL 60-UNIT VISUAL PASS: real targets, zoom, exact rows")
	v.queue_free()
	await process_frame
	quit(0)
