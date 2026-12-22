extends Button
## A thin pill button for the slim command bars (owner, 22 Dec: "thinner, more gameplay area").
## It looks 18 px tall, but on touch it also answers `reach` px above itself, so a finger still
## has 48 dp to hit. TouchPad asks _has_point too, so the stick never takes that touch.

var reach := 0.0

func _has_point(p: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).grow_individual(1.0, reach, 1.0, 4.0).has_point(p)
