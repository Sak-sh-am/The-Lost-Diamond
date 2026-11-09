class_name Level1
extends LevelBase
## Level 1 - The Crime Scene. All behaviour lives in LevelBase; this class only supplies
## the layout. Levels 2 and 3 will do the same with their own layout scripts.


func get_layout() -> Dictionary:
	return Level1Layout.data()


func level_number() -> int:
	return 1
