extends RefCounted

# Shared small battle HUD skin. The draw helpers consume only presentation
# coordinates/values; they never advance a fight, change positions or touch VFX.
const INK=Color(.045,.065,.083,.92)
const EDGE=Color("#657776")

static func plate(canvas:CanvasItem,r:Rect2,fill:Color,accent:Color,emphasize:bool=false)->void:
	canvas.draw_rect(r,fill)
	var border=Color(accent.r,accent.g,accent.b,.64)
	canvas.draw_rect(r,border,false,1.0)
	if emphasize:
		canvas.draw_rect(Rect2(r.position,Vector2(r.size.x,1.0)),Color(accent.r,accent.g,accent.b,.9))
		canvas.draw_rect(Rect2(r.position+Vector2(0,1),Vector2(2.0,r.size.y-2.0)),Color(accent.r,accent.g,accent.b,.8))

static func health(canvas:CanvasItem,r:Rect2,ratio:float,accent:Color,shield_ratio:float=0.0)->void:
	canvas.draw_rect(r,Color("#26313a"))
	var filled=Vector2(r.size.x*clampf(ratio,0.0,1.0),r.size.y)
	if filled.x>0:
		canvas.draw_rect(Rect2(r.position,filled),accent.darkened(.17))
		canvas.draw_rect(Rect2(r.position,Vector2(filled.x,2)),accent.lightened(.10))
	canvas.draw_rect(r,Color(.02,.035,.045,.85),false,1.0)
	if shield_ratio>0:
		canvas.draw_rect(Rect2(Vector2(r.position.x,r.end.y+1),Vector2(r.size.x*clampf(shield_ratio,0,1),2)),Color("#85d9ed"))

static func result_style(accent:Color,padding:int=10)->StyleBoxFlat:
	var st=StyleBoxFlat.new()
	st.bg_color=INK
	st.border_color=accent.darkened(.15)
	st.set_border_width_all(1)
	st.border_width_bottom=2
	st.set_corner_radius_all(4)
	st.content_margin_left=padding;st.content_margin_right=padding
	st.content_margin_top=padding;st.content_margin_bottom=padding
	st.shadow_color=Color(0,0,0,.4);st.shadow_size=4;st.shadow_offset=Vector2(0,2)
	return st
