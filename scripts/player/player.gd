class_name Player
extends Actor
## The detective. WASD / arrow keys move in SCREEN directions, which are converted to grid
## directions for the isometric world. Collision is resolved by IsoWorld.move().

const SPEED := 3.6
const RADIUS := 0.27

var world: IsoWorld = null
var controls_enabled: bool = true
var others: Callable = Callable()       # returns Array of Vector2 positions of other characters
var _step_timer: float = 0.0


func _ready() -> void:
	actor_name = "Detective"


func screen_to_grid_dir(v: Vector2) -> Vector2:
	## right (1,0) -> grid (1,-1); down (0,1) -> (1,1); up (0,-1) -> (-1,-1); left (-1,0) -> (-1,1)
	return Vector2(v.x + v.y, v.y - v.x)


func _process(delta: float) -> void:
	var iv := Vector2.ZERO
	if controls_enabled:
		iv = Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_up", "move_down"))
	var was_moving: bool = moving
	moving = false
	if iv.length() > 0.01 and world != null:
		var gdir: Vector2 = screen_to_grid_dir(iv).normalized()
		facing = gdir
		var others_list: Array = others.call() if others.is_valid() else []
		var step_dt: float = minf(delta, 0.04)   # a lag spike must never let the player tunnel through thin glass
		var np: Vector2 = world.move(gpos, gdir * SPEED * step_dt, RADIUS, others_list)
		if np.distance_to(gpos) > 0.0005:
			moving = true
			set_gpos(np)
			z_index = world.depth_for(gpos)
			_step_timer -= delta
			if _step_timer <= 0.0:
				_step_timer = 0.34
				Sfx.play("step", -22.0, randf_range(0.9, 1.1))
	if was_moving != moving:
		queue_redraw()
	super._process(delta)
