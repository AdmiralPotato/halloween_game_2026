@tool
class_name FurniCupcakeLiner
extends FurniStation

var interacting_player: Player = null


func interact(player: Player):
	interacting_player = player
	Global.cupcake_ui.open()
	Global.cupcake_ui.connect("select_liner", _on_select_liner)
	Global.cupcake_ui.connect("cancel", _on_cancel)


func unsubscribe() -> void:
	interacting_player = null
	Global.cupcake_ui.disconnect("select_liner", _on_select_liner)
	Global.cupcake_ui.disconnect("cancel", _on_cancel)


func apply_new_liner_to_item(destination_stack: ItemStack, linter_stack: ItemStack):
	destination_stack.modifiers = destination_stack.modifiers.filter(
		func(m): return !m.item.matches_spec('CUPCAKE_LINER')
	)
	destination_stack.modifiers.append(linter_stack)
	destination_stack.emit_changed()


func _on_select_liner(liner_modifier: ItemInfo) -> void:
	print("OMG A LINER!!", liner_modifier)
	if !interacting_player:
		print("How was there no interacting player? Stopping before chaos")
		return

	var held = interacting_player.held_object
	interacting_player = null
	var liner_stack = ItemStack.new(liner_modifier)
	if held and held.stack.item.matches_spec('cupcake_pan'):
		var has_any_product := false
		for substack in held.stack.contents:
			if substack.item.matches_spec('PRODUCT'):
				has_any_product = true
				apply_new_liner_to_item(substack, liner_stack)
				held.stack.emit_changed()
		if !has_any_product:
			held.stack.modifiers = [liner_stack] as Array[ItemStack]
			held.stack.emit_changed()
	elif held and held.stack.item.matches_spec('cupcake'):
		apply_new_liner_to_item(held.stack, liner_stack)
	else:
		print('But the player was not holding a cupcake or cupcake pan so it cannot be added')
	unsubscribe()


func _on_cancel() -> void:
	print("Liner UI canceled")
	interacting_player = null
	unsubscribe()
