extends RefCounted
const HudMaterial=preload("res://scripts/manual_hud_skin.gd")
## Compact identities in the command deck. Exact health/GS live on the
## rendered fighter, not a second portrait panel. Keep full live row details
## available as native tooltip and stable selection index metadata.

static func create(ui,parent:Control,title:String,accent:Color,tag:String,show_identity:bool=true)->Dictionary:
	var frame:PanelContainer=ui._panel(parent,Color("141e27"),accent.darkened(.51),2)
	HudMaterial.material(frame,HudMaterial.SLATE,accent,6,2,"active" if show_identity else "selected")
	frame.set_meta(tag,true)
	frame.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN if show_identity else Control.SIZE_EXPAND_FILL
	var body:HBoxContainer=ui._h(frame,7)
	var caption:Label=ui._text(body,title,14,accent)
	HudMaterial.label(caption,13,accent,"bold")
	var nick:Label=null
	if show_identity:
		nick=ui._text(body,"",17,HudMaterial.PARCHMENT)
		HudMaterial.label(nick,16,HudMaterial.PARCHMENT,"bold")
		nick.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		nick.custom_minimum_size.x=168.0
		nick.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return {"frame":frame,"body":body,"caption":caption,"nick":nick}

static func present(ui,card:Dictionary,row:Dictionary)->void:
	if card.is_empty() or not is_instance_valid(card.get("frame")):return
	card.frame.set_meta("manual_combatant_index",int(row.get("index",-1)))
	var nick:Label=card.get("nick")
	if row.is_empty():
		if is_instance_valid(nick):nick.text="—"
		card.frame.tooltip_text="Нет выбранного бойца."
		return
	var health:int=maxi(0,int(row.get("hp",0)));var maximum:int=maxi(1,int(row.get("max_hp",1)))
	var name:String=str(row.get("nick","Боец"))
	var group:int=int(row.get("group_size",1))
	var kind:String=("Отряд %d/%d"%[int(row.get("alive_count",group)),group]) if group>1 else ("Босс" if bool(row.get("boss",false)) else ("Противник" if bool(row.get("is_enemy",false)) else ui._class(row)))
	var tip:PackedStringArray=[name,kind+" · ур. "+str(row.get("level","—")),"HP %d / %d"%[health,maximum]]
	if row.has("gear_score"):tip.append("ГС: "+str(row["gear_score"]))
	if row.has("power"):tip.append("Мощь: "+str(row["power"]))
	tip.append("Щит: "+str(row.get("shield",0)))
	var effects:Array=row.get("effects",[])
	if not effects.is_empty():tip.append("Эффекты: "+", ".join(effects))
	card.frame.tooltip_text=" · ".join(tip)
	card.caption.tooltip_text=card.frame.tooltip_text
	if is_instance_valid(nick):
		nick.text=name
		nick.tooltip_text=card.frame.tooltip_text
