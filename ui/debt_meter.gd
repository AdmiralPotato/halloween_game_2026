extends Control

func _process(_delta: float) -> void:
	if $ProgressBar.value != Global.state.gold:
		$ProgressBar.value = Global.state.gold
