extends BaseMapNode
class_name FurniNode

var locked := false

## Called to see if this furni can be picked up.
##
## This method defers to the locked member variable; if you add more conditions
## under which the furni can or can't be taken, you may wish to `and super()`
## so that locked is still heeded.
func can_take() -> bool:
	return not locked


## Called instead of swapping with another furni.
##
## If this returns a Dictionary with {returned_node: FurniNode}, the swap itself is aborted.
## In theory, you can then do whatever you'd like with the given furni, which is probably in a
## player hand.
func swap(_other: FurniNode) -> Dictionary:
	return {}

## Called when you have been placed on a tile. Also called when you enter the
## scene, if you *are* in place on a Tilemap.
func unpack(_xy: Vector2i):
	$StaticBody3D/CollisionShape3D.disabled = false


## Called when you are taken away from a tile, back into someone's hand. Also
## called when you enter the scene, if you *aren't* in place on a Tilemap.

func pack(_xy: Vector2i):
	$StaticBody3D/CollisionShape3D.disabled = true


## Called when the player tries to pick up an item from this tile
func provide_item() -> ItemNode:
	return null


## Called when the player's cursor is on this tile; it should NOT modify the
## state of the tile, and the caller MUST NOT modify the node. The returned
## ItemNode should be in-tree and positioned as the "most prominent"--we may
## use it for tooltips.
func query_item() -> ItemNode:
	return null

## Called when the player tries to place an item on this tile; returns the item
## the player should be holding after this interaction.
func accept_item(item: ItemNode) -> ItemNode:
	return item


## Called by automation to check if an item can be taken from this; it should
## return either an empty array (nothing to take) or a one-element array of
## ItemNode which will likely be reparented. If this returns empty, automation
## won't poll this again until auto_take_ready is emitted.
func auto_take() -> Array[ItemNode]:
	return []

## Emit this when the state changes such that auto_take may begin succeeding.
signal auto_take_ready


## Called by automation to check if an item can be put into this; it should
## return true if the item was successfully placed. On false, the automation
## won't poll this again until auto_put_ready is emitted.
##
## The given ItemNode _should not_ change ownership, but may be mutated. In
## particular, if .stack is null afterward, this ItemNode should be deleted.
## This signal is independent of the return, but in general this method SHOULD
## NOT mutate item if it returns false.
func auto_put(item: ItemNode) -> bool:
	return false

## Emit this when the state changes such that auto_put may begin succeeding.
signal auto_put_ready


## Called when the player interacts with this tile.
func interact(_player: Player):
	pass


## Called by the tilemap when any adjacent tile is changed.
func neighbor_changed(xy: Vector2i, old: FurniNode, new: FurniNode):
	pass


## Get the tile offset from this one by offset, interpreted in local space. In
## general, "front" will be +Z (Vector3(0, 0, 1)) and up is +Y for most assets
## (where in Blender front will be -Y and up +Z). Useful for automation nodes,
## which need to find their oriented neighbors.
func tile_in_local_direction(offset: Vector3) -> FurniNode:
	var point := global_position + basis * offset
	var tile := Global.tilemap.to_tile_point(point)
	var furni := Global.tilemap.get_furni(tile)
	return furni


func _ready():
	if get_parent() is Tilemap:
		unpack((get_parent() as Tilemap).to_tile_point(global_position))
	else:
		pack((get_parent() as Tilemap).to_tile_point(global_position))
