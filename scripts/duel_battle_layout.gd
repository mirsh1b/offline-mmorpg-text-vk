extends RefCounted
## Pure duel presentation. Authoritative actor IDs, HP, targeting and action
## timing remain in the host. The sole coordinate stays in the measured
## painted-floor corridor; make the combatants, not the environment, primary.
const HUD=preload("res://scripts/battle_hud_skin.gd")
const Art=preload("res://scripts/art.gd")
const GOLD=Color("#d8ac69")
const IVORY=Color("#e6e0d0")
const TEAL=Color("#69bfc4")
const RED=Color("#d77772")

static func actor_geometry(row:Dictionary,side:int)->Vector3:
	var x:float=325.0 if side==0 else 635.0
	var group:int=clampi(int(row.get("group_size",1)),1,5)
	# Keep every humanoid duelist at one uniform nominal raster size.
	# The real low lunging Berserker pose at the native 647px-high action
	# viewport was 199.9 screen px at 230; 256 keeps that same pose and
	# its grounded sole while leaving a conservative 215px visibility margin.
	# No attack-specific scale jumps, no stretching, no changed combat data.
	var size:float=230.0 if bool(row.get("is_enemy",false)) else 256.0
	if bool(row.get("boss",false)):size=256.0
	elif group>1:size=174.0 if group<=3 else 151.0
	return Vector3(x,365.0,size)

static func plate_width(row:Dictionary)->float:
	# Measure the same face and font sizes that draw the three actual
	# lines. Short names do not get 254 logical pixels of opaque glass.
	# The full exact HP, level and GS reserve independent widths; include
	# the HP strip inset and a quiet margin around normal-size glyphs.
	var font:Font=Art.battle_font()
	var name:String=str(row.get("nick","—"))
	var detail:String="ур.%s · ГС %s"%[str(row.get("level","—")),str(row.get("gear_score","—"))]
	var health:String="%s/%s"%[str(row.get("hp","—")),str(row.get("max_hp","—"))]
	var name_w:float=font.get_string_size(name,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+20.0
	var detail_w:float=font.get_string_size(detail,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x+20.0
	var hp_w:float=font.get_string_size(health,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x+24.0
	# The historical maximum player nickname is 24 characters. Reserve
	# far more for legal long localized monster names without making a
	# pathological legacy value wider than half the illustrated field.
	return clampf(ceilf(maxf(name_w,maxf(detail_w,hp_w))),124.0,408.0)

static func pack_floor(member:int,pack_size:int,side:int)->Vector2:
	var outward:float=-1.0 if side==0 else 1.0
	var separation:float=62.0 if pack_size<=3 else 42.0
	return Vector2(outward*float(member)*separation,-float((member+1)%3)*12.0+float(member%2)*5.0)

static func _text(canvas:Node2D,font:Font,value:String,at:Vector2,width:float,px:int,col:Color)->void:
	var actual:float=maxf(width,font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x+4.0)
	canvas.draw_set_transform(at,0,Vector2(width/actual,1))
	canvas.draw_string_outline(font,Vector2(-actual*.5,0),value,HORIZONTAL_ALIGNMENT_CENTER,actual,px,2,Color("#091319"))
	canvas.draw_string(font,Vector2(-actual*.5,0),value,HORIZONTAL_ALIGNMENT_CENTER,actual,px,col)
	canvas.draw_set_transform(Vector2.ZERO)

static func draw_summary(canvas:Node2D,host:Control)->void:
	# Two true combatants already have exact individual plates. A second
	# aggregate hero/opponent HP row is redundant. Keep the environment clear.
	# In manual mode initiative, turn, event history and actions live in the
	# native command deck. Automatic replay still needs its own actual recap.
	var font:Font=canvas.font
	for side in [0,1]:
		var color:Color=TEAL if side==0 else RED
		var edge_x:float=29.0 if side==0 else 931.0
		var direction:float=1.0 if side==0 else -1.0
		canvas.draw_line(Vector2(edge_x,22),Vector2(edge_x+direction*52,22),Color(color,.68),2.0,true)
		canvas.draw_line(Vector2(edge_x,22),Vector2(edge_x,45),Color(color,.48),1.0,true)
		# Totals are measured from the real visible event prefix, never HP
		# estimates or precomputed final results.
		if not host._manual:
			var x:float=139.0 if side==0 else 821.0
			_text(canvas,font,"Урон %d · DPS %s"%[host._preview_meter.damage[side],host._preview_meter.dps(side)],Vector2(x,39),204,13,IVORY)
	if not host._manual:
		HUD.plate(canvas,Rect2(394,9,172,26),Color(.035,.055,.075,.87),GOLD)
		_text(canvas,font,"ХОД %02d / %02d"%[host.round_n,host.total_rounds],Vector2(480,27),160,14,GOLD)
		if not host.title.is_empty() or not host.narration.is_empty():
			HUD.plate(canvas,Rect2(75,425,810,39),Color(.035,.055,.075,.90),GOLD)
			_text(canvas,font,host.title,Vector2(480,440),786,14,GOLD)
			_text(canvas,font,host.narration,Vector2(480,457),786,13,IVORY)
