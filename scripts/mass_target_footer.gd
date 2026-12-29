extends RefCounted
## Exact read-only tactical context for the existing fixed footer. No new
## overlay or fabricated rank, VIP, combat stats or targeting information.
const TARGET=Color("f6cf83")
const ACTOR=Color("69bfc4")
const HOVER=Color("e6e0d0")

static func marker(index:int,acting:int,target:int,hover:int)->Dictionary:
	if index==target:return {"role":"target","color":TARGET}
	if index==acting:return {"role":"actor","color":ACTOR}
	if index==hover:return {"role":"hover","color":HOVER}
	return {}

static func line(row:Dictionary,meta:Dictionary,prefix:String,font:Font,width:float,px:int,protected:bool=false)->Dictionary:
	var nick:String=str(row.get("nick","—"))
	var display_nick:String=nick
	var hp:String="%s/%s"%[str(row.get("hp","—")),str(row.get("max_hp","—"))]
	var shield:String=str(row.get("shield","—"))
	var parts:PackedStringArray=["HP "+hp,"Щит "+shield,"ур. "+str(row.get("level","—")),"ГС "+str(row.get("gear_score","—"))]
	if protected:parts.append("Защищён")
	var roles:PackedStringArray=[]
	if meta.has("vip"):roles.append("VIP %d"%int(meta.vip))
	if meta.has("guild_rank"):roles.append(str(meta.guild_rank))
	if meta.has("league"):roles.append(str(meta.league))
	parts.append_array(roles)
	var suffix:String=" · "+" · ".join(parts)
	while font.get_string_size(prefix+display_nick+suffix,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width and display_nick.length()>1:
		display_nick=display_nick.trim_suffix("…").substr(0,display_nick.trim_suffix("…").length()-1)+"…"
	# Numeric fields and exact rank tags stay intact; the full actual nick
	# remains in the existing command dock and native hover tooltip.
	return {"id":str(row.get("id","")),"nick":nick,"hp":hp,"shield":shield,"roles":roles,"text":prefix+display_nick+suffix,"protected":protected}
