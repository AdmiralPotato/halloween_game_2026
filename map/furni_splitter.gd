@tool
class_name FurniSplitter
extends FurniCountertop

const DIR_INLET := Vector3(0, 0, -1)
const DIR_CONTENTS := Vector3(1, 0, 0)
const DIR_CONTAINER := Vector3(-1, 0, 0)

var working: bool = true

func _on_retry():
	working = true

func neighbor_changed(_xy: Vector2i, _old: FurniNode, _new: FurniNode):
	_on_retry()

func set_item(it: ItemNode):
	# Retry when this is set from external sources (like players)
	super(it)
	_on_retry()

func _process(_delta: float) -> void:
	if not working:
		return
	if not item:
		# Try to grab one from inlet
		var tile := tile_in_local_direction(DIR_INLET)
		if not tile:
			working = false
			return
		var result: Array[ItemNode] = []
		result.assign(tile.auto_take())
		if result:
			item = result[0]
			if not item.is_animating:
				item.animate_to_current_transform()
		else:
			tile.auto_take_ready.connect(_on_retry, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
			working = false
	elif (
		item.stack.item.is_category(ItemInfo.Category.CONTAINER)
		and item.stack.contents
	):
		var tile := tile_in_local_direction(DIR_CONTENTS)
		if not tile:
			working = false
			return
		var node := ItemNode.make_node(item.stack.contents[-1])
		node.global_transform = %Item.global_transform
		node.last_global_transform = %Item.global_transform
		if tile.auto_put(node):
			if not node.stack:
				item.stack.contents.remove_at(-1)
			else:
				item.stack.contents[-1] = node.stack
			item.stack.emit_changed()
		else:
			tile.auto_put_ready.connect(_on_retry, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
			working = false
		node.free()
	else:
		var tile := tile_in_local_direction(DIR_CONTAINER)
		if not tile:
			working = false
			return
		var old_item := item
		if old_item.is_animating:
			return
		if tile.auto_put(item):
			old_item.last_global_transform = %Item.global_transform
			old_item.animate_to_current_transform()
			item = null
		else:
			tile.auto_put_ready.connect(_on_retry, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
			working = false
