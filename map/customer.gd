class_name Customer
extends RigidBody3D

# TODO: refactor this into a common base with Player
#region from player
@export_group("Movement")
## How much force the birb can apply on a given axis
@export var movement_force := 30
## How fast the birb wants to go when a given axis is maxed out
@export var movement_speed := 8
## How fast the birb wants to turn in RADIANS per second
@export var turn_alpha := 0.1
#endregion

@export_group("Timeouts")
## Customers generally leave of their own accord after this many seconds if they
## can't find something interesting by then.
@export var leave_time := 15.0
## Remove customer after this many seconds in simulation. Usually this indicates
## something pathological is happening with the movement code.
@export var max_existing_time := 45.0
## Cancel any movement state that takes longer than this. Usually this indicates
## something pathological is happening with the movement code.
@export var max_move_time := 15.0

@export_group("Purchasing", "desire_")
## Range for how "picky" customers are. The x component is the minimum, the y is
## the maximum. desire ("pickiness") is initialized uniformly random between these
## two values.
@export var desire_range := Vector2(-1, 1)
## Bonus for exceeding expectations. This is raised to the difference between
## desire ("pickiness") and the appraised value of an item, then multiplied
## into the sale cost. (It's like a tip!) While desire thresholds are configured
## above, desire _amounts_ are bounded only by the range of attributes, which
## can be quite large in complex recipes; keep that in mind if you adjust this.
@export var desire_excess_bonus := 1.05
## How much desire decrements during each idle. This is to simulate customers
## becoming less picky over time (as one does when perfect slips to "good enough").
@export var desire_idle_relax := 0.1

@abstract class State extends RefCounted:
	var owner: Customer

	func _init(_owner: Customer):
		self.owner = _owner

	func _to_string():
		return "State"

	@abstract func tick(delta: float) -> State


class Vanish extends State:
	func _to_string():
		return "Vanish"

	func tick(_delta: float) -> State:
		owner.queue_free()
		return null


class Leave extends State:
	func _to_string():
		return "Leave"

	func tick(_delta: float) -> State:
		return WanderTo.new(owner, Global.tilemap.get_customer_exitpoint(),
				Vanish.new(owner),
		)


class Dwell extends State:
	var until: float

	func _init(_owner: Customer, duration: float):
		super(_owner)
		until = _owner.time_in_scene + duration

	func _to_string():
		return "Dwell:%.2f/%.2f" % [owner.time_in_scene, until]

	func tick(_delta: float) -> State:
		if owner.time_in_scene >= until:
			owner.desire -= owner.desire_idle_relax
			return ChooseState.new(owner)
		return null


class WanderTo extends State:
	const NOWHERE = Vector2i(-1, -1)
	const RECOMPUTE_TIME = 5000  # ms
	const CLOSE = 0.3  # within _about_ 0.1m

	var to: Vector2i
	var path: PackedVector2Array
	var next_path_recompute := 0
	var next_state: State
	var initial_time := -1.0  # used to figure out how long we've been navigating

	func _init(_owner: Customer, _to: Vector2i = NOWHERE, next: State = null):
		super(_owner)
		if _to == NOWHERE:
			_to = Global.tilemap.pick_open_point()
		if not next:
			next = Dwell.new(_owner, randf_range(2.0, 6.0))
		next_state = next
		self.to = _to

	func _to_string():
		return "WanderTo:{0}->{1}".format([to, next_state])

	func recompute():
		path = Global.tilemap.pathfinder.get_point_path(
				owner.get_gridpt(),
				to,
				true,
		)
		next_path_recompute = Time.get_ticks_msec() + RECOMPUTE_TIME

	static func is_close(pa: Vector3, pb: Vector3) -> bool:
		return pa.distance_squared_to(pb) <= CLOSE

	func pop_nearby_pts():
		while path.size() > 0 and is_close(owner.position, Global.tilemap.to_world_point(path[0])):
			path.remove_at(0)

	func tick(_delta: float) -> State:
		if initial_time == -1.0:
			initial_time = owner.time_in_scene
		if owner.time_in_scene > initial_time + owner.max_move_time:
			push_warning("Customer ", owner, ": ran out of time navigating to ", to, ", skipping")
			owner.target = null
			return next_state
		if is_close(owner.position, Global.tilemap.to_world_point(to)):
			owner.target = null
			return next_state
		if Time.get_ticks_msec() >= next_path_recompute:
			recompute()
		pop_nearby_pts()
		if path.size() > 0:
			owner.set_target_gridpt(path[0])
		else:
			owner.target = null
			return next_state
		return null


class BuyFrom extends State:
	const MEDIAN = 3.0

	var tile: Vector2i

	func _init(_owner: Customer, _tile: Vector2i):
		super(_owner)
		self.tile = _tile

	func _to_string():
		return "BuyFrom:{0}".format([tile])

	func tick(_delta: float) -> State:
		var furni := Global.tilemap.get_furni(self.tile)
		if not (furni is FurniDisplayCase and furni.item and furni.item.stack):
			return ChooseState.new(owner)
		furni.item.store_global_transform()
		var item_stack: ItemStack = furni.item.stack
		var set_stack := func(stack: ItemStack):
			if stack:
				furni.item.stack = stack
			else:
				furni.item = null
		if (
			furni.item.stack.item.is_category(ItemInfo.Category.CONTAINER)
			and furni.item.stack.contents.size() > 0
		):
			item_stack = furni.item.stack.contents[0]
			set_stack = func(stack: ItemStack):
				if stack:
					furni.item.stack.contents[0] = stack
				else:
					furni.item.stack.contents.pop_front()
				furni.item.stack.emit_changed()
		var amount := int(clamp(
			-log(randf()) * MEDIAN,
			1.0,
			item_stack.item.max_stack_size,
		))
		var split := item_stack.split(amount)
		var node := ItemNode.make_node(split[1])
		node.last_global_transform = furni.item.global_transform
		owner.item = node
		if split[0]:
			set_stack.call(split[0])
		else:
			set_stack.call(null)
		furni.on_customer_take()
		var registers: Array[Vector2i] = \
			Global.tilemap.get_tiles_of_type(preload("res://map/furni_cashregister.gd"))
		if registers.is_empty():
			owner.perform_purchase(owner.item.stack)
			return Leave.new(owner)
		var reg: Vector2i = registers.pick_random()
		return WanderTo.new(owner, reg,
				GiveMoney.new(owner, reg),
		)

class GiveMoney extends State:
	var tile: Vector2i

	func _init(_owner: Customer, _tile: Vector2i):
		super(_owner)
		self.tile = _tile

	func _to_string():
		return "GiveMoney:{0}".format([owner.item.stack])

	func tick(_delta: float) -> State:
		if not owner.item:
			return ChooseState.new(owner)
		var gold := owner.get_sale_price_for(owner.item.stack)
		owner.perform_purchase(owner.item.stack)
		owner.item = null
		var reg = Global.tilemap.get_furni(tile)
		if reg and reg is FurniCashRegister:
			reg.spawn_particle("$" + str(gold), Color.GREEN)
		return Leave.new(owner)

class ChooseState extends State:
	func _to_string():
		return "ChooseState"

	func tick(_delta: float) -> State:
		var cases: Array[Vector2i] = \
			Global.tilemap.get_tiles_of_type(preload("res://map/furni_displaycase.gd"))
		var best_desire := -1.0
		var best_case = null
		for case in cases:
			var furni: FurniDisplayCase = Global.tilemap.get_furni(case)
			if (
					furni \
					and furni.item \
					and furni.item.stack \
					and owner.get_desire_for(furni.item.stack) >= owner.desire
					and owner.get_desire_for(furni.item.stack) > best_desire
			):
				best_desire = owner.get_desire_for(furni.item.stack)
				best_case = case
		if best_case:
			return WanderTo.new(owner, best_case,
					BuyFrom.new(owner, best_case),
			)
		var new_state := WanderTo.new(owner)
		if owner.time_in_scene > owner.leave_time:
			new_state.next_state = Leave.new(owner)
		return new_state


var prefs: Dictionary[ItemInfo.Attribute, float] = {}
var desire: float = 0.0
var time_in_scene := 0.0
var target = null  # null | Vector3
var state: State = ChooseState.new(self)
var item: ItemNode:
	get:
		if $Item.get_child_count() > 0:
			return $Item.get_child(0)
		return null
	set(it):
		while $Item.get_child_count() > 0:
			$Item.remove_child($Item.get_child(0))
		if it:
			if it.is_inside_tree():
				it.reparent($Item, false)
			else:
				$Item.add_child(it)
			it.transform = Transform3D()
			it.animate_to_current_transform()

# AnimationTree expression targets
var moving: bool:
	get:
		return linear_velocity.length_squared() > 0.3
var held_item: bool:
	get:
		return $Item.get_child_count() > 0

func set_target_gridpt(v: Vector2i):
	target = Global.tilemap.to_world_point(v)

func get_gridpt(pos = null) -> Vector2i:
	if pos == null:
		pos = position
	return Vector2i(Vector2(pos.x, pos.z).floor())

func _ready():
	Global.request_debug_info.connect(register_debug_info)
	# we always want a few preferences to be nearly unit, so we scatter a shuffled
	# array rather than just computing rand for each one.
	var components: Array = []
	components.resize(ItemInfo.Attribute.size())
	for i in range(len(components)):
		components[i] = remap(i, 0, max(1, len(components) - 1), -1.0, 1.0)
	components.shuffle()
	var index := 0
	for attrname in ItemInfo.Attribute:
		prefs[ItemInfo.Attribute[attrname]] = components[index]
		index += 1
	desire = desire_range.x + randf() * (desire_range.y - desire_range.x)
	var prefstrings := PackedStringArray()
	var disprefstrings := PackedStringArray()
	for attr in get_n_most_desires(3, true):
		prefstrings.append(ItemInfo.AttrNames[attr])
	for attr in get_n_most_desires(3, false):
		disprefstrings.append(ItemInfo.AttrNames[attr])
	$MoodIndicator.text = "Likes: {prefs}\nDislikes: {disprefs}\n{pickiness}".format({
		prefs = ", ".join(prefstrings),
		disprefs = ", ".join(disprefstrings),
		pickiness = describe_desire(desire),
	})
	$MoodIndicator.top_level = false
	$MoodIndicator.popup_at($MoodIndicator.global_position)

func register_debug_info(_dp: DebugPanel):
	DebugPanel.monitor("Customer {0} state".format([self]), self, &"state")
	DebugPanel.monitor("Customer {0} target".format([self]), self, &"target")

func get_desire_for(stack: ItemStack) -> float:
	var total := 0.0
	var attrs := stack.combined_attributes
	var max_attr := 1.0
	for attr in attrs:
		if attrs[attr] > max_attr:
			max_attr = float(attrs[attr])
	for attr in attrs:
		total += prefs[attr] * attrs[attr] / max_attr
	if stack.item.is_category(ItemInfo.Category.CONTAINER):
		var contents_total := 0.0
		for content in stack.contents:
			contents_total += get_desire_for(content)
		if contents_total > total:
			total = contents_total
	return total

func get_sale_price_for(stack: ItemStack) -> int:
	var diff_des := maxf(0.0, get_desire_for(stack) - desire)
	return int(ceil(desire_excess_bonus ** diff_des * stack.sell_price))

func perform_purchase(stack: ItemStack):
	Global.state.gold += get_sale_price_for(stack)
	Global.state.inc_counter(&"purchases_made", stack)

func get_n_most_desires(n: int = 1, top: bool = true) -> Array[ItemInfo.Attribute]:
	var pairs := []
	for attr in prefs:
		pairs.append([prefs[attr], attr])
	if top:
		# NB: we want this sort descending, thus >
		pairs.sort_custom(func(lpair: Array, rpair: Array): return lpair[0] > rpair[0])
	else:
		pairs.sort_custom(func(lpair: Array, rpair: Array): return lpair[0] < rpair[0])
	var ret: Array[ItemInfo.Attribute] = []
	for i in range(n):
		ret.append(pairs[i][1])
	return ret

static func describe_desire(des: float) -> String:
	if des <= -0.5:
		return "not picky at all"
	elif des <= 0.0:
		return "a bit picky"
	elif des <= 0.5:
		return "quite picky"
	else:
		return "very picky"

func _physics_process(delta: float) -> void:
	time_in_scene += delta
	if time_in_scene > max_existing_time:
		push_warning("Customer ", self, ": ran out of time (stuck?). Last state: ", state)
		# pay for our goods if we have them
		if item and item.stack:
			owner.perform_purchase(item.stack)
		queue_free()
		return

	var new_state = state.tick(delta)
	while new_state:
		# Loop to give zero-frame delays to things like ChooseState. This somewhat
		# complicates frame timing decisions for some other things like Dwell, but
		# not in ways that matter much.
		# print(self, ' enters state ', new_state)
		state = new_state
		new_state = state.tick(delta)

	# this is OK to put above forces; we don't integrate in this callback anyway,
	# so the result won't change. (That happens in _integrate_forces().)
	var move_speed := linear_velocity.length() / 3.0
	$AnimationTree["parameters/carry/move_speed/scale"] = move_speed
	$AnimationTree["parameters/empty/move_speed/scale"] = move_speed
	$AnimationTree["parameters/empty/idle_blend/blend_amount"] = \
			clamp(linear_velocity.length(), 0, 1)

	if target:
		var dir: Vector3 = (position - target).normalized()
		var motion := Vector2(dir.x, dir.z) * movement_speed
		apply_central_force(
				(-Vector3(motion.x, 0, motion.y))\
					.clamp(-Vector3.ONE, Vector3.ONE) * movement_force
		)
	if linear_velocity.length_squared() >= 0.3:
		var current := basis.get_rotation_quaternion()
		var desired := Quaternion(Vector3.BACK, linear_velocity.normalized())
		var next := current.slerp(desired, turn_alpha)
		basis = Basis(next)
