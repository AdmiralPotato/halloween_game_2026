@tool
class_name FurniStation
extends FurniCountertop

@export var location: Recipe.Location = Recipe.Location.MIXER
@export_group("Animations", "anim")
@export var anim_node: AnimationPlayer = null
@export var anim_idle: String = ""
@export var anim_work: String = ""

var eventual_result: ItemStack = null
var eventual_modifiers: Array[ItemStack] = []
var stored_ingredients: ItemNode = null
var stored_stack: ItemStack = null
var recipe_name: String = ""
var result_ready := false:
	set(rr):
		result_ready = rr
		auto_take_ready.emit()
@onready var recipe_timer: Timer = $RecipeTimer
@onready var status_indicator: HGStatusIndicator = $StatusIndicator


func _ready() -> void:
	recipe_timer.timeout.connect(_on_recipe_timeout)


func get_save_state() -> Dictionary:
	var save := super()
	if not recipe_timer.is_stopped():
		save.time_left = recipe_timer.time_left
		save.result = eventual_result.get_save_state()
	if result_ready:
		save.ready = true
	return save


func  _start_with_time(time_left: float) -> void:
	print('FS: restarting with ', time_left, 's')
	recipe_timer.start(time_left)
	status_indicator.start()
	stored_ingredients = item  # needed so this doesn't cancel on next process


func set_save_state(save: Dictionary) -> void:
	super(save)
	if 'time_left' in save:
		eventual_result = ItemStack.from_save_state(save.result)
		var _start_timer := _start_with_time.bind(save.time_left)
		if is_node_ready():
			_start_timer.call()
		else:
			ready.connect(_start_timer, CONNECT_ONE_SHOT)
	result_ready = 'ready' in save


func set_item(it: ItemNode):
	super(it)
	result_ready = false  # don't allow taking if someone/thing already interacted


func interact(player: Player):
	var was_just_placed := false
	if (
			not item
			and player.held_object is ItemNode
			and player.held_object.stack.item.is_category(ItemInfo.Category.CONTAINER)
			and not player.held_object.stack.contents.is_empty()
	):
		# For compatibility with countertops: try dropping the thing in the
		# held container first.
		var node := ItemNode.make_node(player.held_object.stack.contents[-1])
		player.held_object.stack.contents.remove_at(-1)
		player.held_object.stack.emit_changed()
		node.last_global_transform = player.held_object.global_transform
		item = node
		node.animate_to_current_transform()
		# fall through--try to do the recipe
		was_just_placed = true
	if not recipe_timer.is_stopped():
		return  # be patient
	if not try_craft():
		if (
				player.held_object is ItemNode
				and item
				and item.stack
				and player.held_object.stack.item.is_category(ItemInfo.Category.CONTAINER)
				and player.held_object.stack.item.can_contain(item.stack.item)
				and not was_just_placed
		):
			# if we didn't already just drop it on here, try picking up the thing
			# in this station instead if the player is holding a container
			player.held_object.stack.contents.append(item.stack)
			player.held_object.stack.emit_changed()
			item = null
		else:
			# that won't do
			player.indicator_material.emission = Color.RED
			var tween := player.create_tween().set_ease(Tween.EASE_OUT)
			tween.tween_property(player.indicator_material, ^"emission", player.indicator_color, 0.2)

func try_craft() -> bool:
	if not item:
		return false

	var my_recipes = Global.registry.recipes.values().filter(
			func(r: Recipe): return r.location == location
	)
	for recipe in my_recipes:
		var info = recipe.matches(Array([item.stack], TYPE_OBJECT, "Resource", ItemStack))
		print("FS: try recipe: ", recipe, " result: ", info)
		if info.success:
			# TODO: wait for this result and show progress
			var stack: ItemStack = recipe.output.duplicate(true)\
					.as_combination(
						info.modifiers
						+ info.finishers
						+ info.ingredients
					)\
					.multiply(info.multiplicity)
			stack.modifiers = info.modifiers
			eventual_modifiers = info.modifiers  # XXX alias
			stack.finishers = info.finishers
			stack.craft_depth = info.craft_depth
			stack.unique_modifier_depth = info.unique_modifier_depth
			stack.total_modifier_depth = info.total_modifier_depth
			if info.container:
				var inner_stack = stack
				var container_stack: ItemStack = info.container.duplicate(true)
				container_stack.contents = [stack]
				stack = container_stack
				## Transfers CupcakeLiners from CupcakePan to the Product
				if container_stack.modifiers.size() > 0:
					inner_stack.modifiers.append_array(item.stack.modifiers)
					container_stack.modifiers.clear()
			print("FS: success: will make ", stack, " in ", recipe.time * info.multiplicity, "s")
			eventual_result = stack
			stored_ingredients = item
			stored_stack = item.stack
			stored_stack.changed.connect(cancel_craft, CONNECT_ONE_SHOT)
			recipe_name = recipe.name
			recipe_timer.start(recipe.time * info.multiplicity)
			status_indicator.start()
			update_animation()
			return true
	return false


func auto_put(item: ItemNode) -> bool:
	if not recipe_timer.is_stopped():
		# If we're crafting, don't allow puts
		return false
	if not self.item:
		self.item = ItemNode.make_node(item.stack)
		item.stack = null
		self.item.last_global_transform = item.global_transform
		self.item.animate_to_current_transform()
		try_craft()
		return true
	else:
		var result := self.item.stack.accept(item.stack)
		item.stack = result.rest
		if result.success:
			if item.stack:
				item.stack.emit_changed()
			self.item.stack.emit_changed()
			item.finished_animating.emit.call_deferred()
			try_craft()
		return result.success


func auto_take() -> Array[ItemNode]:
	if result_ready:
		item.store_global_transform()
		var result := [item]
		item = null
		result_ready = false
		auto_put_ready.emit()
		return result
	return []


func update_animation():
	if anim_node:
		if recipe_timer.is_stopped():
			anim_node.play(anim_idle)
		else:
			anim_node.play(anim_work)


func _process(_delta: float) -> void:
	if recipe_timer and not recipe_timer.is_stopped():
		if item != stored_ingredients:
			cancel_craft()
		status_indicator.set_progress(
				1.0 - recipe_timer.time_left / max(0.001, recipe_timer.wait_time)
		)


func cancel_craft():
	print('FS: canceled craft')
	# We connect to .changed with ONE_SHOT to be sure we're only notified about
	# stack changes _once_. However, other actions (like taking the ItemNode)
	# can call this, so we can't be sure that the connection removed itself.
	# In that case, we have to avoid leaking the connection ourselves, and do
	# it on the stored stack (in case the ItemNode's stack changed meantime).
	if stored_stack and stored_stack.changed.is_connected(cancel_craft):
		stored_stack.changed.disconnect(cancel_craft)
	recipe_timer.stop()
	status_indicator.stop()
	update_animation()

func _on_recipe_timeout():
	if stored_stack and stored_stack.changed.is_connected(cancel_craft):
		stored_stack.changed.disconnect(cancel_craft)
	item = ItemNode.make_node(eventual_result)
	status_indicator.stop()
	update_animation()
	# XXX while I don't like synthesizing ItemInfo, even temporarily, it's
	# useful here to take advantage of the machinery used to create key
	# names from stacks
	var counter_item := ItemInfo.new()
	counter_item.name = recipe_name
	var counter_stack := ItemStack.new(counter_item, 1)
	counter_stack.modifiers = eventual_modifiers
	Global.state.inc_counter(&"recipes_used", counter_stack)
	result_ready = true
