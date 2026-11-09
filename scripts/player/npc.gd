class_name Npc
extends Actor
## A suspect. Stands still, slowly turns to face the detective when close.

var suspect_id: String = ""
var player: Actor = null


func _process(delta: float) -> void:
	if player != null and gpos.distance_to(player.gpos) < 3.2:
		var want: Vector2 = (player.gpos - gpos).normalized()
		if facing.distance_to(want) > 0.08:
			facing = facing.lerp(want, minf(1.0, delta * 6.0)).normalized()
			queue_redraw()
	super._process(delta)
