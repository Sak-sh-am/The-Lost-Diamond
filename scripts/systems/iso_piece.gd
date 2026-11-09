class_name IsoPiece
extends Node2D
## One drawable chunk of the isometric world (a wall cell, a piece of furniture, a glass
## panel...). Canvas items cache their draw commands, so static pieces cost nothing per
## frame. Depth order comes from z_index, which IsoWorld derives from the piece's cell.

var painter: Callable


func _draw() -> void:
	if painter.is_valid():
		painter.call(self)
