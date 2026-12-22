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
uniform vec2 map_size = vec2(960.0, 1280.0);
uniform sampler2D forest : filter_linear;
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
	float forest_amount = texture(forest, uv).r;
	vec4 w = texture(splat, uv);
	float n = vnoise(wpos.xz * 0.35) * 0.6 + vnoise(wpos.xz * 1.7) * 0.4;
	vec2 t = wpos.xz * tile;
	vec2 t2 = wpos.xz * tile * 0.23 + 0.37;
	vec3 g = texture(tex_grass, t).rgb * texture(tex_grass, t2).rgb * 1.9;
	vec3 c = texture(tex_path, t).rgb * texture(tex_path, t2).rgb * 1.9;
	vec3 s = texture(tex_stone, t).rgb * texture(tex_stone, t2).rgb * 1.9;
	float cl = dot(c, vec3(0.33));
	vec3 grass = g * (0.8 + 0.4 * n) * mix(vec3(1.0), vec3(0.62, 0.72, 0.5), clamp(forest_amount * 1.6, 0.0, 1.0));
	vec3 path = vec3(0.68, 0.55, 0.38) * clamp(pow(cl / 0.45, 1.3), 0.7, 1.15) * (0.94 + 0.12 * n);
	vec3 sand = vec3(cl) * vec3(1.75, 1.5, 1.05) * (0.9 + 0.2 * n);
	vec3 stone = vec3(0.86, 0.83, 0.78) * clamp(pow(dot(s, vec3(0.33)) / 0.45, 1.3), 0.7, 1.15) * (0.94 + 0.12 * n);
	float total = max(w.r + w.g + w.b + w.a, 0.001);
	vec3 ground = (grass * w.r + path * w.g + sand * w.b + stone * w.a) / total;
	float slope = 1.0 - wnormal.y;
	float rock_amount = max(smoothstep(0.14, 0.3, slope + n * 0.05), smoothstep(16.0, 26.0, wpos.y + n * 4.0));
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

const TREE_CHUNK := 160.0
const TREE_VISIBLE_RANGE := 320.0
const TREES_PER_CELL := 1.5

var water_mask: Image
var cells_x := 0
var cells_z := 0
var verts_x := 0
var verts_z := 0
var heights := PackedFloat32Array()


func build() -> void:
	water_mask = (load("res://assets/mapa/agua.png") as Texture2D).get_image()
	cells_x = water_mask.get_width()
	cells_z = water_mask.get_height()
	verts_x = cells_x + 1
	verts_z = cells_z + 1
	_load_heights()
	_build_mesh()
	_build_collision()
	_build_water_walls()
	_build_sea()
	_build_bridges()
	_build_trees()


# altura.png (gerada por tools/gerar_relevo.py): 16 bits em R (alto) e G (baixo).
func _load_heights() -> void:
	var image := (load("res://assets/mapa/altura.png") as Texture2D).get_image()
	heights.resize(verts_x * verts_z)
	for j in range(verts_z):
		for i in range(verts_x):
			var c := image.get_pixel(i, j)
			var encoded := int(round(c.r * 255.0)) * 256 + int(round(c.g * 255.0))
			heights[j * verts_x + i] = MapData.ALT_MIN + float(encoded) / 65535.0 * MapData.ALT_RANGE


# Altura do terreno em (x, z) do mundo, por interpolação bilinear da grade.
func height_at(x: float, z: float) -> float:
	var fx := clampf(x / MapData.WATER_CELL + cells_x / 2.0, 0.0, float(cells_x))
	var fz := clampf(z / MapData.WATER_CELL + cells_z / 2.0, 0.0, float(cells_z))
	var i := mini(int(fx), cells_x - 1)
	var j := mini(int(fz), cells_z - 1)
	var tx := fx - i
	var tz := fz - j
	var h00 := heights[j * verts_x + i]
	var h10 := heights[j * verts_x + i + 1]
	var h01 := heights[(j + 1) * verts_x + i]
	var h11 := heights[(j + 1) * verts_x + i + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func _is_water(cx: int, cy: int) -> bool:
	if cx < 0 or cy < 0 or cx >= cells_x or cy >= cells_z:
		return true
	return water_mask.get_pixel(cx, cy).r > 0.5


func _build_mesh() -> void:
	var half_x := cells_x / 2
	var half_z := cells_z / 2
	var positions := PackedVector3Array()
	positions.resize(verts_x * verts_z)
	for j in range(verts_z):
		for i in range(verts_x):
			positions[j * verts_x + i] = Vector3((i - half_x) * MapData.WATER_CELL, heights[j * verts_x + i], (j - half_z) * MapData.WATER_CELL)
	var normals := PackedVector3Array()
	normals.resize(verts_x * verts_z)
	for j in range(verts_z):
		for i in range(verts_x):
			var hl := heights[j * verts_x + maxi(i - 1, 0)]
			var hr := heights[j * verts_x + mini(i + 1, verts_x - 1)]
			var hd := heights[maxi(j - 1, 0) * verts_x + i]
			var hu := heights[mini(j + 1, verts_z - 1) * verts_x + i]
			normals[j * verts_x + i] = Vector3(hl - hr, 2.0 * MapData.WATER_CELL, hd - hu).normalized()
	var indices := PackedInt32Array()
	for j in range(cells_z):
		for i in range(cells_x):
			var a := j * verts_x + i
			var b := a + 1
			var c := a + verts_x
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
	material.set_shader_parameter("map_size", MapData.MAP_SIZE)
	material.set_shader_parameter("splat", load("res://assets/mapa/splat.png"))
	material.set_shader_parameter("forest", load("res://assets/mapa/floresta.png"))
	material.set_shader_parameter("tex_grass", load("res://assets/mapa/texturas/grama.jpg"))
	material.set_shader_parameter("tex_path", load("res://assets/mapa/texturas/cascalho.jpg"))
	material.set_shader_parameter("tex_stone", load("res://assets/mapa/texturas/pedra.jpg"))
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.name = "TerrenoMesh"
	instance.mesh = mesh
	add_child(instance)


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Terreno"
	var shape := HeightMapShape3D.new()
	shape.map_width = verts_x
	shape.map_depth = verts_z
	shape.map_data = heights
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.scale = Vector3(MapData.WATER_CELL, 1.0, MapData.WATER_CELL)
	body.add_child(collision)
	add_child(body)


# Paredes invisíveis na borda terra/água: o mar e os rios só são cruzados pelas pontes.
func _build_water_walls() -> void:
	var half_x := cells_x / 2
	var half_z := cells_z / 2
	var faces := PackedVector3Array()
	var y0 := -3.0
	var y1 := 8.0
	for cy in range(-1, cells_z + 1):
		for cx in range(-1, cells_x + 1):
			var here := _is_water(cx, cy)
			if cx < cells_x and not (here == _is_water(cx + 1, cy)):
				var x := (cx + 1 - half_x) * MapData.WATER_CELL
				var z0 := (cy - half_z) * MapData.WATER_CELL
				var z1 := z0 + MapData.WATER_CELL
				faces.append_array([Vector3(x, y0, z0), Vector3(x, y1, z0), Vector3(x, y0, z1), Vector3(x, y1, z0), Vector3(x, y1, z1), Vector3(x, y0, z1)])
			if cy < cells_z and not (here == _is_water(cx, cy + 1)):
				var z := (cy + 1 - half_z) * MapData.WATER_CELL
				var x0 := (cx - half_x) * MapData.WATER_CELL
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


# Tabuleiro de madeira e guarda-corpos sobre o trecho elevado do terreno (a colisão é do relevo).
func _build_bridges() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.29, 0.17)
	wood.roughness = 0.95
	var root := Node3D.new()
	root.name = "Pontes"
	add_child(root)
	for bridge in MapData.BRIDGES:
		var a: Vector3 = MapData.px_to_world(bridge[0])
		var b: Vector3 = MapData.px_to_world(bridge[1])
		var length := a.distance_to(b)
		var mid := (a + b) * 0.5
		var node := Node3D.new()
		node.position = Vector3(mid.x, MapData.BRIDGE_DECK_HEIGHT + 0.12, mid.z)
		node.rotation.y = atan2(-(b.z - a.z), b.x - a.x)
		root.add_child(node)
		var deck := MeshInstance3D.new()
		var deck_mesh := BoxMesh.new()
		deck_mesh.size = Vector3(length, 0.25, 6.0)
		deck_mesh.material = wood
		deck.mesh = deck_mesh
		node.add_child(deck)
		for side in [-1.0, 1.0]:
			var rail := MeshInstance3D.new()
			var rail_mesh := BoxMesh.new()
			rail_mesh.size = Vector3(length, 0.18, 0.18)
			rail_mesh.material = wood
			rail.mesh = rail_mesh
			rail.position = Vector3(0.0, 1.0, side * 2.9)
			node.add_child(rail)
			for k in range(int(length / 5.0) + 1):
				var post := MeshInstance3D.new()
				var post_mesh := BoxMesh.new()
				post_mesh.size = Vector3(0.25, 1.1, 0.25)
				post_mesh.material = wood
				post.mesh = post_mesh
				post.position = Vector3(-length * 0.5 + minf(k * 5.0, length), 0.5, side * 2.9)
				node.add_child(post)


# Árvores a partir de assets/mapa/floresta.png (densidade por célula de 4 m), em MultiMeshes por bloco.
func _build_trees() -> void:
	var density := (load("res://assets/mapa/floresta.png") as Texture2D).get_image()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var chunks := {}
	for j in range(cells_z):
		for i in range(cells_x):
			var d := density.get_pixel(i, j).r
			if d < 0.04:
				continue
			var count := int(d * TREES_PER_CELL)
			if rng.randf() < d * TREES_PER_CELL - count:
				count += 1
			for t in range(count):
				var x := (i - cells_x / 2 + rng.randf()) * MapData.WATER_CELL
				var z := (j - cells_z / 2 + rng.randf()) * MapData.WATER_CELL
				var y := height_at(x, z)
				if y < 0.0 or y > 38.0:
					continue
				var key := Vector2i(floori(x / TREE_CHUNK), floori(z / TREE_CHUNK))
				if not chunks.has(key):
					chunks[key] = []
				var scale_factor := rng.randf_range(0.8, 1.5)
				var tree_basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale_factor)
				chunks[key].append(Transform3D(tree_basis, Vector3(x, y - 0.2, z)))
	var tree_mesh := _make_tree_mesh()
	var root := Node3D.new()
	root.name = "Arvores"
	add_child(root)
	for key in chunks:
		var transforms: Array = chunks[key]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = tree_mesh
		multimesh.instance_count = transforms.size()
		for n in range(transforms.size()):
			multimesh.set_instance_transform(n, transforms[n])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.visibility_range_end = TREE_VISIBLE_RANGE
		root.add_child(instance)


# Pinheiro simples: tronco e duas copas cônicas, com cores por vértice.
func _make_tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cone(st, 0.0, 2.2, 0.28, 0.2, Color(0.33, 0.22, 0.13), 5)
	_add_cone(st, 1.6, 4.2, 2.0, 0.0, Color(0.13, 0.33, 0.16), 7)
	_add_cone(st, 3.4, 4.0, 1.5, 0.0, Color(0.16, 0.4, 0.19), 7)
	st.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	var mesh := st.commit()
	mesh.surface_set_material(0, material)
	return mesh


func _add_cone(st: SurfaceTool, base_y: float, height: float, base_radius: float, top_radius: float, color: Color, sides: int) -> void:
	for k in range(sides):
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var b0 := Vector3(cos(a0) * base_radius, base_y, sin(a0) * base_radius)
		var b1 := Vector3(cos(a1) * base_radius, base_y, sin(a1) * base_radius)
		var t0 := Vector3(cos(a0) * top_radius, base_y + height, sin(a0) * top_radius)
		var t1 := Vector3(cos(a1) * top_radius, base_y + height, sin(a1) * top_radius)
		for v in [b0, b1, t0, b1, t1, t0]:
			st.set_color(color)
			st.add_vertex(v)
