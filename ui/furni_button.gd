class_name FurniButton
extends Button

@export var furni: FurniInfo:
	set(info):
		furni = info
		if furni:
			text = furni.name

func _ready() -> void:
	if furni:
		var reg_entry = furni.scene;
		var mesh = reg_entry.instantiate()
		%SubViewport.add_child(mesh)
		%SubViewport.render_target_update_mode = SubViewport.UpdateMode.UPDATE_ALWAYS
		await RenderingServer.frame_post_draw
		%SubViewport.render_target_update_mode = SubViewport.UpdateMode.UPDATE_DISABLED
