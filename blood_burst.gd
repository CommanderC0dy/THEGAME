extends GPUParticles2D

@onready var cleanup_timer := Timer.new()

func _ready():
	# Ensure one-shot burst
	emitting = true
	cleanup_timer.wait_time = lifetime + 0.5
	cleanup_timer.one_shot = true
	add_child(cleanup_timer)
	cleanup_timer.timeout.connect(queue_free)
	cleanup_timer.start()
