extends SceneTree
const View=preload("res://scripts/battle_view.gd")
const Combat=preload("res://scripts/combat.gd")
var done:bool=false
func _initialize()->void:_run.call_deferred()
func _actor(id:int,side:int,lvl:int=5)->Dictionary:
	return {"id":"%d_%d"%[side,id],"nick":"%s%d"%["Союзник" if side==0 else "Соперник",id+1],"class_id":["warrior","assassin","mage"][id%3],"level":lvl,"avatar":id%4,"equipment":{}}
func _team(n:int,side:int,lvl:int=5)->Array:
	var a:Array=[]
	for i in n:a.append(_actor(i,side,lvl))
	return a
func _assert_rows(view:Control,final:Array)->void:
	var team=view.team_view
	assert(is_instance_valid(team))
	assert(team.rows.size()==final.size())
	for row in final:
		assert(int(team.rows[int(row.index)].hp)==int(row.hp))
		assert(int(team.rows[int(row.index)].shield)==int(row.shield))
func _run()->void:
	var v=View.new()
	v.size=Vector2(960,476)
	root.add_child(v)
	v.set_speed(8)
	v.finished.connect(func():done=true)
	var rng:=RandomNumberGenerator.new()
	rng.seed=121
	var l:Array=_team(3,0)
	var r:Array=_team(3,1)
	var ctx:Dictionary=Combat.begin_battle(l,r,rng,[],true)
	var result:Dictionary=Combat.battle_result(ctx)
	assert(result.team_mode and result.events.size()>0)
	v.play(result)
	for t in range(220):
		if done:break
		await create_timer(.10).timeout
	assert(done)
	_assert_rows(v,result.units)
	print("TEAM 3v3 FULL REPLAY PASS: ",result.events.size()," events, units ",result.units.size())
	done=false
	l=_team(5,0)
	r=_team(5,1)
	ctx=Combat.begin_battle(l,r,rng,[],true)
	result=Combat.battle_result(ctx)
	v.play(result)
	await process_frame
	v.skip()
	assert(done)
	_assert_rows(v,result.units)
	print("TEAM 5v5 SKIP PASS: ",result.events.size()," events, units ",result.units.size())
	done=false
	l=_team(3,0)
	var enemy:Dictionary=Combat.enemy(0,0)
	enemy.id="qa_goblin"
	r=[enemy]
	ctx=Combat.begin_battle(l,r,rng,[l[0].id],true)
	var snap:Dictionary=Combat.battle_snapshot(ctx)
	assert(snap.waiting)
	v.show_snapshot(snap)
	_assert_rows(v,snap.units)
	assert(v.team_view._valid_targets.size()>0)
	var target:int=int(snap.choice.targets[0].index)
	v.set_target(target)
	assert(v.team_view.target_index==target)
	print("MANUAL LIVE SNAPSHOT PASS: ",snap.units.size()," units, selected global index ",target)
	v.queue_free()
	await process_frame
	quit(0)
