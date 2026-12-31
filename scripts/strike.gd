class_name Strike
## Decides whether a fist hits a target and how clean the punch is.
##
## Clean punches (right hand, right direction) count from a bit further away.
## Everything else needs real contact and real force, so hands that only move
## around in the guard never destroy a target by accident.

const FIST_RADIUS := 0.06
## Distance fist to orb centre: touching, and with help for clean punches.
const CONTACT := Target.RADIUS + FIST_RADIUS
const ASSIST := 0.27
const MIN_SPEED := 1.5
## Slower than this a fist only trembles, so its direction says nothing.
const MOVING := 1.0
## People punch up to a tenth of a second early or late. Within this time a
## clean punch through the place where the orb should be hit counts as well.
const EARLY := 0.14
## Hooks and uppercuts take a longer way, so people are further off the beat.
const EARLY_SWING := 0.16
## Swings rarely pass right through the middle. What they miss across their way,
## up or down and in depth, counts only this much.
const ACROSS := 0.7
const LATE := 0.25
const THROUGH := 0.2
## After a hit the same fist rests this long, so one punch never takes two orbs.
const REST := 0.15
## From this speed on the extra distance applies.
const ASSIST_SPEED := 2.0
const PERFECT_SPEED := 2.2
## Punches in the wrong direction or with the wrong hand need this speed.
const WRONG_SPEED := 2.0
## Share of the motion that has to go sideways (hook), up (uppercut) or forward
## (straight). 0.6 = at least 37 degrees away from straight ahead: a straight
## punch that crosses over to the middle already goes 25 to 30 degrees sideways.
const HOOK_SHARE := 0.6
const UPPER_SHARE := 0.5
const STRAIGHT_SHARE := 0.77
## Bigger steps within one frame are tracking glitches.
const MAX_STEP := 0.4


## Returns {} for no hit, else {"rating": "perfect"|"good"|"ok", "hint": String}.
static func judge(target: Target, hand: Hand) -> Dictionary:
	var speed := hand.speed()
	if speed < MIN_SPEED:
		return {}
	var before := hand.last_position - target.last_position
	var now := hand.global_position - target.global_position
	var distance := _closest(before, now)
	var right_hand := hand.side == target.hand
	var swing := target.is_directional() and right_hand
	var reach := _closest(_across(target, before), _across(target, now)) if swing else distance
	if target.remaining < (EARLY_SWING if swing else EARLY) and target.remaining > -LATE:
		var from := hand.last_position - target.base
		var to := hand.global_position - target.base
		if _closest(_across(target, from), _across(target, to)) < THROUGH:
			reach = minf(reach, THROUGH)
	if reach > ASSIST:
		return {}
	if right_hand and (reach < CONTACT or speed > ASSIST_SPEED) and hand.motions().any(func(v: Vector3): return v.length() > MOVING and is_clean(target.kind, target.hand, v.normalized())):
		return {"rating": "perfect" if speed > PERFECT_SPEED else "good", "hint": ""}
	if distance > CONTACT or speed < WRONG_SPEED:
		return {}
	if swing and now.length() < before.length():
		# Still on its way in: the swing may turn into the right direction.
		return {}
	var hint := "ANDERE HAND"
	if right_hand:
		hint = {"jab": "GERADE!", "hook": "VON DER SEITE!", "upper": "VON UNTEN!"}[target.kind]
	return {"rating": "ok", "hint": hint}


## The distance as it counts for this kind of punch, see ACROSS.
static func _across(target: Target, d: Vector3) -> Vector3:
	match target.kind:
		"hook":
			return d * Vector3(1.0, ACROSS, ACROSS)
		"upper":
			return d * Vector3(ACROSS, 1.0, ACROSS)
	return d


## Does a motion in this direction fit the kind of punch?
static func is_clean(kind: String, side: String, dir: Vector3) -> bool:
	match kind:
		"hook":
			# A left hook travels to the right, a right hook to the left.
			return dir.x * (1.0 if side == "L" else -1.0) > HOOK_SHARE
		"upper":
			return dir.y > UPPER_SHARE
	return -dir.z > STRAIGHT_SHARE


## Smallest distance during the last frame, so fast punches cannot jump over
## a target. a, b: position of the fist relative to the target before and now.
static func _closest(a: Vector3, b: Vector3) -> float:
	var step := b - a
	if step.length() > MAX_STEP or step.length_squared() < 0.000001:
		return b.length()
	var t := clampf(-a.dot(step) / step.length_squared(), 0.0, 1.0)
	return (a + step * t).length()
