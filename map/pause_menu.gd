extends CenterContainer

@export var main_menu: PackedScene

const PLAYER := preload("res://map/Player.tscn")

const MAX_PLAYERS = 4;
var input_labels: Array[Label] = []

func _ready() -> void:
	input_labels = [
		%PlayerInputLabel1,
		%PlayerInputLabel2,
		%PlayerInputLabel3,
		%PlayerInputLabel4,
	]

var previous_focus_holder: Control
func pause() -> void:
	update_user_input_labels();
	previous_focus_holder = get_viewport().gui_get_focus_owner()
	get_tree().paused = true
	visible = true
	%Resume.grab_focus()

func resume() -> void:
	update_players()
	get_tree().paused = false
	if previous_focus_holder:
		previous_focus_holder.grab_focus()

func _on_resume_pressed() -> void:
	resume()

func _unhandled_input(event: InputEvent) -> void:
	if Global.are_other_dialogs_open(self):
		return
	if event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		if not get_tree().paused:
			pause()
		else:
			resume()
		return
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		resume()
		return
	if get_tree().paused:
		if event.is_action_pressed("ui_left"):
			move_device_control(event.device, -1)
		if event.is_action_pressed("ui_right"):
			move_device_control(event.device, 1)


func move_device_control(device_id: int, direction: int):
		var target_player = Global.input_device_to_player_map.get(device_id, 0)
		target_player = (target_player + MAX_PLAYERS + direction) % MAX_PLAYERS
		Global.input_device_to_player_map.set(device_id, target_player)
		print("input_device", device_id)
		update_user_input_labels()


func update_user_input_labels():
	for label in input_labels:
		label.text = ''
	for device in Global.input_device_to_player_map:
		var target_player = Global.input_device_to_player_map.get(device, 0)
		input_labels[target_player].text += 'keys\n' if device >= 16 else 'pad' + str(device + 1) + '\n'


func update_players():
	var parent_scene: MapBase = self.get_parent()
	if !Global.multiplayer_enabled:
		for player_index in Global.players:
			var player = Global.players.get(player_index)
			if player_index > 0:
				parent_scene.remove_child(player)
				Global.players.erase(player_index)
			else:
				player.color = Color.WHITE
				player.set_index(0)
		for device_id in Global.input_device_to_player_map:
			Global.input_device_to_player_map.set(device_id, 0)
	else:
		var old_players = Global.players.duplicate(false)
		for device_index in Global.input_device_to_player_map:
			var player_index = Global.input_device_to_player_map.get(device_index)
			var player = Global.players.get(player_index)
			if !player:
				player = PLAYER.instantiate()
				parent_scene.add_child(player)
			player.set_index(player_index)
			player.color = Global.player_color_map[player_index]
		var old_count = old_players.size()
		var new_count = Global.players.size()
		if old_count > new_count:
			var purge_count = old_count - new_count
			for i in purge_count:
				var player_index = i + new_count
				var player = Global.players.get(player_index)
				parent_scene.remove_child(player)
				Global.players.erase(player_index)


func _on_export_pressed():
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(
				JSON.stringify(Global.get_save_state()).to_utf8_buffer(),
				"save.json"
		)
	else:
		%SaveDialog.popup_centered_clamped()


func _on_save_dialog_file_selected(path):
	print('save state to: ', path)
	var fd := FileAccess.open(path, FileAccess.WRITE)
	fd.store_string(JSON.stringify(Global.get_save_state()))
	fd.flush()


func _on_exit_to_menu_pressed():
	resume()
	get_tree().change_scene_to_packed(main_menu)

var color_pallette: Array[Color] = [
	Color.RED,
	Color.GREEN,
	Color.BLUE,
	Color.ORANGE,
	Color.YELLOW,
	Color.GREEN_YELLOW,
	Color.PURPLE,
	Color.DEEP_PINK,
]
func cycle_palette_for_player(target_player: int, button: Button):
	var last_color_index = color_pallette.find(Global.player_color_map[target_player]);
	var next_index = (last_color_index + 1) % color_pallette.size()
	var color: Color = color_pallette[next_index]
	Global.player_color_map[target_player] = color
	button['theme_override_colors/font_color'] = Global.player_color_map[target_player]
	button['theme_override_colors/font_hover_color'] = Global.player_color_map[target_player]
	button['theme_override_colors/font_focus_color'] = Global.player_color_map[target_player]

func _on_player_1_pressed(button) -> void:
	cycle_palette_for_player(0, button)


func _on_player_2_pressed(button) -> void:
	cycle_palette_for_player(1, button)


func _on_player_3_pressed(button) -> void:
	cycle_palette_for_player(2, button)


func _on_player_4_pressed(button) -> void:
	cycle_palette_for_player(3, button)


func _on_local_multiplayer_toggled(toggled_on: bool) -> void:
	Global.multiplayer_enabled = toggled_on
