class_name Painter
extends Node2D
## A layer that draws whatever its callable draws, only when queue_redraw() is called.
## Lets a scene keep static scenery on layers that are drawn once, and redraw only the
## parts that move. The callable gets this node, to draw on.

var paint: Callable
var s0 := 0.0     # optional: where along the track a chunk starts (endless mode)


func _init(p_paint: Callable, p_s0 := 0.0) -> void:
	paint = p_paint
	s0 = p_s0


func _draw() -> void:
	paint.call(self)
