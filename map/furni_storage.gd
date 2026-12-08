@tool
class_name FurniStorage
extends FurniNode


@export var stack: ItemStack = null:
	set(new):
		if stack and stack.changed.is_connected(update_node):
			stack.changed.disconnect(update_node)
		stack = new
		if stack:
			stack.changed.connect(update_node, CONNECT_DEFERRED)
		update_node()


func get_save_state() -> Dictionary:
	var save := super()
	if stack:
		save.stack = stack.get_save_state()
	return save


func set_save_state(save: Dictionary):
	super(save)
	if 'stack' in save:
		stack = ItemStack.from_save_state(save.stack)
	else:
		stack = null


func _ready():
	update_node()


func update_node():
	if has_node(^"ItemNode"):
		$ItemNode.stack = stack
		$ItemNode.visible = stack != null


func accept_item(item: ItemNode) -> ItemNode:
	auto_put_ready.emit()
	auto_take_ready.emit()
	if not stack:
		stack = item.stack  # this sets up $ItemNode to be in tree
		var initial_transform := ($ItemNode as ItemNode).transform
		$ItemNode.global_transform = item.global_transform
		@warning_ignore("shadowed_variable_base_class")
		var tween := $ItemNode.create_tween().set_trans(Tween.TRANS_SINE)
		tween.tween_property($ItemNode, ^"transform", initial_transform, BaseMapNode.TWEEN_TIME)
		return null

	if not stack.is_stackable(item.stack):
		return item
	# grab this into our part of the tree for a sec, because it will be removed from elsewhere
	item.reparent(self)
	item.transform = $ItemNode.transform
	# will be animated by .animate_to_current_transform() by player.gd
	var _finish := func _finish():
		stack.count += item.stack.count
		item.queue_free()
	item.finished_animating.connect(_finish, CONNECT_ONE_SHOT)
	return null


func play_activate():
	# the fridge doesn't have this node
	if has_node(^"StaticBody3D/storageBox_v1/AnimationPlayer"):
		if not $StaticBody3D/storageBox_v1/AnimationPlayer.is_playing():
			$StaticBody3D/storageBox_v1/AnimationPlayer.play("furni_storage_box_activate")


func provide_item() -> ItemNode:
	auto_put_ready.emit()
	if stack and stack.count >= 1:
		var result := stack.split(1)
		stack = result[0]
		var node = ItemNode.make_node(result[1])
		add_child(node)  # need to be in tree to store transform
		node.global_position = $ItemNode.global_position
		node.store_global_transform()
		play_activate()
		return node
	return null


func query_item() -> ItemNode:
	if $ItemNode.visible:
		return $ItemNode
	return null


func auto_put(item: ItemNode) -> bool:
	if not stack:
		stack = item.stack
		item.stack = null
		return true
	else:
		if stack.is_stackable(item.stack):
			# check this manually because we ignore count limits .accept would impose
			stack.count += item.stack.count
			stack.emit_changed()
			item.stack = null
			return true
		return false

func auto_take() -> Array[ItemNode]:
	if not stack:
		return []
	var stack_size := maxi(stack.item.max_stack_size, 1)
	if stack.count < stack_size:
		return []
	var result := stack.split(stack_size)
	stack = result[0]
	if result[1]:
		var node := ItemNode.make_node(result[1])
		node.last_global_transform = $ItemNode.global_transform
		play_activate()
		return [node]
	return []


func interact(player: Player):
	auto_put_ready.emit()
	auto_take_ready.emit()
	if stack:
		if not player.held_object:
			if stack.count > 1:
				var result := stack.split(stack.item.max_stack_size)
				stack = result[0]
				var node = ItemNode.make_node(result[1])
				# node may be null if result[1] is null or an empty stack
				if node:
					player.held_object = node
					node.global_position = $ItemNode.global_position
					node.store_global_transform()
					node.transform = Transform3D()
					node.animate_to_current_transform()
					play_activate()
		elif (
			player.held_object is ItemNode
			and player.held_object.stack
			and player.held_object.stack.item.is_category(
				ItemInfo.Category.CONTAINER
			)
			and player.held_object.stack.item.can_contain(stack.item)
		):
			var result := stack.split(1)
			stack = result[0]
			var rest := result[1]
			for content in player.held_object.stack.contents:
				var accepted := (content as ItemStack).accept(rest)
				rest = accepted.rest
				if not rest:
					break
			if rest:
				player.held_object.stack.contents.append(rest)
			player.held_object.stack.emit_changed()
				
