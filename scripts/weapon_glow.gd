extends RefCounted
## One exact weapon mask, shared geometry with Art. No additional weapon sprite,
## no glow on body stats or a face-only portrait. Ordinary combat can pulse;
## mass combat uses the same cached shader material without per-unit tweens.
const Art = preload("res://scripts/art.gd")
const Visual = preload("res://scripts/weapon_upgrade_visual.gd")
const CACHE_LIMIT := 96
static var _cache: Dictionary = {}
static var _order: Array[String] = []
static var _materials: Dictionary = {}
static var _shader: Shader

static func level(actor: Variant) -> int:
	return Visual.level(actor)

static func _get_shader() -> Shader:
	if _shader != null: return _shader
	_shader=Shader.new()
	_shader.code="""shader_type canvas_item;
render_mode unshaded, blend_add;
uniform vec4 glow_tint : source_color;
uniform float intensity = 0.4;
uniform float radius = 1.0;
uniform bool pulse_enabled = false;
uniform int glow_rank = 4;
varying vec4 glow_modulate;
void vertex() { glow_modulate = COLOR; }
void fragment() {
  float center = texture(TEXTURE, UV).a;
  vec2 stepv = TEXTURE_PIXEL_SIZE * radius;
  float inner = 0.0;
  float outer = 0.0;
  int count = pulse_enabled ? 16 : 8;
  for (int i=0; i<16; i++) {
    if (i>=count) { break; }
    float a = float(i) * 6.283185307 / float(count);
    vec2 d = vec2(cos(a),sin(a))*stepv;
    inner += texture(TEXTURE, clamp(UV+d, vec2(0.0), vec2(1.0))).a/float(count);
    outer += texture(TEXTURE, clamp(UV+2.0*d, vec2(0.0), vec2(1.0))).a/float(count);
  }
  float local_alpha = clamp(intensity * (center*.28 + inner*.52 + outer*.38), 0.0, .94);
  float wave = pulse_enabled ? (glow_rank>=9 ? .84+.16*sin(TIME*4.4) : .92+.08*sin(TIME*3.0)) : 1.0;
  vec3 tint = glow_tint.rgb;
  // Sparse drifting sparks, restricted to the real blade halo. No per-unit
  // particle systems and no sparks in mass/LOD. The base art remains intact.
  if (pulse_enabled && glow_rank>=9 && inner+outer>.06 && center<.35) {
    vec2 grid = UV * 38.0 + vec2(0.0, TIME * 1.7);
    float chance = fract(sin(dot(floor(grid),vec2(12.9898,78.233)))*43758.5453);
    float spark = max(0.0,1.0-length((fract(grid)-vec2(.5))*vec2(5.5,2.1)));
    if (chance>.974) { local_alpha = min(.98,local_alpha+spark*.8); tint=mix(tint,vec3(1.0,.62,.22),spark*.68); }
  }
  COLOR=vec4(tint, local_alpha*wave*glow_modulate.a);
}
"""
	return _shader

static func _material(n:int,size:int,pulse:bool)->ShaderMaterial:
	var key:="%d_%d_%s"%[n,size,pulse]
	if _materials.has(key):return _materials[key]
	var style:=Visual.style(n)
	var m:=ShaderMaterial.new();m.shader=_get_shader()
	m.set_shader_parameter("glow_tint",style.color)
	m.set_shader_parameter("intensity",style.intensity)
	m.set_shader_parameter("radius",maxf(.75,float(style.radius)*float(size)/144.0))
	m.set_shader_parameter("pulse_enabled",pulse)
	m.set_shader_parameter("glow_rank",n)
	if _materials.size()>=CACHE_LIMIT:_materials.erase(_materials.keys()[0])
	_materials[key]=m
	return m

static func attach(sprite:Sprite2D,actor:Variant,size:int,skin:int=0,pose:String="idle",pulse:bool=true)->void:
	if not is_instance_valid(sprite):return
	var overlay:Sprite2D=sprite.get_node_or_null("RealWeaponGlow")
	var n:=level(actor)
	var mask:Texture2D=Art.weapon_mask(actor,size,skin,pose) if n>=4 else null
	if mask==null:
		if is_instance_valid(overlay):overlay.visible=false;overlay.texture=null
		return
	if not is_instance_valid(overlay):
		overlay=Sprite2D.new();overlay.name="RealWeaponGlow";sprite.add_child(overlay)
		overlay.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		overlay.z_index=1
	overlay.texture=mask;overlay.centered=sprite.centered;overlay.offset=sprite.offset
	overlay.flip_h=sprite.flip_h;overlay.flip_v=sprite.flip_v;overlay.material=_material(n,size,pulse)
	overlay.set_meta("weapon_upgrade",n);overlay.visible=true

static func _sample(alpha:Image,x:int,y:int)->float:
	if x<0 or y<0 or x>=alpha.get_width() or y>=alpha.get_height():return 0.0
	return alpha.get_pixel(x,y).a

## Cached deterministic raster counterpart for TextureRect hero/profile/arena.
## Compositing only touches the bounded, exact mask plus its narrow halo.
static func hero(actor:Variant,size:int=520,skin:int=0)->Texture2D:
	var original:Texture2D=Art.normalized_hero(actor,size,skin)
	var n:=level(actor)
	if n<4 or original==null:return original
	var mask:Texture2D=Art.weapon_mask(actor,size,skin)
	if mask==null or mask.get_size()!=original.get_size():return original
	var key:="%d_%d_%d"%[original.get_instance_id(),mask.get_instance_id(),n]
	if _cache.has(key):return _cache[key]
	var out:Image=original.get_image();var alpha:Image=mask.get_image()
	if out==null or alpha==null or out.is_empty() or alpha.is_empty():return original
	# The headless texture backend may expose its shared Image reference. Never
	# mutate Art's cached base or mask, including across upgrade levels.
	out=out.duplicate();alpha=alpha.duplicate()
	if out.is_compressed():out.decompress()
	if alpha.is_compressed():alpha.decompress()
	out.convert(Image.FORMAT_RGBA8);alpha.convert(Image.FORMAT_RGBA8)
	var style:=Visual.style(n);var tint:Color=style.color
	var radius:=maxi(1,roundi(float(style.radius)*float(size)/144.0))
	var area:=alpha.get_used_rect().grow(radius*2).intersection(Rect2i(Vector2i.ZERO,alpha.get_size()))
	var offsets:Array[Vector2i]=[];var outer_offsets:Array[Vector2i]=[]
	for j in range(16):
		var angle:=float(j)*TAU/16.0;var vector:=Vector2(cos(angle),sin(angle))
		offsets.append(Vector2i(roundi(vector.x*radius),roundi(vector.y*radius)))
		outer_offsets.append(Vector2i(roundi(vector.x*radius*2),roundi(vector.y*radius*2)))
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var center:=_sample(alpha,x,y);var inner:=0.0;var outer:=0.0
			for j in offsets.size():
				var d:=offsets[j];var od:=outer_offsets[j]
				inner+=_sample(alpha,x+d.x,y+d.y)/16.0
				outer+=_sample(alpha,x+od.x,y+od.y)/16.0
			var a:float=clampf(float(style.intensity)*(center*.28+inner*.52+outer*.38),0.0,.94)
			if a<=.001:continue
			var old:=out.get_pixel(x,y)
			var new_alpha:=maxf(old.a,a)
			var col:=Color(clampf(old.r*old.a+tint.r*a,0.0,new_alpha)/new_alpha,clampf(old.g*old.a+tint.g*a,0.0,new_alpha)/new_alpha,clampf(old.b*old.a+tint.b*a,0.0,new_alpha)/new_alpha,new_alpha)
			out.set_pixel(x,y,col)
	var baked:=ImageTexture.create_from_image(out)
	_cache[key]=baked;_order.append(key)
	if _order.size()>CACHE_LIMIT:_cache.erase(_order.pop_front())
	return baked
