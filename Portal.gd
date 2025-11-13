# Portal.gd (Script attached to your Area2D node)
extends Area2D

@export_file("*.tscn") var next_level_path: String = "" 
@export var required_soul_percent: float = 0.9  # 90% souls required by default

func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return

	if not next_level_path or next_level_path.is_empty():
		print("ERROR: next_level_path is not set for the portal!")
		return

	var current_percent := float(GameManager.soul) / float(GameManager.souls_required)
	if current_percent < required_soul_percent:
		print("Portal locked! Not enough souls collected.")
		_show_portal_message("You need more souls to progress!")
		return

	call_deferred("_change_scene")


func _show_portal_message(text: String) -> void:
	# Use the current scene root
	var label = get_tree().current_scene.get_node("Player/CanvasLayer/PortalMessage")
	if label:
		label.text = text
		label.visible = true
		
		# Hide after 2 seconds
		await hide_timer(label, 2.0)



# Helper function for Godot 4
func hide_timer(label: Label, seconds: float) -> void:
	var timer = Timer.new()
	timer.wait_time = seconds
	timer.one_shot = true
	add_child(timer)
	timer.start()
	await timer.timeout
	label.visible = false
	timer.queue_free()



# New function that handles the actual scene transition
func _change_scene() -> void:
	# We are now in a safe context to remove nodes and change scenes.
	get_tree().change_scene_to_file(next_level_path)
