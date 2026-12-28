@tool
class_name MapBase
extends Node3D

const FURNI_COUNTERTOP := preload("res://map/FurniCountertop.tscn")
const FURNI_CUTTINGBOARD := preload("res://map/FurniCuttingboard.tscn")
const FURNI_FRIDGE := preload("res://map/FurniFridge.tscn")
const FURNI_MIXER := preload("res://map/FurniMixer.tscn")
const FURNI_OVEN := preload("res://map/FurniOven.tscn")
const FURNI_PIPING := preload("res://map/FurniPiping.tscn")
const FURNI_SOURCE := preload("res://map/FurniSource.tscn")
const FURNI_STORAGE := preload("res://map/FurniStorage.tscn")

const FURNI_DISPLAYCASE := preload("res://map/FurniDisplaycase.tscn")
const FURNI_REGISTER := preload("res://map/FurniCashregister.tscn")

const FURNI_LIST := [
	FURNI_COUNTERTOP,
	FURNI_CUTTINGBOARD,
	FURNI_FRIDGE,
	FURNI_MIXER,
	FURNI_OVEN,
	FURNI_PIPING,
	FURNI_STORAGE,
]

const CUSTOMER = preload("res://map/Customer.tscn")

@export var number_of_tiles := Vector2i(8, 12):
	set(x):
		number_of_tiles = x
		if is_node_ready():
			update_floor()

@export var customer_spawn_time_range := Vector2(3.0, 15.0)

func get_customer_spawn_time() -> float:
	return randf_range(
			customer_spawn_time_range.x,
			customer_spawn_time_range.y,
	)

func get_save_state() -> Dictionary:
	return {
		tilemap = $Tilemap.get_save_state(),
		player = $Player.get_save_state(),
		size = [number_of_tiles.x, number_of_tiles.y],
	}

func set_save_state(save: Dictionary):
	if 'size' in save:
		number_of_tiles = Vector2i(int(save.size[0]), int(save.size[1]))
	$Tilemap.set_save_state(save.tilemap)
	$Player.set_save_state(save.player)

func _ready():
	$Player.set_index(0);
	update_floor()
	if Engine.is_editor_hint():
		return

	$SpawnCustomer.start(get_customer_spawn_time())
	# perhaps a dev-oriented default but proper maps override this anyway
	Global.state.gold = 100_000


func _unhandled_input(event: InputEvent) -> void:
	if (
		!Global.are_other_dialogs_open($Shop)
		and event.is_action_pressed("shop")
	):
		get_viewport().set_input_as_handled()
		if $Shop.visible:
			hide_shop()
		elif not $Player.held_object:
			show_shop()
	if $Shop.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		hide_shop()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PAUSED, NOTIFICATION_UNPAUSED:
			$PauseMenu.visible = get_tree().paused


func build_storefront():
	for x in range(number_of_tiles.x):
		for y in range(number_of_tiles.y - 6, number_of_tiles.y):
			var pt = Vector2i(x, y)
			var tile = null
			match number_of_tiles.y - y:
				6:
					var tile_to_move_down = $Tilemap.swap_furni(pt, null)
					if tile_to_move_down:
						$Tilemap.swap_furni(pt + Vector2i(0, 1), tile_to_move_down)
				5:
					var existing = $Tilemap.get_furni(pt)
					if existing:
						continue
					if number_of_tiles.x - x > 2:
						# "wall"
						tile = FURNI_LIST[x % FURNI_LIST.size()].instantiate()
				4:
					var tile_to_move_down = $Tilemap.swap_furni(pt, null)
					if tile_to_move_down:
						$Tilemap.swap_furni(pt + Vector2i(0, 1), tile_to_move_down)
				3:
					var existing = $Tilemap.get_furni(pt)
					if existing:
						continue
					if x == 0:
						tile = FURNI_REGISTER.instantiate()
					else:
						tile = FURNI_DISPLAYCASE.instantiate()
			$Tilemap.swap_furni(pt, tile)


func update_floor():
	$Tilemap.clear()
	$Tilemap.create_slots(Vector2i(0, 0), number_of_tiles)
	$Floor.position.x = number_of_tiles.x * 0.5
	$Floor.position.y = -0.5
	$Floor.position.z = number_of_tiles.y * 0.5
	var opposite = Vector3(number_of_tiles.x, 0, number_of_tiles.y)
	$Floor/WallNX.global_position = Vector3.ZERO
	$Floor/WallNZ.global_position = Vector3.ZERO
	$Floor/WallPX.global_position = opposite
	$Floor/WallPZ.global_position = opposite
	$Floor/FloorBox.shape.size.x = number_of_tiles.x
	$Floor/FloorBox.shape.size.z = number_of_tiles.y
	$GridMap.clear()
	for y in number_of_tiles.y:
		var tile = 3 # customer tile
		if y < number_of_tiles.y - 3:
			tile = 2 # kitchen tile
		for x in number_of_tiles.x:
			$GridMap.set_cell_item(Vector3i(x,0,y),tile)
	# walls
	var wall_direction_south = $GridMap.get_orthogonal_index_from_basis(
		Basis.looking_at(Vector3(0,0,-1))
	)
	#var wall_direction_north = $GridMap.get_orthogonal_index_from_basis(
		#Basis.looking_at(Vector3(0,0,1))
	#)
	var wall_direction_east = $GridMap.get_orthogonal_index_from_basis(
		Basis.looking_at(Vector3(-1,0,0))
	)
	var wall_direction_west = $GridMap.get_orthogonal_index_from_basis(
		Basis.looking_at(Vector3(1,0,0))
	)
	# top wall
	for x in number_of_tiles.x:
		$GridMap.set_cell_item(Vector3i(x,0,-1), 4, wall_direction_south)
	# vertical walls
	var x = number_of_tiles.x
	for y in number_of_tiles.y:
		$GridMap.set_cell_item(Vector3i(-1,0,y), 4, wall_direction_east)
		$GridMap.set_cell_item(Vector3i(x,0,y), 4, wall_direction_west)
	# top corners
	$GridMap.set_cell_item(Vector3i(-1,0,-1), 6, wall_direction_south)
	$GridMap.set_cell_item(Vector3i(x,0,-1), 6, wall_direction_west)
	# customer doors
	var door_y = number_of_tiles.y - 2
	$GridMap.set_cell_item(Vector3i(-1,0,door_y), 8, wall_direction_east)
	$GridMap.set_cell_item(Vector3i(-1,0,door_y+1), 7, wall_direction_east)
	$GridMap.set_cell_item(Vector3i(x,0,door_y), 7, wall_direction_west)
	$GridMap.set_cell_item(Vector3i(x,0,door_y+1), 8, wall_direction_west)
	build_storefront()


func _on_spawn_customer_timeout() -> void:
	var cust: Customer = CUSTOMER.instantiate()
	$Customers.add_child(cust)
	cust.global_position = $Tilemap.to_world_point(
			$Tilemap.get_customer_spawnpoint()
	)
	$SpawnCustomer.start(get_customer_spawn_time())


func _on_player_held_object_changed() -> void:
	if $Player.held_object and $Shop.visible:
		hide_shop()


func _on_shop_purchase_furni(furni: FurniInfo) -> void:
	var node: FurniNode = furni.scene.instantiate()
	node.pack(Vector2i.ZERO)
	node.transform = node.transform.scaled($Player.SMOL_FURNI)
	$Player.held_object = node
	hide_shop()


func _on_shop_purchase_item(item: ItemInfo) -> void:
	var furni: FurniNode
	if item.is_infinite:
		furni = FURNI_SOURCE.instantiate()
		furni.stack = ItemStack.new(item, 1)
	else:
		furni = FURNI_STORAGE.instantiate()
		furni.stack = ItemStack.new(item, item.buy_count)
	furni.pack(Vector2i.ZERO)
	furni.transform = furni.transform.scaled($Player.SMOL_FURNI)
	$Player.held_object = furni
	hide_shop()


func _on_shop_purchase_upgrade(upgrade: Shop.UpgradeData) -> void:
	print('Upgrade purchased', upgrade)
	hide_shop()


func show_shop ():
	$TouchUI.visible = false
	$Shop.open()
	for player in Global.players.values():
		player.input_enabled = false


func hide_shop ():
	$TouchUI.visible = true
	$Shop.close()
	for player in Global.players.values():
		player.input_enabled = true


func get_png_data_buffer () -> PackedByteArray:
	var item_node := ($Player.held_object as ItemNode)
	var texture: Texture2D = item_node.get_node('Sprite').texture
	var image := texture.get_image()
	var buffer := image.save_png_to_buffer()
	return buffer


func _on_export_png_pressed() -> void:
	if $Player.held_object is ItemNode:
		var filename = (
			str($Player.held_object.stack as ItemStack)
				.replace(' ', '_')
				.replace(',', '')
			+ '.png'
		)
		if OS.has_feature("web"):
			JavaScriptBridge.download_buffer(
					get_png_data_buffer(),
					filename
			)
		else:
			%SavePNGDialog.current_path = (
				OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
				+ '/' + filename
			)
			%SavePNGDialog.popup_centered_clamped(Vector2i(640, 640), 0.9)


func _on_save_png_dialog_file_selected(path: String) -> void:
	print('save PNG to: ', path)
	var fd := FileAccess.open(path, FileAccess.WRITE)
	fd.store_buffer(get_png_data_buffer())
	fd.flush()


func _on_toggle_lights(toggled_on: bool) -> void:
	%AreaLight3DThatMakesPhonesCry.visible = toggled_on
	%AreaLight3DSubstitute.visible = !toggled_on
