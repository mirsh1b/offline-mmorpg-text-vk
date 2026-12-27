extends SceneTree
## Actual owner-authored Archer elite and Combat event replay; fixture earns
## exact tier via legitimate generated/equipped items, never a visual override.
const Art=preload("res://scripts/art.gd")
const Economy=preload("res://scripts/economy.gd")
const Combat=preload("res://scripts/combat.gd")
const View=preload("res://scripts/battle_view.gd")
const Presentation=preload("res://scripts/ability_event_presentation.gd")
const TeamArcher=preload("res://scripts/team_archer_release.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
var checks:=0
var failures:=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func _first_attack(result:Dictionary,index:int)->int:
	for i in result.get("events",[]).size():
		var ev:Dictionary=result["events"][i]
		if int(ev.get("actor",-1))==index and str(ev.get("kind","")) in ["attack","miss"]:return i
	return -1
func _hash(t:Texture2D)->int:
	return hash(t.get_image().get_data()) if t!=null and t.get_image()!=null else -1
# This same existing art fixture now observes the actual replay draw/release.
# No fabricated event, target selection, forced release, or extra suite.
func _verify_team_release(tv:TeamBattleView,raw:Dictionary,first:int,label:String)->void:
	var pre:Dictionary=Presentation.initial_rows(raw)
	for i in range(first):Presentation.observe(pre,raw.events[i])
	var ev:Dictionary=raw.events[first]
	var cue:Dictionary=Presentation.describe(ev,pre[ev.actor],pre[ev.target])
	check(TeamArcher.named(cue,pre[ev.actor]),label+" exact actual named Archer event")
	if not TeamArcher.named(cue,pre[ev.actor]):return
	var sp:Sprite2D=tv.bodies[0].get_node("BaseSprite");var size:int=roundi(float(tv.sizes[0])*2)
	var drawn:Texture2D=Art.sprite_pose(tv.rows[0],"attack",size,0)
	var idle:Texture2D=Art.base_sprite(tv.rows[0],size,0)
	var seen_draw:bool=false;var draw_without_shaft:bool=true;var seen_release:bool=false
	var deadline:int=Time.get_ticks_msec()+12000
	while tv.running and Time.get_ticks_msec()<deadline:
		await process_frame
		var shot:Dictionary=tv._archer_shots.get(0,{})
		# All other actors in this actual fixture are warriors: any live
		# arrow is the Archer's shaft, including an erroneous duplicate.
		var live:Array=tv._effects.filter(func(n):return is_instance_valid(n) and not n.is_queued_for_deletion() and str(n.name).begins_with("RealArcherProjectile"))
		if not shot.is_empty() and int(shot.event)==first and sp.texture==drawn:
			seen_draw=true
			if not live.is_empty():draw_without_shaft=false
		if not live.is_empty() and live[0].get_meta("team_archer_event",-1)==first:
			seen_release=true
			check(live.size()==1 and live[0].visible,label+" exactly one visible released shaft")
			check(sp.texture==idle and bool(live[0].get_meta("team_archer_release_idle",false)) and Grounded.planted_error(sp)<=.05,label+" approved shaft-free idle replanted before real arrow")
			check(int(live[0].get_meta("team_archer_actor",-1))==int(ev.actor) and int(live[0].get_meta("team_archer_target",-1))==int(ev.target) and float(live[0].get_meta("team_archer_origin_alpha",0))>=.44,label+" exact actual raw actor/target and opaque draw-mask source")
			var is_miss:bool=str(ev.kind)=="miss";var alpha:float=float(live[0].get_meta("team_archer_target_alpha",-1))
			check(bool(live[0].get_meta("team_archer_miss",false))==is_miss and (alpha>=0.0 and alpha<.01 if is_miss else alpha>=.44),label+" actual miss/contact endpoint classification")
			break
	check(seen_draw and draw_without_shaft,label+" actual drawn pose without an airborne duplicate")
	check(seen_release,label+" actual recorded arrow release observed")
	check(tv.bodies[0].position==tv.positions[0],label+" ranged actor remains on real formation floor")

func _run()->void:
	var game:Node=root.get_node("Game");game.set_process(false);game.save_enabled=false
	var archer:Dictionary=game.make_actor("QA Archer","archer",0,"f2p","archer_q")
	archer["level"]=75 # Explicit legal elite-art gear fixture; no claimed gameplay achievement.
	var rng:=RandomNumberGenerator.new();rng.seed=59179
	for slot in ["weapon","helmet","chest","boots"]:
		var item:=Economy.generate_item(75,[0,0,0,100,0,0],rng,"QA exact elite gear",slot,"archer")
		check(Economy.assign_reward_item(archer,item,"qa-owner-art:"+slot).get("ok",false) and Economy.equip(archer,str(item["id"])).get("ok",false),"actual generated/equipped Archer item "+slot)
	check(Economy.gear_visual_tier(archer)==2 and archer["equipment"]["weapon"].get("weapon_type","")=="bow","legitimate equipped elite Archer exact tier2")
	check(Art.has_pose(archer,"idle",0) and Art.has_pose(archer,"attack",0),"actual user-provided exact idle+attack")
	var idle:=Art.base_sprite(archer,290,0);var attack:=Art.sprite_pose(archer,"attack",290,0);var mask:=Art.weapon_mask(archer,290,0,"attack")
	check(idle.get_height()==attack.get_height() and _hash(idle)!=_hash(attack) and mask!=null and mask.get_size()==attack.get_size(),"same physical height, actual distinct pose, exact mask")
	var foe:Dictionary=Combat.enemy(0,1)
	var duel:=Combat.fight(archer,foe,rng,true);var first:=_first_attack(duel,0)
	check(first>=0,"actual Archer attack event from shared Combat")
	var view:=View.new();root.add_child(view);await process_frame;view.play(duel)
	if first>=0:
		if is_instance_valid(view.event_tween):view.event_tween.kill()
		view.index=first;view._step()
		var sp:Sprite2D=view.group_sprites[0][0];var size:int=int(sp.get_meta("pose_size",290))
		check(_hash(sp.texture)==_hash(Art.sprite_pose(duel["a"],"attack",size,0)),"actual duel swaps to Archer attack")
		await process_frame;await process_frame
		check(view.fighters[0].position==Vector2(305,358),"ranged actor stays in original row, no melee dash")
		check(view._impact_nodes.any(func(n):return is_instance_valid(n) and str(n.name).begins_with("RealArcherProjectile")),"actual arrow VFX not mage orb")
		view.skip();check(_hash(sp.texture)==_hash(Art.base_sprite(duel["a"],size,0)),"skip restores exact idle")
	var left:Array=[archer];var right:Array=[]
	for i in range(4):left.append(game.make_actor("L%d"%i,"warrior",0,"f2p","l%d"%i))
	for i in range(5):right.append(game.make_actor("R%d"%i,"warrior",0,"f2p","r%d"%i))
	var team:=Combat.team_fight(left,right,rng,true);first=_first_attack(team,0)
	check(first>=0,"actual 5v5 ranged action")
	if first>=0:
		view.play(team);var tv:TeamBattleView=view.team_view as TeamBattleView
		await _verify_team_release(tv,team,first,"team")
		var sp:Sprite2D=tv.bodies[0].get_node("BaseSprite");var size:int=roundi(float(tv.sizes[0])*2)
		view.skip();check(_hash(sp.texture)==_hash(Art.base_sprite(tv.rows[0],size,0)),"team idle restore")
		check(tv._archer_shots.is_empty(),"team skip clears exact release state")
	for i in range(4,29):left.append(game.make_actor("L%d"%i,"warrior",0,"f2p","l%d"%i))
	for i in range(5,30):right.append(game.make_actor("R%d"%i,"warrior",0,"f2p","r%d"%i))
	var mass:=Combat.team_fight(left,right,rng,true);first=_first_attack(mass,0)
	check(mass.get("mass_mode",false) and mass["initial_units"].size()==60 and first>=0,"real mass with actual Archer event")
	if first>=0:
		view.play(mass);var tv:TeamBattleView=view.team_view as TeamBattleView
		# Observe the real committed batch instead of manually calling motion
		# with an unbound raw event (no already-unpublished suffix).
		await _verify_team_release(tv,mass,first,"mass")
		var sp:Sprite2D=tv.bodies[0].get_node("BaseSprite");var size:int=roundi(float(tv.sizes[0])*2)
		view.skip();check(_hash(sp.texture)==_hash(Art.base_sprite(tv.rows[0],size,0)),"mass idle restore")
		check(tv._archer_shots.is_empty(),"mass skip clears exact release state")
	view.queue_free();print("ARCHER POSE REPLAY QA checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
