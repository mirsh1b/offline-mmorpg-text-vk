extends RefCounted
## Pure, compact battle appearance proof. A base-seven digit per actual worn
## armor slot: 0 = unavailable/legacy/ambiguous; 1..6 = common..mythic.
## Never derive from GS, prestige tier, spending, inventory or a displayed icon.
## Existing records missing physical ownership fields intentionally keep original art.
const SLOTS:Array[String]=["helmet","chest","gloves","boots"]
const MAX_PROOF:int=2400 # 7^4 - 1

static func _physical(actor:Dictionary,slot:String,item:Variant,counts:Dictionary)->int:
	if not item is Dictionary or not actor.get("id") is String or str(actor.id).is_empty():return 0
	if not item.get("slot") is String or item.slot!=slot:return 0
	if not item.get("id") is String or not item.get("origin_owner") is String or not item.get("origin_raw_id") is String:return 0
	var id:String=item.id
	var origin:String=item.origin_owner
	var raw:String=item.origin_raw_id
	if id.is_empty() or origin.is_empty() or raw.is_empty() or counts.get(id,0)!=1:return 0
	if not item.get("ownership_assigned") is bool or not item.ownership_assigned:return 0
	if not item.get("owner_id") is String or item.owner_id!=actor.id:return 0
	# Physical ID stays fixed when custody transfers: validate its original
	# owner/serial/raw identity separately from the current actual owner.
	if not id.begins_with(origin+":") or not id.ends_with(":"+raw):return 0
	var serial:String=id.substr(origin.length()+1,id.length()-origin.length()-raw.length()-2)
	if serial.is_empty() or not serial.is_valid_int() or int(serial)<=0 or str(int(serial))!=serial:return 0
	if not item.get("stats") is Dictionary or item.stats.is_empty():return 0
	if not item.get("rarity") is int or int(item.rarity)<0 or int(item.rarity)>5:return 0
	if not item.get("level") is int or not actor.get("level") is int or int(item.level)<1 or int(item.level)>int(actor.level):return 0
	return int(item.rarity)+1

static func capture(actor:Variant)->int:
	if not actor is Dictionary or bool(actor.get("is_enemy",false)) or not actor.get("equipment") is Dictionary:return 0
	var gear:Dictionary=actor.equipment
	var counts:Dictionary={}
	# Reject both aliases of a duplicated physical item, not whichever slot
	# happened to be iterated second. Nonvisible equipment counts too.
	for item in gear.values():
		if item is Dictionary and item.get("id") is String and not str(item.id).is_empty():counts[item.id]=int(counts.get(item.id,0))+1
	var packed:int=0
	var factor:int=1
	for slot in SLOTS:
		packed+=factor*_physical(actor,slot,gear.get(slot),counts)
		factor*=7
	return packed

static func valid(value:Variant)->bool:
	return value is int and int(value)>=0 and int(value)<=MAX_PROOF

static func proof(actor:Variant)->int:
	if not actor is Dictionary or bool(actor.get("is_enemy",false)):return 0
	# A live actor always wins, even if its actual equipment is malformed or
	# empty. Never allow a persisted compact key to spoof live worn equipment.
	if actor.has("equipment") or actor.has("equipped"):return capture(actor)
	var snapshot:Variant=actor.get("worn_slot_appearance",0)
	return int(snapshot) if valid(snapshot) else 0

static func digit(packed:int,slot:int)->int:
	if not valid(packed) or slot<0 or slot>=SLOTS.size():return 0
	for i in range(slot):
		@warning_ignore("integer_division")
		packed=packed/7
	return packed%7
