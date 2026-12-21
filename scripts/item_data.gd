extends RefCounted

# Catálogo de itens. Para adicionar um item, inclua uma entrada em ITEMS com
# o ícone (PNG) e, para equipamentos visíveis, o modelo (GLB).

const DEFAULT_WEAPON := "espada_madeira"

const ITEMS := {
	"espada_madeira": {
		"name": "Espada de Madeira",
		"kind": "weapon",
		"required_level": 0,
		"attack": Vector2i(15, 20),
		"magic_attack": Vector2i(10, 15),
		"classes": ["Guerreiro", "Ninja", "Bruxo"],
		"icon": "res://assets/icons/items/espada_madeira.png",
		"model": "res://assets/models/items/espada_madeira.glb",
		# Posição do cabo no modelo, relativa ao centro (para encaixar na mão).
		"model_scale": 0.55,
		"grip_offset": Vector3(0.0, 0.32, 0.0),
	},
}


static func get_item(item_id: String) -> Dictionary:
	return ITEMS.get(item_id, {})


static func item_name(item_id: String, refine_level := 0) -> String:
	return "%s +%d" % [ITEMS[item_id]["name"], refine_level]


static func can_equip(item_id: String, class_name_key: String) -> bool:
	return ITEMS.has(item_id) and ITEMS[item_id]["classes"].has(class_name_key)


static func get_icon(item_id: String) -> Texture2D:
	if not ITEMS.has(item_id):
		return null
	return load(ITEMS[item_id]["icon"]) as Texture2D


# Instancia o modelo com o cabo na origem do nó retornado.
static func create_model(item_id: String) -> Node3D:
	var data := get_item(item_id)
	var holder := Node3D.new()
	holder.name = "Grip"
	var model := (load(data["model"]) as PackedScene).instantiate() as Node3D
	model.name = "Model"
	model.scale = Vector3.ONE * float(data["model_scale"])
	model.position = data["grip_offset"]
	holder.add_child(model)
	return holder


# Tooltip com as informações do item.
static func describe(item_id: String, refine_level := 0) -> String:
	var data := get_item(item_id)
	var attack: Vector2i = data["attack"]
	var magic: Vector2i = data["magic_attack"]
	return "%s\nNível necessário: %d\nAtaque: %d–%d\nAtaque mágico: %d–%d\nClasses: %s" % [
		item_name(item_id, refine_level), data["required_level"], attack.x, attack.y,
		magic.x, magic.y, ", ".join(data["classes"]),
	]


# Tamanho no armazenamento (colunas, linhas). A arma ocupa 2 espaços na vertical.
static func slot_size(item_kind: String) -> Vector2i:
	return Vector2i(1, 2) if item_kind == "weapon" else Vector2i(1, 1)


static func slot_cells(item_kind: String) -> int:
	var size := slot_size(item_kind)
	return size.x * size.y
