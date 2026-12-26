extends RefCounted
## Read-only career evidence. The inputs are persisted real combat receipts,
## mutual social links and actual guild accounts. No VIP, donation or invented
## skill/personality score can confer admission or leadership.
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Relations=preload("res://scripts/world_relations.gd")
const HISTORY_WINDOW:float=10080.0
const HISTORY_LIMIT:int=24 # identical for NPC and human
const TEAM_KINDS=["party_dungeon","guild_raid","guild_war","guild_mass_war","team_arena_2v2","team_arena_5v5","arena_2v2","arena_5v5"]
const GUILD_KINDS=["guild_raid","guild_war","guild_mass_war"]

static func pct(value:float)->int:return roundi(clampf(value,0.0,1.0)*100.0)

static func _has_action(row:Dictionary)->bool:
	return int(row.get("turns",0))>0 or int(row.get("damage",0))>0 or int(row.get("shield_absorbed",0))>0 or int(row.get("healing",0))>0 or int(row.get("cc_applied",0))>0

static func combat_value(row:Dictionary)->float:
	# Actual damage, support, shields and control contribute alongside tanking.
	# Incoming damage is capped against HP and never counts by itself if the
	# fighter took no useful action; this avoids rewarding simply dying first.
	if not _has_action(row):return 0.0
	var hp:float=maxf(1.0,float(row.get("max_hp",1)))
	var damage:float=maxf(0.0,float(row.get("damage",0)))
	var taken:float=clampf(float(row.get("damage_taken",0)),0.0,3.0*hp)
	var shield:float=clampf(float(row.get("shield_absorbed",0)),0.0,3.0*hp)
	var heal:float=clampf(float(row.get("healing",0)),0.0,3.0*hp)
	var control:float=clampf(float(row.get("cc_applied",0))+0.25*float(row.get("cc_turns",0)),0.0,8.0)
	return damage+taken*0.45+shield*0.90+heal*0.90+control*hp*0.08

static func _efficiency(row:Dictionary)->float:
	return clampf(combat_value(row)/maxf(1.0,float(row.get("max_hp",1)))*0.55,0.0,1.0)

static func _arena_lookup(actor:Dictionary)->Dictionary:
	var lookup:Dictionary={}
	var entries:Array=actor.get("history",[])
	for i in range(entries.size()-1,maxi(-1,entries.size()-36),-1):
		var h:Dictionary=entries[i]
		if str(h.get("kind",""))!="arena":continue
		var key:String=str(float(h.get("time_min",h.get("time",-2.0))))+"|"+str(h.get("opponent_nick",h.get("opponent","")))
		if not lookup.has(key):lookup[key]=h
	return lookup

static func _arena_evidence(row:Dictionary,lookup:Dictionary)->Dictionary:
	# New arena records carry actual pre-fight powers; legacy labels remain
	# bounded by opponent identity without inventing a power ratio.
	var label:String=str(row.get("opponent",""))
	var key:String=str(float(row.get("time",-1.0)))+"|"+label
	var h:Dictionary=row if row.has("own_power_before") and row.has("opponent_power_before") else lookup.get(key,{})
	if not h.is_empty():
		var own:float=float(h.get("own_power_before",0));var foe:float=float(h.get("opponent_power_before",0))
		var weight:float=0.7 if own<=0 or foe<=0 else (0.15 if foe/own<0.60 else (0.55 if foe/own<0.80 else 1.0))
		return {"id":str(h.get("opponent_id",label)),"weight":weight}
	return {"id":label,"weight":0.55}

static func evidence(actor:Dictionary,now:float)->Dictionary:
	var history:Array=actor.get("career_active_history",actor.get("combat_stats_history",[]))
	var arena_lookup:Dictionary={}
	var arena_loaded:bool=false
	var seen:Dictionary={};var opponents:Dictionary={};var buckets:Dictionary={}
	var accepted:int=0;var recent:int=0;var real_team:int=0;var guild_battles:int=0;var forfeit:int=0
	var activity:float=0.0;var wins:float=0.0;var efficiency:float=0.0;var team_count:float=0.0;var team_eff:float=0.0
	var last:float=-10000.0
	var joined:float=float(actor.get("guild_joined_at",0.0))
	for i in range(history.size()-1,-1,-1):
		if accepted>=HISTORY_LIMIT:break
		var row:Dictionary=history[i]
		if bool(row.get("passive_defense",row.get("passive",false))):continue
		var t:float=float(row.get("time",-1.0))
		if t<0.0 or t>now+0.1 or now-t>HISTORY_WINDOW:continue
		var receipt:String=str(row.get("receipt",""))
		if not receipt.is_empty():
			if seen.has(receipt):continue
			seen[receipt]=true
		accepted+=1
		if bool(row.get("forfeit",false)):
			forfeit+=1;continue
		if not _has_action(row):continue
		var kind:String=str(row.get("kind",""))
		var weight:float=1.0
		if kind=="arena":
			if not arena_loaded:arena_lookup=_arena_lookup(actor);arena_loaded=true
			var arena:Dictionary=_arena_evidence(row,arena_lookup)
			var opponent:String="arena:"+str(arena["id"])
			var repeats:int=int(opponents.get(opponent,0))
			opponents[opponent]=repeats+1
			# Even a real strong opponent cannot be farmed for infinite career
			# evidence; a weak opponent yields at most a small partial credit.
			weight=float(arena["weight"])*(1.0 if repeats==0 else (0.25 if repeats==1 else 0.0))
		elif kind in TEAM_KINDS:
			# Repeated team runs stay valid participation, but repeated identical
			# opposing squads cannot alone fill an entire skill record.
			if kind.begins_with("team_arena") or kind.begins_with("arena_"):
				var opponent:String=kind+":"+str(row.get("opponent",""))
				var repeats:int=int(opponents.get(opponent,0));opponents[opponent]=repeats+1
				weight=1.0 if repeats==0 else (0.40 if repeats==1 else 0.15)
		else:
			# Solo routine is real activity but is not equivalent to teamwork or
			# competitive success. Repeated same mob has diminishing value.
			var opponent:String=kind+":"+str(row.get("opponent",""))
			var repeats:int=int(opponents.get(opponent,0));opponents[opponent]=repeats+1
			weight=0.75 if repeats==0 else (0.40 if repeats<4 else 0.15)
		if weight<=0.0:continue
		recent+=1;activity+=weight;last=maxf(last,t)
		if weight>=0.35:buckets[floori(t/60.0)]=true
		var eff:float=_efficiency(row)
		efficiency+=eff*weight
		if bool(row.get("won",false)):wins+=weight
		if kind in TEAM_KINDS:
			real_team+=1;team_count+=weight;team_eff+=eff*weight
			if kind in GUILD_KINDS and t>=joined-0.01 and not str(actor.get("guild_id","" )).is_empty():guild_battles+=1
	var activity_score:float=clampf(activity/8.0,0.0,1.0)
	var mean_eff:float=efficiency/maxf(1.0,activity)
	var win_score:float=(wins+1.5)/(activity+3.0)
	var skill:float=lerpf(0.32,0.48*win_score+0.52*mean_eff,clampf(activity/5.0,0.0,1.0))
	var completed_ratio:float=activity/maxf(1.0,activity+float(forfeit))
	var recency:float=clampf(1.0-(now-last)/4320.0,0.0,1.0) if recent>0 else 0.0
	var reliability:float=clampf(activity/5.0,0.0,1.0)*(0.45*minf(1.0,float(buckets.size())/3.0)+0.35*completed_ratio+0.20*recency)
	var team:float=clampf(team_count/5.0,0.0,1.0)*(0.45+0.55*team_eff/maxf(1.0,team_count))
	var service:int=maxi(0,int(actor.get("guild_contrib",0))-int(actor.get("guild_gold_contrib",0)))
	return {"activity":activity_score,"skill":skill,"reliability":reliability,"team":team,"recent_battles":recent,"effective_battles":activity,"team_battles":real_team,"guild_battles":guild_battles,"forfeits":forfeit,"service":service,"last":last}

static func context(game,guild:Dictionary,roster:Array)->Dictionary:
	var total_power:float=0.0;var total_gs:float=0.0;var counts:Dictionary={};var ready:int=0
	for actor in roster:
		total_power+=float(Combat.power(actor));total_gs+=float(Economy.gear_score(actor))
		var cls:String=str(actor.get("class_id","warrior"));counts[cls]=int(counts.get(cls,0))+1
		var human:bool=str(actor.get("id",""))=="player"
		var online:bool=(not game.offline_catchup_active and not game.player_resting and game.manual_pending.is_empty()) if human else bool(actor.get("online",false))
		if online and int(actor.get("level",1))>=2 and game.energy_of(actor)>=15:ready+=1
	var raids:int=maxi(0,int(guild.get("raid_count",0)));var raid_wins:int=maxi(0,int(guild.get("raid_wins",0)))
	var wars:int=maxi(0,int(guild.get("wins",0))+int(guild.get("losses",0))+int(guild.get("mass_wins",0))+int(guild.get("mass_losses",0)))
	var war_wins:int=maxi(0,int(guild.get("wins",0))+int(guild.get("mass_wins",0)))
	var level:float=clampf(float(int(guild.get("level",1))-1)/19.0,0.0,1.0)
	var raid_proof:float=clampf(float(raids)/6.0,0.0,1.0)*(0.45*float(raid_wins)/maxf(1.0,float(raids))+0.55*minf(1.0,float(raid_wins)/8.0))
	var war_proof:float=clampf(float(wars)/6.0,0.0,1.0)*(0.55*float(war_wins)/maxf(1.0,float(wars))+0.45*minf(1.0,float(war_wins)/6.0))
	var rating:float=clampf((maxf(float(guild.get("rating",1000)),float(guild.get("mass_rating",1000)))-1000.0)/700.0,0.0,1.0) if wars>0 else 0.0
	var readiness:float=clampf(float(ready)/minf(12.0,maxf(3.0,float(roster.size()))),0.0,1.0)
	var treasury:float=clampf(float(guild.get("treasury",0))/5000.0,0.0,1.0)
	var strength:float=clampf(0.30*level+0.24*raid_proof+0.18*war_proof+0.13*rating+0.10*readiness+0.05*treasury,0.0,1.0)
	return {"power":total_power/maxf(1.0,float(roster.size())),"gs":total_gs/maxf(1.0,float(roster.size())),"classes":counts,"strength":strength,"ready":ready,"roster_size":roster.size()}

static func _trust(actor:Dictionary,roster:Array)->float:
	var values:Array[float]=[]
	for member in roster:
		if str(member.get("id",""))==str(actor.get("id","")):continue
		var friendship:float=Relations.friendship(actor,member)
		if friendship>0.0:values.append(friendship)
	values.sort();values.reverse()
	var total:float=0.0
	for i in mini(3,values.size()):total+=values[i]*(0.60 if i==0 else (0.25 if i==1 else 0.15))
	return clampf(total,0.0,1.0)

static func _threshold(policy:String,strength:float,young:bool)->float:
	if young:return 0.26 if policy=="elite" else (0.19 if policy=="mass" else 0.22)
	match policy:
		"elite":return 0.40+strength*0.24
		"mass":return 0.26+strength*0.16
	return 0.34+strength*0.21

static func profile(game,actor:Dictionary,guild:Dictionary,roster:Array,ctx:Dictionary={})->Dictionary:
	var e:Dictionary=evidence(actor,float(game.time_min))
	if ctx.is_empty():ctx=context(game,guild,roster)
	var relative_power:float=float(Combat.power(actor))/maxf(1.0,float(ctx["power"]))
	var relative_gs:float=float(Economy.gear_score(actor))/maxf(1.0,float(ctx["gs"]))
	var gear:float=clampf((0.55*clampf(relative_power,0.0,1.35)+0.45*clampf(relative_gs,0.0,1.35))/1.12,0.0,1.0) if not roster.is_empty() else 0.5
	var trust:float=_trust(actor,roster)
	var own_class:String=str(actor.get("class_id","warrior"))
	var role:float=1.0/(1.0+float(ctx["classes"].get(own_class,0))*0.45)
	var tenure:float=maxf(0.0,float(game.time_min)-float(actor.get("guild_joined_at",0.0))) if not str(actor.get("guild_id","" )).is_empty() else 0.0
	var loyalty:float=clampf(0.42*minf(1.0,tenure/1440.0)+0.38*minf(1.0,float(e["service"])/200.0)+0.20*minf(1.0,float(e["guild_battles"])/6.0),0.0,1.0)
	var merit:float=0.27*float(e["activity"])+0.30*float(e["skill"])+0.19*float(e["reliability"])+0.24*float(e["team"])
	var policy:String=str(guild.get("strategy","balanced"))
	var score:float=0.0
	match policy:
		"elite":score=gear*0.22+float(e["activity"])*0.18+float(e["skill"])*0.19+float(e["reliability"])*0.12+float(e["team"])*0.16+trust*0.08+role*0.05
		"mass":score=gear*0.15+float(e["activity"])*0.24+float(e["skill"])*0.11+float(e["reliability"])*0.17+float(e["team"])*0.13+trust*0.14+role*0.06
		_:score=gear*0.20+float(e["activity"])*0.21+float(e["skill"])*0.16+float(e["reliability"])*0.14+float(e["team"])*0.14+trust*0.10+role*0.05
	var young:bool=int(guild.get("level",1))<=3 and int(guild.get("raid_count",0))<2
	var threshold:float=_threshold(policy,float(ctx["strength"]),young)
	var components:Dictionary={"gear":pct(gear),"activity":pct(float(e["activity"])),"skill":pct(float(e["skill"])),"reliability":pct(float(e["reliability"])),"team":pct(float(e["team"])),"trust":pct(trust),"role":pct(role),"loyalty":pct(loyalty)}
	return {"merit":pct(merit),"score":pct(score),"threshold":pct(threshold),"score_raw":score,"threshold_raw":threshold,"components":components,"recent_battles":e["recent_battles"],"effective_battles":e["effective_battles"],"team_battles":e["team_battles"],"guild_battles":e["guild_battles"],"service":e["service"],"guild_strength":pct(float(ctx["strength"])),"guild_level":int(guild.get("level",0)),"ready_members":int(ctx["ready"]),"tenure_minutes":tenure,"current_rank":str(actor.get("guild_rank","")),"eligible":score>=threshold,"evidence":e}

static func promotion_target(profile_data:Dictionary,officers:int)->String:
	var rank:String=str(profile_data.get("current_rank",""))
	var service:int=int(profile_data.get("service",0))
	var battles:int=int(profile_data.get("guild_battles",0))
	var tenure:float=float(profile_data.get("tenure_minutes",0.0))
	var components:Dictionary=profile_data.get("components",{})
	var reliable:int=int(components.get("reliability",0))
	# Non-gold service is already a durable receipt-backed legacy measure.
	# A recently active old veteran keeps earned status; no retroactive loss.
	if rank=="recruit" and tenure>=15.0 and ((battles>=2 and service>=20) or service>=60):return "member"
	if rank=="member" and tenure>=60.0 and reliable>=30 and ((battles>=5 and service>=70) or service>=180):return "veteran"
	if rank=="veteran" and tenure>=180.0 and officers<2 and reliable>=45 and int(components.get("team",0))>=35 and ((battles>=8 and service>=180) or service>=350):return "officer"
	return ""
