extends SceneTree
# Seeded equal-level/equal-quality balance measurement. All combat goes through
# the actual shared Combat APIs. No hand-picked result or VIP multiplier.
const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
const CLASSES=["warrior","assassin","mage","berserker"]
const BERSERKER="berserker"
var failures:int=0

func _check(condition:bool, message:String)->void:
	if not condition:
		failures+=1
		push_error(message)

func _rng(seed_value:int)->RandomNumberGenerator:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	return rng

func _actor(cls:String,level:int,id:String,rarity:int,seed_value:int)->Dictionary:
	var a:Dictionary={"id":id,"nick":id,"class_id":cls,"level":level,"equipment":{},"vip":0,"budget":0,"donated":0}
	if rarity<0:return a
	var rng:=_rng(seed_value)
	var weights:Array=[0,0,0,0,0,0]
	weights[rarity]=100
	for slot in Economy.SLOTS:
		a["equipment"][slot]=Economy.generate_item(level,weights,rng,"combat bench",slot,cls)
	return a

func _duel(level:int,rarity:int,n:int)->void:
	for foe_cls in CLASSES:
		var won:int=0
		var rng_seed:int=100000+level*100+(rarity+1)*1000
		for i in range(n):
			# Partner assignment is swapped with the same battle seed so that
			# initiative/tie-order and equipment quality aren't biased by side.
			var a:Dictionary=_actor(BERSERKER,level,"a",rarity,rng_seed+i)
			var b:Dictionary=_actor(foe_cls,level,"b",rarity,rng_seed+i)
			var combat_seed:int=rng_seed*10+i
			var x:Dictionary=Combat.fight(a,b,_rng(combat_seed),false)
			var y:Dictionary=Combat.fight(b,a,_rng(combat_seed),false)
			won+=int(x["winner"]==0)+int(y["winner"]==1)
		var percentage:float=100.0*float(won)/(float(n)*2.0)
		print("PvP berserker v ",foe_cls," L",level," rarity=",rarity," ",snappedf(percentage,0.1),"% (",won,"/",n*2,")")
		if foe_cls==BERSERKER:
			_check(absf(percentage-50.0)<8.0,"identical class duel outside broad noise range")
		else:
			_check(percentage>=15.0 and percentage<=85.0,"extreme equal-quality matchup; level=%d rarity=%d foe=%s win=%.1f" % [level,rarity,foe_cls,percentage])

func _team_bench(size:int,n:int)->void:
	var level:int=45
	var rarity:int=2
	var wins:int=0
	var total:int=0
	for i in range(n):
		var left:Array=[]
		var right:Array=[]
		for pos in range(size):
			var seed_value:int=817000+i*size+pos
			left.append(_actor(BERSERKER,level,"a%d"%pos,rarity,seed_value))
			right.append(_actor(CLASSES[pos%3],level,"b%d"%pos,rarity,seed_value))
		var seed_value:int=871900+i
		var forward:Dictionary=Combat.team_fight(left,right,_rng(seed_value),false)
		var reverse:Dictionary=Combat.team_fight(right,left,_rng(seed_value),false)
		wins+=int(forward["winner"]==0)+int(reverse["winner"]==1)
		total+=2
	var percentage:float=100.0*float(wins)/float(total)
	print("TEAM STACK ",size,"v",size," berserker-only vs all 3 old classes ",snappedf(percentage,0.1),"% (",wins,"/",total,")")
	# A mono-class roster may be weak; it must not invalidate mixed teams.
	_check(percentage<=90.0,"berserker stacking overwhelms balanced team")

func _pve(n:int)->void:
	var wins:Dictionary={}
	for cls in CLASSES:
		var first:int=0
		var boss:int=0
		for i in range(n):
			var a:Dictionary=_actor(cls,1,"new_"+cls,-1,i)
			first+=int(Combat.fight(a,Combat.enemy(0,1),_rng(629100+i),false)["won"])
			var b:Dictionary=_actor(cls,18,"boss_"+cls,2,i+80)
			boss+=int(Combat.fight(b,Combat.enemy(3,4),_rng(647100+i),false)["won"])
		wins[cls]=first
		print("PvE ",cls," first ",first,"/",n," Lv18 rare volcanic boss ",boss,"/",n)
	_check(float(wins[BERSERKER])/float(n)>=0.85,"class starter probability too low")

func _init()->void:
	var n:int=int(OS.get_cmdline_user_args()[0]) if not OS.get_cmdline_user_args().is_empty() else 100
	var sample_gear:Dictionary=Economy.generate_item(1,[100,0,0,0,0,0],_rng(123),"","weapon",BERSERKER)
	print("BERSERKER weapon contract: ",sample_gear["affinity"]," / ",sample_gear["main_stats"])
	_check(str(sample_gear.get("affinity",""))==BERSERKER,"integration requires actual berserker two-handed weapon affinity")
	for pair in [[1,-1],[10,1],[35,2],[80,3],[100,4]]:
		_duel(int(pair[0]),int(pair[1]),n)
	_pve(n)
	_team_bench(5,mini(n,50))
	_team_bench(30,mini(n,20))
	print("BERSERKER BALANCE ", "PASS" if failures==0 else "FAIL", " failures=",failures)
	quit(0 if failures==0 else 1)
