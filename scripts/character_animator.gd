extends RefCounted

# Controla as animações do modelo da classe (AnimationPlayer importado do GLB).
# Cada classe informa os nomes das animações em um dicionário de configuração.

const NINJA := {
	"idle": "Walking", # sem animação de parado: usa o primeiro quadro
	"idle_static": true,
	"walk": "Walking",
	"run": "Running",
	"attack": "Ninja_atack",
	"attack_bow": "Archery_Shot_3",
	"attack_length": 0.6, # só o primeiro golpe do combo
	"loops": ["Walking", "Running", "Correndo_com_adaga"],
}
const BRUXO := {
	"idle": "Shura_parado",
	"idle_static": false,
	"walk": "Walking",
	"run": "Running",
	"attack": "Combo_shura_pronto",
	"attack_bow": "",
	"attack_length": 1.8,
	"loops": ["Walking", "Running", "Shura_parado"],
}
const MAGO := {
	"idle": "Mago_parado_com_leque",
	"idle_static": false,
	"walk": "Walking",
	"run": "Running",
	"attack": "mago_ataque_",
	"attack_bow": "",
	"attack_length": 1.5,
	"loops": ["Walking", "Running", "Mago_parado_com_leque"],
}
const RUN_SPEED_THRESHOLD := 4.0
const BLEND_TIME := 0.12

var config: Dictionary
var animation_player: AnimationPlayer
var state := ""
var attack_time_left := 0.0


static func prepare(model: Node, loops: Array) -> AnimationPlayer:
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null:
		return null
	var library := player.get_animation_library(&"")
	for animation_name in library.get_animation_list():
		var animation := library.get_animation(animation_name)
		animation.loop_mode = Animation.LOOP_LINEAR if loops.has(String(animation_name)) else Animation.LOOP_NONE
		_lock_root_motion(animation)
	return player


# Mantém o corpo parado no lugar: preserva só a altura dos quadris.
static func _lock_root_motion(animation: Animation) -> void:
	for track in animation.get_track_count():
		if animation.track_get_type(track) != Animation.TYPE_POSITION_3D:
			continue
		if not str(animation.track_get_path(track)).ends_with("Hips"):
			continue
		var count := animation.track_get_key_count(track)
		if count == 0:
			continue
		var first: Vector3 = animation.track_get_key_value(track, 0)
		for key in count:
			var value: Vector3 = animation.track_get_key_value(track, key)
			animation.track_set_key_value(track, key, Vector3(first.x, value.y, first.z))


static func pose_idle(model: Node, settings: Dictionary) -> void:
	var player := prepare(model, settings["loops"])
	if player == null or not player.has_animation(settings["idle"]):
		return
	player.play(settings["idle"])
	if settings["idle_static"]:
		player.seek(0.0, true)
		player.pause()


func setup(model: Node, settings: Dictionary) -> void:
	config = settings
	animation_player = prepare(model, settings["loops"])


func is_ready() -> bool:
	return animation_player != null


func play_attack(bow: bool, speed_scale: float) -> void:
	if animation_player == null:
		return
	var animation_name: String = config["attack_bow"] if bow and config["attack_bow"] != "" else config["attack"]
	if not animation_player.has_animation(animation_name):
		return
	var length := animation_player.get_animation(animation_name).length
	if animation_name == config["attack"]:
		length = minf(length, config["attack_length"])
	var scale := maxf(speed_scale, 0.1)
	animation_player.speed_scale = scale
	animation_player.play(animation_name, BLEND_TIME)
	attack_time_left = length / scale
	state = "attack"


func update(delta: float, horizontal_speed: float) -> void:
	if animation_player == null:
		return
	if attack_time_left > 0.0:
		attack_time_left -= delta
		return
	if horizontal_speed < 0.5:
		if state != "idle":
			state = "idle"
			animation_player.speed_scale = 1.0
			animation_player.play(config["idle"], BLEND_TIME)
			if config["idle_static"]:
				animation_player.seek(0.0, true)
				animation_player.pause()
		return
	var running := horizontal_speed >= RUN_SPEED_THRESHOLD
	var wanted := "run" if running else "walk"
	var scale := clampf(horizontal_speed / 9.0, 0.6, 1.6) if running else clampf(horizontal_speed / 3.0, 0.6, 1.6)
	if state != wanted:
		state = wanted
		animation_player.play(config["run"] if running else config["walk"], BLEND_TIME)
	animation_player.speed_scale = scale


func reset() -> void:
	state = ""
	attack_time_left = 0.0
