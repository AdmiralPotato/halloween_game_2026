@tool
class_name FurniMover
extends FurniCountertop

const DIR_SOURCE := Vector3(0, 0, -1)
const DIR_DESTINATION := Vector3(0, 0, 1)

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
	if item:
		if item.is_animating:
			return  # don't do anything while we're still rendering an animation
		# If we have an item, try putting it in the adjacent one if possible.
		if trying_put and destination:
			var old_item := item
			trying_put = destination.auto_put(item)
			if trying_put:
				old_item.last_global_transform = %Item.global_transform
				old_item.animate_to_current_transform()
				item = null  # safely frees the item if auto_put() didn't take ownership
				auto_put_ready.emit()
	else:
		# If we don't have an item, try taking from the adjacent node.
		if trying_take and source:
			var result: Array[ItemNode] = []
			result.assign(source.auto_take())
			if result:
				item = result[0]
				if not item.is_animating:
					item.animate_to_current_transform()
				auto_take_ready.emit()
			else:
				trying_take = false
