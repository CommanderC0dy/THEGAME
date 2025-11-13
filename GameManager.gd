extends Node

# =====================
#  GAME STATE VARIABLES
# =====================
@export var score: int = 0
@export var soul: int = 0
@export var souls_required: int = 100  # total souls to collect in this level

# =====================
#  SIGNALS
# =====================
signal score_changed(new_value: int)
signal souls_changed(current: int, percent: float)
signal souls_filled()  # emitted when enough souls have been collected

# =====================
#  SCORE MANAGEMENT
# =====================
func add_point(amount: int = 1) -> void:
	score += amount
	print("Score:", score)
	emit_signal("score_changed", score)

# =====================
#  SOUL MANAGEMENT
# =====================
func add_soul(amount: int = 1) -> void:
	soul += amount

	# Clamp to maximum required
	if soul >= souls_required:
		soul = souls_required
		emit_signal("souls_filled")

	# Calculate progress percent
	var percent := float(soul) / float(souls_required)
	print("Souls:", soul, "(", int(percent * 100), "% )")
	emit_signal("souls_changed", soul, percent)

func spend_souls(amount: int) -> bool:
	if soul >= amount:
		soul -= amount
		var percent := float(soul) / float(souls_required)
		emit_signal("souls_changed", soul, percent)
		return true
	else:
		return false

func reset_souls() -> void:
	soul = 0
	emit_signal("souls_changed", soul, 0.0)

# =====================
#  LEVEL SETUP
# =====================
func setup_level(enemies: Node) -> void:
	if enemies:
		var enemy_count := enemies.get_child_count()
		souls_required = max(enemy_count, 1)  # avoid division by zero
		reset_souls()
		print("Souls required for this level:", souls_required)
	else:
		push_warning("Enemies node not found!")

# =====================
#  PORTAL MESSAGE HELPERS (Godot 4)
# =====================
func _show_portal_message(text: String) -> void:
	var label = get_tree().get_root().get_node("CanvasLayer/PortalMessage") # Adjust path if needed
	if label:
		label.text = text
		label.visible = true
		await hide_timer(label, 2.0)  # hide after 2 seconds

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
