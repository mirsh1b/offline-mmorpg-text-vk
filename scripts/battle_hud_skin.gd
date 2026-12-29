extends RefCounted

## Drawing vocabulary for the arena, not a second source of combat state.
## Canvas geometry is in the caller's coordinate system (including camera zoom).
const INK := Color("#121b22")
const EDGE := Color("#927a56")
const PARCHMENT := Color("#faf4e9")
const SILVER := Color("#e8ebe7")
const VIP_GOLD := Color("#ffe4a6")
const RANK_IVORY := Color("#f3d9b8")
const INACTIVE := Color("#b4babb")
const SHIELD := Color("#afdde9")
const SHADOW := Color(0.018, 0.026, 0.034, 0.78)

## Open-ended satin ribbons. The middle supports the type; the sides fall away
## into the artwork without covering the arena in outlined boxes. Four vertices
## interpolate the opacity of each end; this needs no textures or shader reads.
static func _ribbon(canvas: CanvasItem, r: Rect2, tone: Color, fade: float, rim_alpha: float) -> void:
	var x := r.position.x
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	fade = minf(fade, w * 0.25)
	var cut := minf(3.0, minf(h * 0.17, fade * 0.5))
	var outer := Color(tone, tone.a * rim_alpha)
	canvas.draw_rect(Rect2(x + fade, y, w - 2.0 * fade, h), tone)
	canvas.draw_polygon(PackedVector2Array([
		Vector2(x + cut, y), Vector2(x + fade, y), Vector2(x + fade, y + h),
		Vector2(x + cut, y + h), Vector2(x, y + h - cut), Vector2(x, y + cut)
	]), PackedColorArray([outer, tone, tone, outer, outer, outer]))
	var right := r.end.x
	canvas.draw_polygon(PackedVector2Array([
		Vector2(right - fade, y), Vector2(right - cut, y), Vector2(right, y + cut),
		Vector2(right, y + h - cut), Vector2(right - cut, y + h), Vector2(right - fade, y + h)
	]), PackedColorArray([tone, outer, outer, outer, outer, tone]))

## A brushed brass rail and a short side-colour inlay establish the header
## rather than colouring its full border. All elements stay inside the rect.
static func plate(canvas: CanvasItem, r: Rect2, fill: Color, accent: Color, emphasize: bool = false) -> void:
	if r.size.x < 2.0 or r.size.y < 2.0:
		return
	var long_ribbon := r.size.x >= 12.0 * r.size.y
	var fade := minf(r.size.x * 0.19, 84.0) if long_ribbon else minf(r.size.x * 0.12, 17.0)
	var tone := INK.lerp(fill, 0.32)
	tone.a = clampf(fill.a * (0.78 if long_ribbon else 0.87), 0.0, 0.91)
	_ribbon(canvas, r, tone, fade, 0.10 if long_ribbon else 0.52)
	if r.size.x < 24.0 or r.size.y < 8.0:
		return
	var inset := fade if long_ribbon else minf(5.0, fade)
	var span := r.size.x - 2.0 * inset
	var y := r.position.y
	# Rects rather than centered strokes: never paint outside the layout.
	canvas.draw_rect(Rect2(r.position.x + inset, y, span, 1.0), Color(EDGE, 0.44 if emphasize else 0.22))
	if emphasize:
		var bead := minf(span * 0.18, 19.0)
		var pin := Color(accent.lerp(PARCHMENT, 0.22), 0.91)
		if long_ribbon:
			# One small warm glint on a long band, not two bright corners.
			canvas.draw_rect(Rect2(r.get_center().x - bead * 0.5, y, bead, 1.0), pin)
		else:
			canvas.draw_rect(Rect2(r.position.x + inset, y, bead, 1.0), pin)

## For actor names: no perimeter, no floor shadow and no outer pixels.
## The two small inner corners appear on deliberate selection only.
static func nameplate(canvas: CanvasItem, bounds: Rect2, accent: Color, selected: bool = false) -> void:
	if bounds.size.x < 2.0 or bounds.size.y < 2.0:
		return
	var tone := Color(0.047, 0.073, 0.093, 0.84 if selected else 0.78)
	_ribbon(canvas, bounds, tone, minf(12.0, bounds.size.x * 0.105), 0.20)
	if selected and bounds.size.x >= 24 and bounds.size.y >= 8:
		var pin := Color(accent.lerp(PARCHMENT, 0.23), 0.95)
		for edge in [bounds.position.x + 3.0, bounds.end.x - 8.0]:
			canvas.draw_rect(Rect2(edge, bounds.position.y + 1.0, 5.0, 1.0), pin)

static func name_color(vip_level: int, has_rank: bool, alive: bool = true) -> Color:
	if not alive:
		return INACTIVE
	if vip_level > 0:
		return VIP_GOLD
	return RANK_IVORY if has_rank else SILVER

## Same face for measurement and rendering; no two-pixel halo on small type.
## Emphasis is for text directly on moving art, not every number in a card.
static func text(canvas: CanvasItem, font: Font, pos: Vector2, value: String, align: HorizontalAlignment,
		width: float, px: int, color: Color, emphasis: bool = false) -> void:
	if font == null or value.is_empty():
		return
	if emphasis:
		canvas.draw_string_outline(font, pos, value, align, width, px, 1, SHADOW)
	else:
		canvas.draw_string(font, pos + Vector2(0, 1), value, align, width, px, SHADOW)
	canvas.draw_string(font, pos, value, align, width, px, color)

## Real HP and shielding are independent. Saturation is reserved for the live
## health; the fine ice inlay occupies the top of the SAME measured bar, never
## the neighbouring text or fighter. A 2 px health bar keeps 1 px of HP visible.
static func health(canvas: CanvasItem, r: Rect2, ratio: float, accent: Color, shield_ratio: float = 0.0) -> void:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return
	canvas.draw_rect(r, Color("#243039"))
	var hp_w := r.size.x * clampf(ratio, 0.0, 1.0)
	if hp_w > 0.0:
		var metal := accent.lerp(INK, 0.17)
		canvas.draw_rect(Rect2(r.position, Vector2(hp_w, r.size.y)), metal)
		if r.size.y >= 3.0:
			canvas.draw_rect(Rect2(r.position, Vector2(hp_w, 1.0)), accent.lerp(PARCHMENT, 0.20))
	if shield_ratio > 0.0:
		var sh := minf(2.0, r.size.y * 0.5) if r.size.y >= 5.0 else r.size.y * 0.5
		canvas.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(shield_ratio, 0.0, 1.0), sh)), SHIELD)

static func result_style(accent: Color, padding: int = 10) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(INK, 0.94)
	st.border_color = Color(EDGE.lerp(accent, 0.34), 0.85)
	st.border_width_top = 2
	st.border_width_bottom = 1
	st.set_corner_radius_all(3)
	st.content_margin_left = padding
	st.content_margin_right = padding
	st.content_margin_top = padding
	st.content_margin_bottom = padding
	st.shadow_color = Color(0.01, 0.018, 0.025, 0.30)
	st.shadow_size = 3
	st.shadow_offset = Vector2(0, 1)
	return st
