class_name CameraMultiPlayer
extends Marker3D

const CAMERA_MIN = Vector3(0, 9, 4.5) ## Vector3(0, 2.5, 0.5)
const CAMERA_MAX = Vector3(0, 30, 17) ## Vector3(0, 9, 4.5)

## How fast the camera can move in and out
@export var camera_speed := 0.025


func get_bounds() -> AABB:
	var result := AABB()
	var players: Array[Player] = Global.players.values()
	var first_player = players.pop_front();
	result.position = first_player.position
	for player in players:
		result = result.expand(player.position)
	return result


func _process(_delta: float) -> void:
	var camera_input := Input.get_axis("camera_in", "camera_out")
	if camera_input != 0:
		Global.camera_zoom = clamp(Global.camera_zoom + (camera_input * camera_speed), 0, 1)
	var bounds = get_bounds()
	position = bounds.get_center()
	$CameraMultiPlayer.position = lerp(CAMERA_MIN, CAMERA_MAX, Global.camera_zoom)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera_reset"):
		Global.camera_zoom = 0.5
		get_viewport().set_input_as_handled()
