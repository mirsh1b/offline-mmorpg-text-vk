extends RefCounted
## A separate bounded ring prevents unsolicited passive defenses from evicting
## genuinely active career evidence. It does not award or infer any combat.
const FIELDS = ["time","receipt","forfeit","kind","opponent","turns","damage","shield_absorbed","healing","cc_applied","cc_turns","max_hp","damage_taken","won"]
const ARENA_FIELDS = ["opponent_id","own_power_before","opponent_power_before"]
const LIMIT = 24

static func _compact(actor: Dictionary,row: Dictionary) -> Dictionary:
	var compact: Dictionary = {}
	for key in FIELDS:
		if row.has(key): compact[key] = row[key]
	if str(row.get("kind","")) == "arena":
		# The authoritative arena history is written before stats. Preserve
		# exact pre-fight values here; never reconstruct a missing legacy value.
		var arena: Array = actor.get("history",[])
		for i in range(arena.size()-1,-1,-1):
			var h: Dictionary = arena[i]
			if str(h.get("kind","")) != "arena" or bool(h.get("passive_defense",false)): continue
			if float(h.get("time_min",h.get("time",-1.0))) != float(row.get("time",-2.0)) or str(h.get("opponent_nick",h.get("opponent",""))) != str(row.get("opponent","")): continue
			for key in ARENA_FIELDS:
				if h.has(key): compact[key] = h[key]
			break
	return compact

static func record(actor: Dictionary,history: Array,row: Dictionary) -> void:
	var active: Array = actor.get("career_active_history",[])
	if not actor.has("career_active_history"):
		for old in history:
			if old is Dictionary and not bool(old.get("passive_defense",false)):
				active.append(_compact(actor,old))
	if not bool(row.get("passive_defense",false)):
		active.append(_compact(actor,row))
	while active.size()>LIMIT: active.pop_front()
	actor["career_active_history"] = active
