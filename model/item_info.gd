@tool
class_name ItemInfo
extends Resource

enum StorageType {
	BAG,
	FRIDGE,
	FREEZER,
	CRATE,
	JAR,
	PAN_STAND,
}

enum Category {
	BASE,
	MODIFIER,
	PRODUCT,
	FILLING,
	DECORATION,
	DOODAD,
	CONTAINER,
	CUPCAKE_LINER,
	SHOP,
	GOOP,
	COOKIE_FINISHER,
	CUPCAKE_FINISHER,
	CAKE_FINISHER
}

enum Attribute {
	# Colors
	PALE,
	RED,
	ORANGE,
	BROWN,
	YELLOW,
	GREEN,
	BLUE,
	PURPLE,
	VARIEGATED,
	# Textures
	MOIST,
	SOFT,
	CRUMBLY,
	POP,
	# Flavors
	NUTTY,
	SAVORY,
	CHOCOLATEY,
	FRUITY,
	MINTY,
	SALTY,
	SWEET,
	TART,
	FLORAL,
}

const AttrNames: Dictionary[Attribute, String] = {
	Attribute.PALE: "Pale",
	Attribute.RED: "Red",
	Attribute.ORANGE: "Orange",
	Attribute.BROWN: "Brown",
	Attribute.YELLOW: "Yellow",
	Attribute.GREEN: "Green",
	Attribute.BLUE: "Blue",
	Attribute.PURPLE: "Purple",
	Attribute.VARIEGATED: "Variegated",
	Attribute.MOIST: "Moist",
	Attribute.SOFT: "Soft",
	Attribute.CRUMBLY: "Crumbly",
	Attribute.POP: "Pop",
	Attribute.NUTTY: "Nutty",
	Attribute.SAVORY: "Savory",
	Attribute.CHOCOLATEY: "Chocolatey",
	Attribute.FRUITY: "Fruity",
	Attribute.MINTY: "Minty",
	Attribute.SALTY: "Salty",
	Attribute.SWEET: "Sweet",
	Attribute.TART: "Tart",
	Attribute.FLORAL: "Floral",
}

const TIER_COSTS: Dictionary[int, int] = {1: 10, 2: 25, 3: 50, 4: 100, 5: 500}
const PER_EACH_MOD_BASE: float = 1.1
const PER_UNIQUE_MOD_BASE: float = 1.25
const PER_CRAFT_BASE: float = 1.5

## Name of this kind of item. May be used in Recipes.
@export var name: String = ""
## Name used in print-outs and displays for player reference.
@export var display_name: String = ""
## Containers in which this kind of item can be stored.
@export var storage_type: StorageType = StorageType.BAG
## Categories of items; control logic in various ways. For example, only CONTAINER
## may have contents; only PRODUCT can be sold; etc.
@export var categories: Array[Category] = []
## Cost tier of item; see TIER_COSTS
@export_range(0, 5, 1) var cost_tier: int = 0
## Base sell price.
@export_range(1, 100, 1) var sell_price: int = 5
## Maximum amount of this item that can be manipulated as one "stack" (in hand or
## inside furniture).
@export_range(1, 50, 1, "or_greater") var max_stack_size: int = 1
## Attributes this kind of item *intrinsically* has. Ingredients and modifiers
## contribute these to the combined_attributes of their ItemStacks.
@export var attributes: Dictionary[Attribute, int] = {}
## Groups this kind of item belongs to. These can be used as aliases for multiple
## kinds of items in Recipes.
@export var groups: PackedStringArray = PackedStringArray()
## Classification of this item; meant to be used to sort ascending in user-
## facing item enumerations.
@export var sort: int = 0
## Group names of items that can be put into this container, if the item itself
## allows it. Only relevant if not [any_contents].
@export var allowed_contents: PackedStringArray = PackedStringArray()
## Group names of items that can be put into finishers on this item as a product
@export var allowed_finishers: Array[Category] = []
## If true, all contents are allowed, and allowed_contents is ignored.
@export var any_contents: bool = true
## Group names of containers allowed to contain this item, if the container
## itself also allows it. Only relevant if not [any_container].
@export var allowed_containers: PackedStringArray = PackedStringArray()
## If true, all containers are allowed, and  allowed_containers is ignored.
@export var any_container: bool = true
## Amount provided in a single purchase from the shop (if this item can be
## purchased there).
@export var buy_count: int = 20
## Determines whether it should spawn as a source node rather than a stack
## when purchased from the shop
@export var is_infinite: bool = false


const BUY_COUNTS = {
	DEFAULT_BUY_COUNT = 20,
	FLOWER_BUY_COUNT = 6,
	FLAVORING_BUY_COUNT = 100,
}
const MAX_STACK_SIZES = {
	FLAVORING_STACK_SIZE = 10,
	CANDIED_FLOWERS_STACK_SIZE = 8,
	SPRINKLES_STACK_SIZE = 8,
	HARD_CANDY_SHAPES_STACK_SIZE = 4,
}

static func from_json(label: String, d: Dictionary, variants: Dictionary = {}) -> ItemInfo:
	var info = ItemInfo.new()
	info.name = label
	info.display_name = d.get("human_name", "")
	info.storage_type = StorageType[d.get("storage_type", "BAG")]
	info.categories.assign(d.get("categories", []).map(
			func(cat: String): return Category[cat]
	))
	info.allowed_finishers.assign(d.get("allowed_finishers", []).map(
			func(cat: String): return Category[cat]
	))

	info.is_infinite = d.get("is_infinite", false)

	var cost_tier = d.get("cost_tier")
	info.cost_tier = cost_tier if cost_tier != null else 0

	info.buy_count = BUY_COUNTS.DEFAULT_BUY_COUNT
	if 'buy_count' in d:
		if typeof(d.buy_count) == TYPE_STRING:
			info.buy_count = BUY_COUNTS.get(d.buy_count, 1)
		else:
			info.buy_count = d.buy_count

	var max_stack_size = d.get("max_stack_size", 1)
	if typeof(max_stack_size) == TYPE_STRING:
		max_stack_size = MAX_STACK_SIZES.get(max_stack_size, 1)
	info.max_stack_size = max_stack_size
	var attrs = d.get("attributes", {})
	if typeof(attrs) == TYPE_STRING and attrs == "from_recipe":
		# recipe outputs already receive merged attrs; no need to specify any
		# intrinsic ones here.
		attrs = {}
	for attr in attrs:
		info.attributes[Attribute[attr.to_upper()]] = attrs[attr]
	var variant = variants.get(info.name)
	if variant:
		info.groups.append(variant.parent)
	for group in d.get('groups', []):
		info.groups.append(group)
	info.sort = d.get("sort", 0)
	if "allowed_contents" in d:
		info.any_contents = false
		info.allowed_contents = PackedStringArray(d.allowed_contents)
	else:
		info.any_contents = true
	if "allowed_containers" in d:
		info.any_container = false
		info.allowed_containers = PackedStringArray(d.allowed_containers)
	else:
		info.any_container = true
	return info

func is_category(cat: Category) -> bool:
	return cat in categories

func matches_spec(spec: String) -> bool:
	return (
		name == spec
		or spec in groups
		or (
			spec in Category
			and Category[spec] in categories
		)
	)

func matches_any_spec(specs: PackedStringArray) -> bool:
	for spec in specs:
		if matches_spec(spec):
			return true
	return false

func matches_finishers(cats: Array[Category]) -> bool:
	for cat in cats:
		if cat in allowed_finishers:
			return true
	return false

func can_contain(content: ItemInfo) -> bool:
	return (
		(any_contents or content.matches_any_spec(allowed_contents))
		and (content.any_container or matches_any_spec(allowed_containers))
	)

static func process_texture_string(texture_path: String) -> Texture2D:
	var parts: PackedStringArray = texture_path.split("@", true, 2)
	var result_texture = ResourceLoader.load(parts[0], "Texture2D")
	if parts.size() > 1:
		var atlas := AtlasTexture.new()
		var size: Vector2 = result_texture.get_size()
		var coords := Array(parts[1].split(",", true, 2))
		var spans := coords.map(func(part: String): return part.split("/", true, 2))
		var cell := size / Vector2(float(spans[0][1]), float(spans[1][1]))
		var index := Vector2i(int(spans[0][0]), int(spans[1][0]))
		atlas.atlas = result_texture
		atlas.region = Rect2(Vector2(index) * cell, cell)
		result_texture = atlas
	return result_texture

var actual_cost: int:
	get:
		return TIER_COSTS.get(cost_tier, 0)
