extends Node3D

const MapData = preload("res://scripts/map_data.gd")

const TERRAIN_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform sampler2D splat : source_color, filter_linear;
uniform sampler2D tex_grass : source_color, repeat_enable, hint_default_white;
uniform sampler2D tex_path : source_color, repeat_enable, hint_default_white;
uniform sampler2D tex_sand : source_color, repeat_enable, hint_default_white;
uniform sampler2D tex_stone : source_color, repeat_enable, hint_default_white;
uniform float map_size = 960.0;
uniform float tile = 0.25;
varying vec3 wpos;
varying vec3 wnormal;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 uv = wpos.xz / map_size + 0.5;
	vec4 w = texture(splat, uv);
	float n = vnoise(wpos.xz * 0.35) * 0.6 + vnoise(wpos.xz * 1.7) * 0.4;
	vec2 t = wpos.xz * tile;
	vec2 t2 = wpos.xz * tile * 0.23 + 0.37;
	vec3 g = texture(tex_grass, t).rgb * texture(tex_grass, t2).rgb * 1.9;
	vec3 c = texture(tex_path, t).rgb * texture(tex_path, t2).rgb * 1.9;
	vec3 s = texture(tex_stone, t).rgb * texture(tex_stone, t2).rgb * 1.9;
	float cl = dot(c, vec3(0.33));
	vec3 grass = g * (0.8 + 0.4 * n);
	vec3 path = vec3(0.82, 0.79, 0.72) * clamp(pow(cl / 0.45, 1.3), 0.7, 1.15) * (0.94 + 0.12 * n);
	vec3 sand = vec3(cl) * vec3(1.75, 1.5, 1.05) * (0.9 + 0.2 * n);
	vec3 stone = vec3(0.86, 0.83, 0.78) * clamp(pow(dot(s, vec3(0.33)) / 0.45, 1.3), 0.7, 1.15) * (0.94 + 0.12 * n);
	float total = max(w.r + w.g + w.b + w.a, 0.001);
	vec3 ground = (grass * w.r + path * w.g + sand * w.b + stone * w.a) / total;
	float slope = 1.0 - wnormal.y;
	float rock_amount = smoothstep(0.14, 0.3, slope + n * 0.05);
	vec2 cliff_uv = vec2(wpos.x + wpos.z, wpos.y) * tile;
	vec3 rock_side = texture(tex_stone, cliff_uv).rgb * texture(tex_stone, cliff_uv * 0.23 + 0.11).rgb * 1.9;
	vec3 rock = mix(s, rock_side, smoothstep(0.3, 0.55, slope)) * vec3(0.62, 0.6, 0.58) * (0.8 + 0.4 * n);
	float snow_amount = smoothstep(46.0, 50.0, wpos.y + n * 3.0) * (1.0 - smoothstep(0.3, 0.5, slope));
	ground = mix(ground, rock, rock_amount);
	ground = mix(ground, vec3(0.92, 0.94, 0.97), snow_amount);
	ALBEDO = ground;
	ROUGHNESS = 0.9;
}
"""

const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx;
void fragment() {
	float wave = sin(TIME * 0.8 + VERTEX.x * 0.05) * 0.5 + 0.5;
	ALBEDO = mix(vec3(0.05, 0.28, 0.5), vec3(0.1, 0.42, 0.62), wave * 0.4);
	ALPHA = 1.0;
	ROUGHNESS = 0.1;
	METALLIC = 0.2;
}
"""

var water_mask: Image
var cells := 0
var verts := 0
var heights := PackedFloat32Array()


func build() -> void:
	water_mask = (load("res://assets/mapa/agua.png") as Texture2D).get_image()
	cells = water_mask.get_width()
	verts = cells + 1
	_load_heights()
	_build_mesh(heights, verts)
	_build_collision(heights, verts)
	_build_water_walls()
	_build_sea()


# altura.png (gerada por tools/gerar_relevo.py): 16 bits em R (alto) e G (baixo).
func _load_heights() -> void:
	var image := (load("res://assets/mapa/altura.png") as Texture2D).get_image()
	heights.resize(verts * verts)
	for j in range(verts):
		for i in range(verts):
			var c := image.get_pixel(i, j)
			var encoded := int(round(c.r * 255.0)) * 256 + int(round(c.g * 255.0))
			heights[j * verts + i] = MapData.ALT_MIN + float(encoded) / 65535.0 * MapData.ALT_RANGE


# Altura do terreno em (x, z) do mundo, por interpolação bilinear da grade.
func height_at(x: float, z: float) -> float:
	var fx := clampf(x / MapData.WATER_CELL + cells / 2.0, 0.0, float(cells))
	var fz := clampf(z / MapData.WATER_CELL + cells / 2.0, 0.0, float(cells))
	var i := mini(int(fx), cells - 1)
	var j := mini(int(fz), cells - 1)
	var tx := fx - i
	var tz := fz - j
	var h00 := heights[j * verts + i]
	var h10 := heights[j * verts + i + 1]
	var h01 := heights[(j + 1) * verts + i]
	var h11 := heights[(j + 1) * verts + i + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func _is_water(cx: int, cy: int) -> bool:
	if cx < 0 or cy < 0 or cx >= cells or cy >= cells:
		return true
	return water_mask.get_pixel(cx, cy).r > 0.5


func _all_water(i: int, j: int) -> bool:
	return _is_water(i - 1, j - 1) and _is_water(i, j - 1) and _is_water(i - 1, j) and _is_water(i, j)


func _build_mesh(heights: PackedFloat32Array, verts: int) -> void:
	var half := cells / 2
	var positions := PackedVector3Array()
	positions.resize(verts * verts)
	for j in range(verts):
		for i in range(verts):
			positions[j * verts + i] = Vector3((i - half) * MapData.WATER_CELL, heights[j * verts + i], (j - half) * MapData.WATER_CELL)
	var normals := PackedVector3Array()
	normals.resize(verts * verts)
	for j in range(verts):
		for i in range(verts):
			var hl := heights[j * verts + maxi(i - 1, 0)]
			var hr := heights[j * verts + mini(i + 1, verts - 1)]
			var hd := heights[maxi(j - 1, 0) * verts + i]
			var hu := heights[mini(j + 1, verts - 1) * verts + i]
			normals[j * verts + i] = Vector3(hl - hr, 2.0 * MapData.WATER_CELL, hd - hu).normalized()
	var indices := PackedInt32Array()
	for j in range(cells):
		for i in range(cells):
			var a := j * verts + i
			var b := a + 1
			var c := a + verts
			var d := c + 1
			indices.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var shader := Shader.new()
	shader.code = TERRAIN_SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("splat", load("res://assets/mapa/splat.png"))
	material.set_shader_parameter("tex_grass", load("res://assets/mapa/texturas/grama.jpg"))
	material.set_shader_parameter("tex_path", load("res://assets/mapa/texturas/cascalho.jpg"))
	material.set_shader_parameter("tex_stone", load("res://assets/mapa/texturas/pedra.jpg"))
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.name = "TerrenoMesh"
	instance.mesh = mesh
	add_child(instance)


func _build_collision(heights: PackedFloat32Array, verts: int) -> void:
	var body := StaticBody3D.new()
	body.name = "Terreno"
	var shape := HeightMapShape3D.new()
	shape.map_width = verts
	shape.map_depth = verts
	shape.map_data = heights
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.scale = Vector3(MapData.WATER_CELL, 1.0, MapData.WATER_CELL)
	body.add_child(collision)
	add_child(body)


# Paredes invisíveis na borda terra/água: o mar e o rio não podem ser atravessados.
func _build_water_walls() -> void:
	var half := cells / 2
	var faces := PackedVector3Array()
	var y0 := -3.0
	var y1 := 8.0
	for cy in range(-1, cells + 1):
		for cx in range(-1, cells + 1):
			var here := _is_water(cx, cy)
			if cx < cells and not (here == _is_water(cx + 1, cy)):
				var x := (cx + 1 - half) * MapData.WATER_CELL
				var z0 := (cy - half) * MapData.WATER_CELL
				var z1 := z0 + MapData.WATER_CELL
				faces.append_array([Vector3(x, y0, z0), Vector3(x, y1, z0), Vector3(x, y0, z1), Vector3(x, y1, z0), Vector3(x, y1, z1), Vector3(x, y0, z1)])
			if cy < cells and not (here == _is_water(cx, cy + 1)):
				var z := (cy + 1 - half) * MapData.WATER_CELL
				var x0 := (cx - half) * MapData.WATER_CELL
				var x1 := x0 + MapData.WATER_CELL
				faces.append_array([Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x0, y1, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z)])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	body.name = "ParedesDeAgua"
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


func _build_sea() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000, 4000)
	var shader := Shader.new()
	shader.code = WATER_SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	var sea := MeshInstance3D.new()
	sea.name = "Mar"
	sea.mesh = plane
	sea.material_override = material
	sea.position.y = -1.2
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
