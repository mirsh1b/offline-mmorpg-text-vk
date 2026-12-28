extends RefCounted
## Small, read-only flank cards in manual mode. Render exact live unit rows;
## target selection and commands remain owned by the original decision dock.

static func create(ui,parent:Control,title:String,accent:Color,tag:String)->Dictionary:
	var frame:PanelContainer=ui._panel(parent,Color("17222d"),accent.darkened(.42),9)
	frame.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	frame.custom_minimum_size.x=204.0
	frame.set_meta(tag,true)
	var body:VBoxContainer=ui._v(frame,8)
	var caption:Label=ui._text(body,title,15,accent,true)
	caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var portrait:TextureRect=ui._texture(body,null,120,120)
	portrait.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	var nick:Label=ui._text(body,"",18,Color("e6e0d0"),true)
	nick.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var cls:Label=ui._text(body,"",15,Color("9baab5"),true)
	cls.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	ui._line(body)
	var hp_label:Label=ui._text(body,"",17,accent)
	var hp:ProgressBar=ProgressBar.new();hp.show_percentage=false;hp.custom_minimum_size.y=9
	hp.add_theme_stylebox_override("fill",ui._style(accent,accent.lightened(.18),1,0));body.add_child(hp)
	var details:Label=ui._text(body,"",15,Color("e6e0d0"),true)
	var effects:Label=ui._text(body,"",14,Color("9baab5"),true)
	return {"frame":frame,"portrait":portrait,"nick":nick,"class":cls,"hp_label":hp_label,"hp":hp,"details":details,"effects":effects}

static func present(ui,card:Dictionary,row:Dictionary)->void:
	if card.is_empty() or not is_instance_valid(card.get("frame")):return
	card.frame.set_meta("manual_combatant_index",int(row.get("index",-1)))
	if row.is_empty():
		card.portrait.texture=null;card.nick.text="Не выбрана";card["class"].text="";card.hp_label.text="—";card.hp.value=0;card.details.text="";card.effects.text="";return
	var health:int=maxi(0,int(row.get("hp",0)));var maximum:int=maxi(1,int(row.get("max_hp",1)))
	card.portrait.texture=ui.Art.portrait(row,240,int(row.get("avatar",0))) if ui.Art!=null else null
	card.nick.text=str(row.get("nick","Боец"));card.nick.tooltip_text=card.nick.text
	var group:int=int(row.get("group_size",1))
	var kind:String=("Отряд %d/%d"%[int(row.get("alive_count",group)),group]) if group>1 else ("Босс" if bool(row.get("boss",false)) else ("Противник" if bool(row.get("is_enemy",false)) else ui._class(row)))
	card["class"].text=kind+" · ур. %s"%str(row.get("level","—"))
	card.hp_label.text="HP  %d / %d"%[health,maximum];card.hp.max_value=maximum;card.hp.value=health
	var words:PackedStringArray=["Щит: %s"%ui._fmt(int(row.get("shield",0)))]
	if row.has("gear_score"):words.append("ГС: %s"%ui._fmt(row.gear_score))
	if row.has("power"):words.append("Мощь: %s"%ui._fmt(row.power))
	card.details.text="\n".join(words)
	var statuses:Array=row.get("effects",[])
	card.effects.text="Эффекты: "+(", ".join(statuses) if not statuses.is_empty() else "нет")
	card.effects.tooltip_text=card.effects.text
