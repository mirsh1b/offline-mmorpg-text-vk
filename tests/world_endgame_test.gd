extends SceneTree

const GameScript=preload("res://scripts/game.gd")
const World=preload("res://scripts/world.gd")
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
func _initialize()->void:
	var game=GameScript.new()
	game.save_enabled=false
	game.create_character("EndgameTester",0,"warrior","Рубеж","f2p",5193781)
	var actor:Dictionary={}
	for a in game.npcs:
		if str(a["mode"])=="f2p" and str(a["archetype"])=="Оптимизатор" and str(a["class_id"])=="warrior":actor=a;break
	if actor.is_empty():print("FAIL no optimizer");quit(1);return
	var elite_at=-1
	var heroic_at=-1
	var heroic_complete_at=-1
	var cap_modes:Dictionary={}
	var full=OS.get_cmdline_user_args().has("full")
	var actions=0
	# The real NPC starts at level 1. Only actual game combats/rewards, shared
	# equipment purchases/upgrades, and stamina recovery are used in this fixture.
	for i in range(1600):
		game.time_min+=7.0
		if i%7==0:World._try_maintenance(game,actor)
		World._farm(game,actor)
		actions+=1
		if int(actor["level"])>=Economy.MAX_LEVEL:
			var activity=str(actor.get("activity",""))
			cap_modes[activity]=int(cap_modes.get(activity,0))+1
		if elite_at<0 and int(actor.get("metrics",{}).get("elite_wins",0))>0:
			elite_at=i
			print("NPC_ELITE i=",i," level=",actor["level"]," modes=",Combat.available_difficulties(actor)," progress=",actor["progress"])
		if heroic_at<0 and int(actor.get("metrics",{}).get("heroic_wins",0))>0:
			heroic_at=i
			print("NPC_HEROIC i=",i," level=",actor["level"]," modes=",Combat.available_difficulties(actor)," progress=",actor["progress"])
			if not full:break
		if full and heroic_complete_at<0 and World._dungeons_complete(actor,"heroic"):
			heroic_complete_at=i
			print("NPC_HEROIC_COMPLETE i=",i," level=",actor["level"]," progress=",actor["progress"])
		if full and heroic_complete_at>=0 and i>=heroic_complete_at+100:break
	var ok=elite_at>=0 and heroic_at>=0 and int(actor["donated"])==0 and (not full or heroic_complete_at>=0)
	print("NPC_ENDGAME ","PASS" if ok else "FAIL"," nick=",actor["nick"]," actions=",actions," lv=",actor["level"]," gold=",actor["gold"]," power=",Combat.power(actor)," progress=",actor["progress"]," metrics=",actor["metrics"]," cap_mode_choices=",cap_modes," sets=",Economy.set_bonuses(actor))
	game.free()
	quit(0 if ok else 1)
