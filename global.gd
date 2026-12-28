extends Node

var debug_panel: DebugPanel:
	set(new):
		debug_panel = new
		if new:
			request_debug_info.emit(new)
var multiplayer_enabled := false
var players: Dictionary[int,Player] = {}
var tilemap: Tilemap
var shop_ui: Shop
var cupcake_ui: CupcakeLinerOverlay
var dialogue: Dialogue
var show_touch_ui := true
var camera_zoom := 0.5

var state := GlobalState.new()

@onready var registry: Registry = load("res://model/data/registry.tres")
var scene_change_info: Dictionary = {}

var input_device_to_player_map: Dictionary[int, int] = {
	0: 0, # default gamepad starts player0
	16: 0, # keyboard starts player0
}
var player_color_map: Dictionary[int, Color] = {
	0: Color.RED,
	1: Color.GREEN,
	2: Color.BLUE,
	3: Color.ORANGE,
}

signal request_debug_info(panel: DebugPanel)

func _ready():
	request_debug_info.connect(register_debug_info)

func register_debug_info(_dp: DebugPanel):
	DebugPanel.monitor("gold", Global.state, &"gold", 30)

func are_other_dialogs_open(current_dialog: Node) -> bool:
	for dialog in get_tree().get_nodes_in_group("dialogs"):
		if dialog == current_dialog:
			continue
		if dialog.visible:
			return true
	return false

func get_save_state() -> Dictionary:
	var map: String
	if 'path' in scene_change_info:
		map = scene_change_info.path
	else:
		map = '???'  # TODO: figure out how to get the PackedScene path for the tree root
	return {
		map = map,
		scene = (get_tree().current_scene as MapBase).get_save_state(),
		state = state.get_save_state(),
	}

func set_save_state(save: Dictionary):
	get_tree().change_scene_to_file(save.map)
	await get_tree().scene_changed
	get_tree().current_scene.set_save_state(save.scene)
	scene_change_info.path = save.map
	state.set_save_state(save.state)  # after map setup, to load progress first
