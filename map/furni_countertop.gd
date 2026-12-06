@tool
class_name FurniCountertop
extends FurniNode

@export var initial_stack: ItemStack:
	set(stack):
		initial_stack = stack
		item = ItemNode.make_node(initial_stack)
		update_configuration_warnings()

var item: ItemNode:
	get = get_item,
	set = set_item

@onready var item_mount: Marker3D = %Item;

func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if initial_stack and not initial_stack.item.resource_path.begins_with("res://model/data/"):
		warnings.append(
				"Stack {stack} has .item stored at {path}; this will break item equality comparisons. Run res://map/relink_data.gd in your editor with this map selected or fix this by loading the ItemInfo directly from the filesystem.".format(
						{stack = initial_stack, path = initial_stack.item.resource_path}
				))
	return warnings

func get_save_state() -> Dictionary:
	var save := super()
	if item:
		save.item = item.get_save_state()
	return save

func set_save_state(save: Dictionary) -> void:
	super(save)
	if 'item' in save:
		item = ItemNode.from_save_state(save.item)
	else:
		item = null

func get_item() -> ItemNode:
	# Ignore non-ItemNode children--sometimes other nodes are placed here as, e.g.
	# effects (see FurniTrash).
	if !item_mount:
		return null
	if item_mount.get_child_count() > 0 and item_mount.get_child(0) is ItemNode:
		return item_mount.get_child(0)
	return null

func set_item(it: ItemNode):
	if !item_mount:
		ready.connect(set_item.bind(it), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
		return
	while item_mount.get_child_count() > 0:
		item_mount.remove_child(item_mount.get_child(0))
	if it:
		if it.is_inside_tree():
			it.reparent(item_mount)
		else:
			item_mount.add_child(it)
		it.transform = Transform3D()


func _ready() -> void:
	if initial_stack:
		item = ItemNode.make_node(initial_stack)

func accept_item(_item: ItemNode) -> ItemNode:
	if _item == self.item:
		push_error("Woah! Accepted _item aliased with current _item, bailing out!")
		return _item
	auto_take_ready.emit()
	auto_put_ready.emit()  # in case this item is stackable in some way
	if _item.stack and self.item and self.item.stack:
		# Try stacking first
		var res := self.item.stack.accept(_item.stack)
		_item.stack = res.rest
		if res.success:
			# Some items were accepted; end the interaction now rather than swapping
			return _item if _item.stack else null

		# If both containers, and one empty, swap contents; otherwise
		# merge toward the furni
		if (
				_item.stack.item.is_category(ItemInfo.Category.CONTAINER)
				and self.item.stack.item.is_category(ItemInfo.Category.CONTAINER)
		):
			if _item.stack.contents.is_empty():
				var i = 0
				while i < self.item.stack.contents.size():
					var content = self.item.stack.contents[i]
					if _item.stack.item.can_contain(content.item):
						_item.stack.contents.append(content)
						self.item.stack.contents.remove_at(i)
					else:
						i += 1
			else:
				var i = 0
				while i < _item.stack.contents.size():
					var content = _item.stack.contents[i]
					if self.item.stack.item.can_contain(content.item):
						self.item.stack.contents.append(content)
						_item.stack.contents.remove_at(i)
					else:
						i += 1
			self.item.stack.emit_changed()
			_item.stack.emit_changed()
			return _item

		# If the player is holding a container and we have an item, put that
		# item inside this container, and both hereon
		if (
				_item.stack.item.is_category(ItemInfo.Category.CONTAINER)
				and _item.stack.item.can_contain(self.item.stack.item)
		):
			_item.stack.contents.append(self.item.stack)
			_item.stack.emit_changed()
			self.item = _item
			return null

	var old_item := self.item
	if old_item:
		old_item.store_global_transform()
	self.item = _item
	return old_item

func provide_item() -> ItemNode:
	var ret := item
	if ret:
		ret.store_global_transform()
	item = null
	auto_put_ready.emit()
	return ret

func query_item() -> ItemNode:
	return item

func auto_put(item: ItemNode) -> bool:
	if not self.item:
		self.item = ItemNode.make_node(item.stack)
		item.stack = null
		self.item.last_global_transform = item.global_transform
		self.item.animate_to_current_transform()
		auto_take_ready.emit()
		return true
	else:
		var result := self.item.stack.accept(item.stack)
		item.stack = result.rest
		if result.success:
			if item.stack:
				item.stack.emit_changed()
			self.item.stack.emit_changed()
			auto_take_ready.emit()
			item.finished_animating.emit.call_deferred()
		return result.success

func auto_take() -> Array[ItemNode]:
	if item:
		var result: Array[ItemNode]
		if item.stack.count == 1:
			item.store_global_transform()
			result = [item]
			item = null
		else:
			var split := item.stack.split(1)
			item.stack = split[0]
			var node := ItemNode.make_node(split[1])
			node.global_transform = item.global_transform
			node.last_global_transform = item.global_transform
			result = [node]
		auto_put_ready.emit()
		return result
	return []

func interact(player: Player):
	auto_put_ready.emit()
	auto_take_ready.emit()
	if (
			player.held_object == null \
			and item \
			and item.stack \
			and item.stack.item.is_category(ItemInfo.Category.CONTAINER) \
			and not item.stack.contents.is_empty()
	):
		# Pick last item out of a container
		var node := ItemNode.make_node(
			item.stack.contents[-1]
		)
		player.held_object = node
		node.last_global_transform = item.global_transform
		node.animate_to_current_transform()
		item.stack.contents.remove_at(-1)
		item.stack.emit_changed()
	elif (
			player.held_object is ItemNode
			and player.held_object.stack
			and player.held_object.stack.item.is_category(ItemInfo.Category.CONTAINER)
	):
		if item and item.stack:
			if (
					not item.stack.item.is_category(ItemInfo.Category.CONTAINER)
					and player.held_object.stack.item.can_contain(item.stack.item)
			):
				# Put this item inside the held container
				player.held_object.stack.contents.append(item.stack)
				player.held_object.stack.emit_changed()
				item = null
		elif not player.held_object.stack.contents.is_empty():
			# Drop the last item out of this container onto the countertop
			var node := ItemNode.make_node(
				player.held_object.stack.contents[-1]
			)
			player.held_object.stack.contents.remove_at(-1)
			player.held_object.stack.emit_changed()
			node.last_global_transform = player.held_object.global_transform
			item = node
			node.animate_to_current_transform()
	elif (
			(
				player.held_object == null \
				or (
					player.held_object is ItemNode \
					and player.held_object.stack \
					and item and item.stack \
					and player.held_object.stack.is_stackable(item.stack) \
					and player.held_object.stack.count < \
						player.held_object.stack.item.max_stack_size
				)
			)
			and item \
			and item.stack \
			and item.stack.count > 1
	):
		# Split a stack on this countertop, or grab more of the same if possible
		var stacks := item.stack.split(1)
		if player.held_object:
			# XXX we can't handle failure in this branch, but it's guarded by
			# is_stackable and a max_stack_size check, so this should be okay
			player.held_object.stack.count += 1
			player.held_object.stack.emit_changed()
		else:
			var node := ItemNode.make_node(
					stacks[1]
			)
			player.held_object = node
			node.last_global_transform = item.global_transform
			node.animate_to_current_transform()
		item.stack = stacks[0]
		item.stack.emit_changed()
	elif (
		player.held_object != null
		and item
		and item.stack.item.is_category(ItemInfo.Category.PRODUCT)
	):
		# Apply finishers/doodads
		var attempt_to_apply = item.stack.accept(player.held_object.stack)
		if attempt_to_apply.success:
			var node: ItemNode = player.held_object
			node.reparent(self)  # which removes it from held_object
			node.store_global_transform()
			node.global_transform = item.global_transform
			node.animate_to_current_transform()
			node.finished_animating.connect(node.queue_free)
