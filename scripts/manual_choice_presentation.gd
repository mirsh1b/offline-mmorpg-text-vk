extends RefCounted
## Pure presentation of an already committed manual snapshot.
## No skill simulation, future events, RNG, Game or persistent state.

# Combat's target list contains all living opponents, including protected rows.
# Only its own per-skill legal subsets authorize a selectable target.
static func legal_by_target(choice:Dictionary)->Dictionary:
	var by_target:Dictionary={}
	for target in choice.get("targets",[]):
		var idx:int=int(target.get("index",-1))
		if idx<0:continue
		var ready:Array=[]
		for skill in choice.get("skills",[]):
			if idx in skill.get("target_indices",[]):ready.append(str(skill.get("id","")))
		if not ready.is_empty():by_target[idx]=ready
	return by_target

static func selected_target(choice:Dictionary,previous:int)->int:
	var legal:Dictionary=legal_by_target(choice)
	if legal.has(previous):return previous
	var recommended:int=int(choice.get("recommended_target",-1))
	if legal.has(recommended):return recommended
	return int(legal.keys().front()) if not legal.is_empty() else -1

# Manual battles control a real player; a player's direct hit/miss identifies
# their most recent own action round, even if dozens of NPC events follow it.
# Include actual responses during that round only, never later effects as if
# they were part of the issued skill. Pre-strike start-turn DoTs are excluded.
static func latest_personal_action(snapshot:Dictionary)->Dictionary:
	var actor:int=-1
	for row in snapshot.get("initial_units",[]):
		if row.get("id")=="player":
			actor=int(row.get("index",-1));break
	if actor<0:return {}
	var events:Array=snapshot.get("events",[])
	var strike:int=-1
	for i in range(events.size()-1,-1,-1):
		var ev:Dictionary=events[i]
		if ev.get("actor")==actor and ev.get("kind") in ["attack","miss"]:
			strike=i;break
	if strike<0:return {}
	var round_n:int=int(events[strike].get("round",-1))
	if round_n<0:return {}
	var start:int=strike
	while start>0 and int(events[start-1].get("round",-2))==round_n:start-=1
	var end:int=strike+1
	while end<events.size() and int(events[end].get("round",-2))==round_n:end+=1
	var first:int=strike
	for i in range(start,strike):
		if events[i].get("actor")==actor and events[i].get("kind") in ["attack","miss"]:
			first=i;break
	var primary:Dictionary=events[first]
	var skill:String=str(primary.get("skill",""))
	var lines:PackedStringArray=[]
	for i in range(start,end):
		var ev:Dictionary=events[i]
		if i<first and not (ev.get("actor")==actor and ev.get("target")==actor and ev.get("skill")==skill and ev.get("kind") in ["status","shield"]):continue
		var message:String=str(ev.get("text","")).strip_edges()
		if not message.is_empty():lines.append(message)
	if lines.is_empty():return {}
	return {"round":round_n,"event_index":first,"next_index":end,"skill":skill,"text":str(primary.get("text","")),"lines":lines,"later_events":events.size()-end}
