extends SceneTree
const Combat=preload("res://scripts/combat.gd")
const Guild=preload("res://scripts/guilds.gd")
const Economy=preload("res://scripts/economy.gd")
func _actor(id:String,cls:String,level:int,rng:RandomNumberGenerator,weights:Array)->Dictionary:
	var a:Dictionary={"id":id,"nick":id,"class_id":cls,"level":level,"equipment":{}}
	for slot in Economy.SLOTS:
		a["equipment"][slot]=Economy.generate_item(level,weights,rng,"QA",slot,cls)
	return a
func _init()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=341965
	for cfg in Guild.raid_catalog():
		var level:int=int(cfg["min_level"])
		var n:int=100
		for size in [cfg["min_members"],cfg["max_members"]]:
			var wins:int=0
			var alive_total:int=0
			var avg_damage:float=0.0
			for i in range(n):
				var team:Array=[]
				for j in range(size):
					var cls:String=["warrior","assassin","mage"][(j+i)%3]
					team.append(_actor("m%d"%j,cls,level,rng,[45,40,15,0,0,0]))
				var result:Dictionary=Combat.raid_fight(team,Combat.raid_boss(cfg),rng,false)
				if result["won"]:wins+=1
				alive_total+=int(result["left_remaining"])
				avg_damage+=1.0-float(result["boss_hp"])/maxf(1.0,float(result["boss_max_hp"]))
			print("RAID ",cfg["id"]," minLv",level," team",size," common/uncommon/rare: ",wins,"/",n," avg alive=",float(alive_total)/n," boss_damage_frac=",avg_damage/n)
	quit()
