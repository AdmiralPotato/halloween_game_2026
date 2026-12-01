@tool
class_name FurniMover
extends FurniCountertop

const DIR_SOURCE := Vector3(0, 0, -1)
const DIR_DESTINATION := Vector3(0, 0, 1)

var busy := false  # true while we're still animating a motion
var trying_take := true
var trying_put := true
var source: FurniNode = null:
	set(s):
		if source and source.auto_take_ready.is_connected(_on_auto_take_ready):
			source.auto_take_ready.disconnect(_on_auto_take_ready)
		source = s
		if source:
			source.auto_take_ready.connect(_on_auto_take_ready, CONNECT_DEFERRED)
			trying_take = true
var destination: FurniNode = null:
	set(d):
		if destination and destination.auto_put_ready.is_connected(_on_auto_put_ready):
			destination.auto_put_ready.disconnect(_on_auto_put_ready)
		destination = d
		if destination:
			destination.auto_put_ready.connect(_on_auto_put_ready, CONNECT_DEFERRED)
			trying_put = true

func _on_auto_take_ready():
	trying_take = true

func _on_auto_put_ready():
	trying_put = true

func _on_any_animation_finished():
	busy = false

func auto_disconnect():
	source = null
	destination = null

func auto_reconnect():
	source = tile_in_local_direction(DIR_SOURCE)
	destination = tile_in_local_direction(DIR_DESTINATION)

func unpack(xy: Vector2i):
	super(xy)
	auto_reconnect()

func pack(_xy: Vector2i):
	super(_xy)
	auto_disconnect()

func neighbor_changed(xy: Vector2i, old: FurniNode, new: FurniNode):
	auto_reconnect()

func _process(_delta: float) -> void:
	if busy:
		# Do nothing while we wait for an animation to finish
		return
	if item:
		# If we have an item, try putting it in the adjacent one if possible.
		if trying_put and destination:
			var old_item := item
			trying_put = destination.auto_put(item)
			if trying_put:
				old_item.last_global_transform = %Item.global_transform
				old_item.animate_to_current_transform()
				old_item.finished_animating.connect(_on_any_animation_finished, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
				busy = true
				item = null  # safely frees the item if auto_put() didn't take ownership
				auto_put_ready.emit()
	else:
		# If we don't have an item, try taking from the adjacent node.
		if trying_take and source:
			var result: Array[ItemNode] = []
			result.assign(source.auto_take())
			print('FM._p: ', source, '.auto_take() = ', result)
			if result:
				item = result[0]
				item.animate_to_current_transform()
				item.finished_animating.connect(_on_any_animation_finished, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
				busy = true
				auto_take_ready.emit()
			else:
				trying_take = false

func tile_in_local_direction(offset: Vector3) -> FurniNode:
	var point := global_position + basis * offset
	var tile := Global.tilemap.to_tile_point(point)
	var furni := Global.tilemap.get_furni(tile)
	print('TILD: ', point, ' -> ', tile, ' -> ', furni)
	return furni
