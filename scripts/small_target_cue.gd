extends RefCounted
## The actual pending-choice legal union only. Presentation does not grant
## permission, move an actor or infer targeting from class, GS or geometry.
const TARGET=Color("f6cf83")
const ACTOR=Color("69bfc4")
const AVAILABLE=Color("c8aa77")
const PROTECTED=Color("8194a0")
const HOVER=Color("e6e0d0")

static func role(index:int,row:Dictionary,acting:int,acting_row:Dictionary,selected:int,hover:int,legal:Array,manual:bool)->Dictionary:
	if not manual or legal.is_empty() or acting_row.is_empty() or int(row.get("hp",0))<=0:return {}
	var kind:String=""
	var color:Color=HOVER
	if index==selected and index in legal:kind="target";color=TARGET
	elif index==acting:kind="actor";color=ACTOR
	elif int(row.get("side",0))!=int(acting_row.get("side",0)):
		kind="available" if index in legal else "protected"
		color=AVAILABLE if kind=="available" else PROTECTED
	elif index==hover:kind="hover"
	if kind.is_empty():return {}
	return {"role":kind,"color":color,"inspected":index==hover}

static func draw(canvas:CanvasItem,badge:Rect2,mark:Dictionary)->void:
	if mark.is_empty() or not badge.has_area():return
	var kind:String=mark.role;var color:Color=mark.color
	if kind in ["target","actor"]:
		# True target/actor are the only complete frames. This border
		# and every following tick are fully inside the existing plate.
		canvas.draw_rect(badge.grow(-1.0),color,false,1.8 if kind=="target" else 1.4)
	elif kind in ["available","protected"]:
		for x:float in [badge.position.x+1.0,badge.end.x-2.5]:
			if kind=="available":canvas.draw_rect(Rect2(x,badge.position.y+2,1.5,8),color)
			else:
				canvas.draw_rect(Rect2(x,badge.position.y+2,1.5,3),color)
				canvas.draw_rect(Rect2(x,badge.position.y+7,1.5,3),color)
	elif kind=="hover":
		canvas.draw_rect(Rect2(badge.position.x+2,badge.position.y+1,7,1),color)

static func summary(row:Dictionary,acting:Dictionary,all_rows:Dictionary,legal:Array,font:Font,width:float)->Dictionary:
	var enemies:int=0
	for actor in all_rows.values():
		if actor.get("side")==acting.get("side") or int(actor.get("hp",0))<=0:continue
		enemies+=1
	var hp:String="%s/%s"%[str(row.get("hp","—")),str(row.get("max_hp","—"))]
	var shield:String=str(row.get("shield","—"))
	var nick:String=str(row.get("nick","—"));var display_nick:String=nick
	var suffix:String=" · HP %s · Щит %s · Доступно %d/%d"%[hp,shield,legal.size(),enemies]
	if legal.size()<enemies:suffix+=" · серый штрих: защита"
	while font.get_string_size("ЦЕЛЬ: "+display_nick+suffix,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x>width and display_nick.length()>1:
		display_nick=display_nick.trim_suffix("…").substr(0,display_nick.trim_suffix("…").length()-1)+"…"
	return {"id":str(row.get("id","")),"nick":nick,"hp":hp,"shield":shield,"legal_count":legal.size(),"enemy_count":enemies,"text":"ЦЕЛЬ: "+display_nick+suffix}
