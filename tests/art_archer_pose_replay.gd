extends SceneTree
## Actual owner-authored Archer elite and Combat event replay; fixture earns
## exact tier via legitimate generated/equipped items, never a visual override.
const Art=preload("res://scripts/art.gd")
const Economy=preload("res://scripts/economy.gd")
const Combat=preload("res://scripts/combat.gd")
const View=preload("res://scripts/battle_view.gd")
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
		view.play(team);var tv=view.team_view
		if is_instance_valid(tv._t):tv._t.kill()
		tv.event_ndx=first;tv._step()
		var sp:Sprite2D=tv.bodies[0].get_node("BaseSprite");var size:int=roundi(float(tv.sizes[0])*2)
		check(_hash(sp.texture)==_hash(Art.sprite_pose(tv.rows[0],"attack",size,0)),"team exact archer attack pose")
		check(tv.bodies[0].position==tv.positions[0],"team ranged remains in formation")
		check(tv._effects.any(func(n):return is_instance_valid(n) and str(n.name).begins_with("RealArcherProjectile")),"team real arrow VFX")
		view.skip();check(_hash(sp.texture)==_hash(Art.base_sprite(tv.rows[0],size,0)),"team idle restore")
	for i in range(4,29):left.append(game.make_actor("L%d"%i,"warrior",0,"f2p","l%d"%i))
	for i in range(5,30):right.append(game.make_actor("R%d"%i,"warrior",0,"f2p","r%d"%i))
	var mass:=Combat.team_fight(left,right,rng,true);first=_first_attack(mass,0)
	check(mass.get("mass_mode",false) and mass["initial_units"].size()==60 and first>=0,"real mass with actual Archer event")
	if first>=0:
		view.play(mass);var tv=view.team_view
		if is_instance_valid(tv._t):tv._t.kill()
		# Replay exactly one selected actual event through normal mass motion.
		tv._mass_actor_motion(mass["events"][first]);var sp:Sprite2D=tv.bodies[0].get_node("BaseSprite");var size:int=roundi(float(tv.sizes[0])*2)
		check(_hash(sp.texture)==_hash(Art.sprite_pose(tv.rows[0],"attack",size,0)),"mass exact Archer draw pose")
		check(tv.bodies[0].position==tv.positions[0],"mass remains in actual formation")
		check(tv._effects.any(func(n):return is_instance_valid(n) and str(n.name).begins_with("RealArcherProjectile")),"mass arrow is an actual recorded attack VFX")
		view.skip();check(_hash(sp.texture)==_hash(Art.base_sprite(tv.rows[0],size,0)),"mass idle restore")
	view.queue_free();print("ARCHER POSE REPLAY QA checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
