extends RefCounted

# Shared small battle HUD skin. The draw helpers consume only presentation
# coordinates/values; they never advance a fight, change positions or touch VFX.
const INK=Color(0.063,0.082,0.114,.95)
const EDGE=Color("#766044")

static func plate(canvas:CanvasItem,r:Rect2,fill:Color,accent:Color,emphasize:bool=false)->void:
	var bevel:float=minf(5.0,r.size.y*.18)
	var p:PackedVector2Array=PackedVector2Array([r.position+Vector2(bevel,0),r.position+Vector2(r.size.x-bevel,0),Vector2(r.end.x,r.position.y+bevel),r.end-Vector2(0,bevel),r.end-Vector2(bevel,0),Vector2(r.position.x+bevel,r.end.y),Vector2(r.position.x,r.end.y-bevel),r.position+Vector2(0,bevel)])
	canvas.draw_colored_polygon(p,fill)
	var rule:=Color(accent,.55 if emphasize else .35)
	p.append(p[0]);canvas.draw_polyline(p,rule,1.0,true)
	if emphasize:
		canvas.draw_line(r.position+Vector2(bevel+1,1),r.position+Vector2(minf(r.size.x-8,43),1),Color(accent,.95),1.5,true)
		canvas.draw_line(r.end-Vector2(bevel+1,1),r.end-Vector2(minf(r.size.x-8,43),1),Color(accent,.90),1.5,true)

static func health(canvas:CanvasItem,r:Rect2,ratio:float,accent:Color,shield_ratio:float=0.0)->void:
	canvas.draw_rect(r,Color("#1d2a36"))
	var filled=Vector2(r.size.x*clampf(ratio,0.0,1.0),r.size.y)
	if filled.x>0:
		canvas.draw_rect(Rect2(r.position,filled),accent.darkened(.10))
		canvas.draw_rect(Rect2(r.position,Vector2(filled.x,minf(1.0,r.size.y))),accent.lightened(.10))
	canvas.draw_rect(r,Color(.02,.035,.045,.85),false,1.0)
	if shield_ratio>0:
		canvas.draw_rect(Rect2(Vector2(r.position.x,r.end.y+1),Vector2(r.size.x*clampf(shield_ratio,0,1),2)),Color("#85d9ed"))

static func result_style(accent:Color,padding:int=10)->StyleBoxFlat:
	var st=StyleBoxFlat.new()
	st.bg_color=INK
	st.border_color=accent.darkened(.15)
	st.set_border_width_all(1)
	st.border_width_bottom=2
	st.set_corner_radius_all(3)
	st.content_margin_left=padding;st.content_margin_right=padding
	st.content_margin_top=padding;st.content_margin_bottom=padding
	st.shadow_color=Color(0,0,0,.4);st.shadow_size=4;st.shadow_offset=Vector2(0,2)
	return st
