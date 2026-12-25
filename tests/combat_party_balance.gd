extends SceneTree
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
var failures:int=0
func _check(value:bool,message:String)->void:
	if not value:failures+=1;push_error(message)
func _actor(id:String,cls:String,level:int,rng:RandomNumberGenerator,weights:Array)->Dictionary:
	var a:Dictionary={"id":id,"nick":id,"class_id":cls,"level":level,"equipment":{}}
	for slot in Economy.SLOTS:
		a["equipment"][slot]=Economy.generate_item(level,weights,rng,"party QA",slot,cls)
	return a
func _init()->void:
	var rng:=RandomNumberGenerator.new();rng.seed=26177
	for difficulty in ["normal","elite","heroic"]:
		var modes_weights:Array=[45,40,15,0,0,0] if difficulty=="normal" else ([0,25,55,18,2,0] if difficulty=="elite" else [0,5,50,37,8,0])
		for dungeon in range(5):
			var cfg:Dictionary=Combat.stage_info(dungeon,4,difficulty)
			var level:int=int(cfg["min_level"])
			var roster: Array=Combat.party_encounter(dungeon,4,difficulty)
			_check(roster.size()==3,"actual fixed boss plus two guards")
			var totals:Dictionary={}
			for size in [2,3,5]:
				var wins:int=0;var survived:int=0;var dmg:float=0.0
				for i in range(40):
					var team:Array=[]
					for j in range(size):team.append(_actor("m%d"%j,["warrior","assassin","mage"][(j+i)%3],level,rng,modes_weights))
					var result:Dictionary=Combat.team_fight(team,roster,rng,false)
					_check(result["ok"] and result["left_size"]==size and result["right_size"]==3 and result["formation_enabled"],"actual multi-unit party boss")
					wins+=int(result["won"]);survived+=int(result["left_remaining"])
					dmg+=1.0-float(result["b_hp"])/maxf(1.0,float(result["b_max_hp"]))
				totals[str(size)]={"wins":wins,"avg_survived":snappedf(float(survived)/40.0,0.01),"damage":snappedf(dmg/40.0,0.01)}
			print("PARTY ",difficulty," dungeon ",dungeon," minLv",level," 2/3/5: ",totals)
			_check(int(totals["5"]["wins"])>=int(totals["2"]["wins"]),"larger actual party can help")
	print("PARTY BOSS BALANCE failures=",failures)
	quit(0 if failures==0 else 1)
