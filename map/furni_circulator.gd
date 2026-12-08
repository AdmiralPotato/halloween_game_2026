@tool
class_name FurniCirculator
extends FurniCountertop

const DIR_FRONT := Vector3(0, 0, 1)
const DIR_ORDER_RIGHT := [
	Vector3(-1, 0, 0),
	Vector3(0, 0, -1),
	Vector3(1, 0, 0),
	Vector3(0, 0, 1),
]

@export var direction_right: bool = true:
	set(new):
		direction_right = new
		$Meshes/Right.visible = direction_right
		$Meshes/Left.visible = not direction_right

var start_index: int:
	get:
		return 0 if direction_right else 2
var next_index: int:
	get:
		return (
			current_index + (1 if direction_right else -1)
		) % DIR_ORDER_RIGHT.size()

@onready var current_index: int = start_index:
	set(idx):
		current_index = idx
		if is_node_ready() and has_node(^"DebugPositionIndicator"):
			$DebugPositionIndicator.global_position = \
				global_position + basis * DIR_ORDER_RIGHT[current_index]
			$DebugPositionIndicator.modulate = (
				Color.GREEN
				if DIR_ORDER_RIGHT[current_index] == DIR_FRONT else
				Color.RED
			)

var working: bool = true

func get_save_state() -> Dictionary:
	var state := super()
	state.right = direction_right
	state.cur = current_index
	return state

func set_save_state(save: Dictionary) -> void:
	super(save)
	var _restore_state = func():
		direction_right = save.right
		current_index = save.cur
	if is_node_ready():
		_restore_state.call()
	else:
		ready.connect(_restore_state, CONNECT_ONE_SHOT)

func _on_retry():
	working = true

func restart_cycle():
	current_index = start_index

func unpack(_xy: Vector2i):
	super(_xy)
	restart_cycle()

func neighbor_changed(_xy: Vector2i, _old: FurniNode, _new: FurniNode):
	_on_retry()

func interact(player: Player):
	direction_right = not direction_right

func _process(_delta: float) -> void:
	var dir: Vector3 = DIR_ORDER_RIGHT[current_index]
	var tile := tile_in_local_direction(dir)
	if not tile:
		current_index = next_index
		return
	if not working:
		return
	if dir == DIR_FRONT:
		# Put into the front object
		var old_item := item
		if not old_item:
			# we don't have anything to put! move on to trying to get instead
			current_index = next_index
			return
		if old_item.is_animating:
			return
		if tile.auto_put(old_item):
			if not old_item.stack:
				item = null
			else:
				old_item.last_global_transform = %Item.global_transform
				old_item.animate_to_current_transform()
			current_index = next_index
		else:
			tile.auto_put_ready.connect(_on_retry, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
			working = false
	else:
		# Taking from the sides, in order
		var result: Array[ItemNode] = []
		result.assign(tile.auto_take())
		if result:
			if not item:
				item = result[0]
			else:
				var stack_result := item.stack.accept(result[0].stack)
				if not stack_result.success:
					# Darn, it didn't stack. Try to put it back, I guess, and if that fails...?
					tile.auto_put(ItemNode.make_node(stack_result.rest))
				else:
					# Update node display
					item.stack.emit_changed()
			if not item.is_animating:
				item.animate_to_current_transform()
			current_index = next_index
		else:
			tile.auto_take_ready.connect(_on_retry, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
			working = false
