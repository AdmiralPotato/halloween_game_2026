class_name Shop
extends PanelContainer

const ITEM_BUTTON = preload("res://ui/item_button.tscn")
const FURNI_BUTTON = preload("res://ui/furni_button.tscn")

signal purchase_item(item: ItemInfo)
signal purchase_furni(furni: FurniInfo)
signal purchase_upgrade(upgrade: UpgradeData)

var last_focused;

class UpgradeData:
	var name: String
	var description: String
	var cost: int
	var callback: Callable
	func _init(
		_name: String,
		_description: String,
		_cost: int,
		_callback: Callable,
	):
		name = _name
		description = _description
		cost = _cost
		callback = _callback

var upgrades: Array[UpgradeData] = [
	UpgradeData.new(
		"Upgrade Shop Width",
		"Make your bakery wider by 1 tile! Don't worry about it, it's just bigger on the inside.",
		1000,
		func():
			print("yeah shop width upgrade")
			print("TODO: Regenerate/move counter-tops on shop size change!!")
			(get_parent() as MapBase).number_of_tiles.x += 1,
	),
	UpgradeData.new(
		"Upgrade Shop Depth",
		"Make your bakery deeper by 1 tile! Don't worry about it, it's just bigger on the inside.",
		1000,
		func():
			print("yeah shop depth upgrade")
			print("TODO: Regenerate/move counter-tops on shop size change!!")
			(get_parent() as MapBase).number_of_tiles.y += 1,
	),
];

func _ready() -> void:
	Global.shop_ui = self
	for upgrade in upgrades:
		var button: Button = Button.new()
		button.text = upgrade.name
		var on_focus := focus_upgrade.bind(upgrade)
		button.focus_entered.connect(on_focus)
		button.pressed.connect(on_focus)
		%Upgrades.add_child(button)
	for info in Global.registry.get_items_by_sort(ItemInfo.Category.SHOP):
		if info.cost_tier != 0:
			var button: ItemButton = ITEM_BUTTON.instantiate()
			button.item = info
			var on_focus := focus_item.bind(info)
			button.focus_entered.connect(on_focus)
			button.pressed.connect(on_focus)
			%Items.add_child(button)
	for furni in Global.registry.furnis:
		var info: FurniInfo = Global.registry.furnis[furni]
		if info.cost:
			var button: FurniButton = FURNI_BUTTON.instantiate()
			button.furni = info
			var on_focus := focus_furni.bind(info)
			button.focus_entered.connect(on_focus)
			button.pressed.connect(on_focus)
			%Furniture.add_child(button)


func focus_item (item: ItemInfo) -> void:
	print('Shop: Item focused', item)
	last_focused = item
	var category_values = ItemInfo.Category.keys();
	var categories: Array[String] = []
	for i in item.categories:
		categories.append(str(category_values[i]).to_lower())
	%DescriptionText.text = str(
		'Name: ', item.display_name,
		'\nPrice: ', item.actual_cost * item.buy_count,
		'\nCategories: ', ", ".join(categories),
	)


func focus_furni (furni: FurniInfo) -> void:
	print('Shop: Furni focused', furni)
	last_focused = furni
	%DescriptionText.text = str(
		'Name: ', furni.name,
		'\nPrice: ', furni.cost,
	)


func focus_upgrade (upgrade: UpgradeData) -> void:
	print('Shop: Upgrade focused', upgrade)
	last_focused = upgrade
	%DescriptionText.text = str(
		'Name: ', upgrade.name,
		'\t\tPrice: ', upgrade.cost,
		'\nDescription: ', upgrade.description,
	)

func open () -> void:
	visible = true
	var first_shop_item = %Items.get_child(0)
	first_shop_item.grab_focus()


func close () -> void:
	visible = false
	%ScrollContainer.scroll_vertical = 0


func attempt_charge(cost: int) -> bool:
	var GoldOverlay = (get_parent() as MapBase).get_node('GoldOverlay')
	if Global.state.gold < cost:
		GoldOverlay.flash()
		return false
	GoldOverlay.flash(Color.WHITE)
	Global.state.gold -= cost
	return true


func _unhandled_input(event: InputEvent) -> void:
	if !visible:
		return
	if (
		event.is_action_pressed("pickup")
		or event.is_action_pressed("ui_accept")
	):
		get_viewport().set_input_as_handled()
		if last_focused is ItemInfo:
			var full_cost: int = last_focused.actual_cost * last_focused.buy_count
			if !attempt_charge(full_cost):
				return
			purchase_item.emit(last_focused)
		if last_focused is FurniInfo:
			if !attempt_charge(last_focused.cost):
				return
			purchase_furni.emit(last_focused)
		if last_focused is UpgradeData:
			if !attempt_charge(last_focused.cost):
				return
			last_focused.callback.call()
			purchase_upgrade.emit(last_focused)
