@tool
class_name FurniSource
extends FurniNode

@export var stack: ItemStack:
	set(v):
		if stack:
			stack.changed.disconnect(update_node)
		stack = v
		if stack:
			stack.changed.connect(update_node, CONNECT_DEFERRED)
		update_node()

func get_save_state() -> Dictionary:
	var save := super()
	if stack:
		save.stack = stack.get_save_state()
	return save

func set_save_state(save: Dictionary) -> void:
	super(save)
	if 'stack' in save:
		stack = ItemStack.from_save_state(save.stack)
	else:
		stack = null

func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if stack and not stack.item.resource_path.begins_with("res://model/data/"):
		warnings.append(
				"Stack {stack} has .item stored at {path}; this will break item equality comparisons. Run res://map/relink_data.gd in your editor with this map selected or fix this by loading the ItemInfo directly from the filesystem.".format(
						{stack = stack, path = stack.item.resource_path}
				))
	if not stack:
		warnings.append(
				"Stack not configured. An ItemStack has to be set for this node to be useful."
		)
	return warnings
		
func update_node():
	if has_node(^"StaticBody3D/ItemNode"):
		$StaticBody3D/ItemNode.stack = stack
	if Engine.is_editor_hint():
		update_configuration_warnings()

func accept_item(item: ItemNode) -> ItemNode:
	# Let the player put back an item that would stack
	# this destroys the item! it's probably alright since
	# we supply it infinitely anyway.
	if item and item.stack and stack.is_stackable(item.stack):
		item.store_global_transform()
		item.reparent(self)
		item.global_transform = $StaticBody3D/ItemNode.global_transform
		item.finished_animating.connect(item.queue_free)
		return null
	return item

func play_activate():
	if not $StaticBody3D/storageBox_v1/AnimationPlayer.is_playing():
		$StaticBody3D/storageBox_v1/AnimationPlayer.play("furni_storage_box_activate")

func provide_item() -> ItemNode:
	var item := ItemNode.make_node(stack)
	add_child(item)
	item.global_position = $StaticBody3D/ItemNode.global_position
	item.store_global_transform()
	play_activate()
	return item

func query_item() -> ItemNode:
	return $StaticBody3D/ItemNode

func auto_put(item: ItemNode) -> bool:
	if stack.is_stackable(item.stack):
		item.finished_animating.emit.call_deferred()  # need this here to tell things to advance
		item.queue_free()
		return true
	return false

func auto_take() -> Array[ItemNode]:
	var node := ItemNode.make_node(stack)
	node.last_global_transform = $StaticBody3D/ItemNode.global_transform
	return [node]

func interact(player: Node):
	var ply: Player = player
	if (
			ply
			and ply.held_object is ItemNode
			and ply.held_object.stack
			and ply.held_object.stack.item.is_category(ItemInfo.Category.CONTAINER)
			and ply.held_object.stack.item.can_contain(stack.item)
	):
		var found := false
		var my_stack := stack.duplicate(true)
		for existing_stack in ply.held_object.stack.contents:
			var result: Dictionary = existing_stack.accept(my_stack)
			# We don't have to worry about result.rest here--we are an infinite source
			if result.success:
				found = true
				break
		if not found:
			ply.held_object.stack.contents.append(my_stack)
		ply.held_object.stack.emit_changed()
