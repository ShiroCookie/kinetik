class_name Reach
extends RefCounted
## Finds out how long the player's arms are: both arms out to the sides, held
## for a moment. Works in any direction the player looks.

## From the middle of the body to the shoulder, and its height, as a share of
## the body height.
const SHOULDER := Vector2(0.1, 0.82)
## Shoulder to fist as a share of the body height, as long as nobody measured.
const USUAL := 0.35
const SHORTEST := 0.25
const LONGEST := 0.42
## So long the arms must stay out.
const STEADY := 0.6
## Both fists are about as high as the shoulders, and the head is in the middle.
const LEVEL := 0.14
const MIDDLE := 0.12

## Length of the longest arms seen so far, 0 = none yet.
var arm := 0.0
var _height := 1.75
## [arm length, seconds] of the last frames.
var _recent: Array = []
var _time := 0.0


func _init(height: float) -> void:
	_height = height


static func usual(height: float) -> float:
	return height * USUAL


## Call once per frame with places in the room. Returns true once it knows.
func look(head: Vector3, left: Vector3, right: Vector3, delta: float) -> bool:
	var length := _length(head, left, right)
	if length == 0.0:
		_recent.clear()
		_time = 0.0
		return arm > 0.0
	_recent.append([length, delta])
	_time += delta
	while _time - _recent[0][1] >= STEADY:
		_time -= _recent.pop_front()[1]
	if _time >= STEADY:
		# The shortest of this moment: swinging or a glitch adds nothing.
		arm = maxf(arm, _recent.map(func(r): return r[0]).min())
	return arm > 0.0


## 0 if this is not somebody holding both arms out to the sides.
func _length(head: Vector3, left: Vector3, right: Vector3) -> float:
	var shoulder := head.y - 0.11 * _height
	if absf(left.y - shoulder) > LEVEL * _height or absf(right.y - shoulder) > LEVEL * _height:
		return 0.0
	var middle := (left + right) / 2.0 - head
	if Vector2(middle.x, middle.z).length() > MIDDLE * _height:
		return 0.0
	var length := left.distance_to(right) / 2.0 - SHOULDER.x * _height
	return length if length > SHORTEST * _height and length < LONGEST * _height else 0.0
