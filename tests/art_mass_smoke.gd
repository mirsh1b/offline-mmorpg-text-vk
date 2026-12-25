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
	var s:Dictionary=Combat.begin_battle(l,r,rng,[l[0].id],true)
	var snap:Dictionary=Combat.battle_snapshot(s)
	assert(snap.waiting)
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
