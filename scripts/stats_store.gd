class_name StatsStore
extends RefCounted
## Keeps every finished session in user://kinetik_stats.json and derives
## streaks, the weekly goal and the last 7 days from it.

const PATH := "user://kinetik_stats.json"

var weekly_goal_min := 60
var sessions: Array = []
## How many trainings of the plan are done.
var plan_step := 0
## The last punches of every kind as [seen, clean], see Technique.
var technique := {}
## So many are remembered, older ones fade.
const MEMORY := 40.0
var path := PATH


func load_file(p_path := PATH) -> void:
	path = p_path
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		weekly_goal_min = int(parsed.get("weekly_goal_min", 60))
		plan_step = int(parsed.get("plan_step", 0))
		sessions = parsed.get("sessions", [])
		technique = _read_technique(parsed.get("technique"))


## Older files have none, and damaged entries are left out.
static func _read_technique(saved: Variant) -> Dictionary:
	var out := {}
	if saved is Dictionary:
		for id: String in Technique.NAMES:
			var v: Variant = saved.get(id)
			if v is Array and v.size() == 2 and v[0] is float and v[1] is float and v[0] >= v[1] and v[1] >= 0.0:
				out[id] = v
	return out


## Remembers the punches of a finished block.
func learn(block: Technique) -> void:
	if block.timed == 0:
		return
	var now := block.short()
	for id: String in now:
		var old: Array = technique.get(id, [0.0, 0.0])
		var seen: float = old[0] + now[id][0]
		var keep := minf(1.0, MEMORY / maxf(1.0, seen))
		technique[id] = [snappedf(seen * keep, 0.01), snappedf((old[1] + now[id][1]) * keep, 0.01)]


func save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"weekly_goal_min": weekly_goal_min, "plan_step": plan_step, "sessions": sessions, "technique": technique}, " "))


func add_session(kind: String, stats: Dictionary) -> void:
	var hits: int = stats["perfect"] + stats["good"] + stats["ok"]
	sessions.append({
		"date": today(),
		"kind": kind,
		"seconds": roundi(stats["seconds"]),
		"kcal": snappedf(stats["kcal"], 0.1),
		"score": stats["score"],
		"hits": hits,
		"punches": stats["punches"],
		"squats": stats["squats"],
		"top_speed": snappedf(stats.get("top_speed", 0.0), 0.01),
		"rank": rank(stats),
	})
	save()


func set_goal(minutes: int) -> void:
	weekly_goal_min = clampi(minutes, 15, 600)
	save()


## Local calendar day of a unix time, as "YYYY-MM-DD".
static func day_of(unix: float) -> String:
	var bias_min: int = Time.get_time_zone_from_system().get("bias", 0)
	return Time.get_date_string_from_unix_time(int(unix) + bias_min * 60)


static func today() -> String:
	return day_of(Time.get_unix_time_from_system())


static func day_offset(days: int) -> String:
	return day_of(Time.get_unix_time_from_system() - days * 86400)


func minutes_on(day: String) -> float:
	var s := 0.0
	for e in sessions:
		if e["date"] == day:
			s += float(e["seconds"]) / 60.0
	return s


## Days in a row with at least one session, counting back from today
## (or from yesterday if nothing was played today yet).
func streak() -> int:
	var days := {}
	for e in sessions:
		days[e["date"]] = true
	var start := 0 if days.has(today()) else 1
	var n := 0
	while days.has(day_offset(start + n)):
		n += 1
	return n


## Minutes since Monday of the current week.
func week_minutes() -> float:
	var weekday: int = Time.get_date_dict_from_unix_time(
		int(Time.get_unix_time_from_system()) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)["weekday"]
	var since_monday := (weekday + 6) % 7
	var total := 0.0
	for d in since_monday + 1:
		total += minutes_on(day_offset(d))
	return total


## Minutes for each of the last 7 days, oldest first.
func last7() -> Array:
	var out := []
	for d in range(6, -1, -1):
		out.append(minutes_on(day_offset(d)))
	return out


func best_score(kind: String) -> int:
	var best := 0
	for e in sessions:
		if e["kind"] == kind:
			best = maxi(best, int(e["score"]))
	return best


## Best score of one kind on one day, e.g. today's challenge.
func best_on(kind: String, day: String) -> int:
	var best := 0
	for e in sessions:
		if e["kind"] == kind and e["date"] == day:
			best = maxi(best, int(e["score"]))
	return best


## Hardest punch ever in m/s.
func best_speed() -> float:
	var best := 0.0
	for e in sessions:
		best = maxf(best, float(e.get("top_speed", 0.0)))
	return best


## S, A, B, C or D: how much of what came was hit, dodged and blocked.
static func rank(t: Dictionary) -> String:
	var got: float = t["perfect"] + t["good"] * 0.8 + t["ok"] * 0.5 + t["dodges"] + t.get("guards_ok", 0) + t.get("poses_ok", 0)
	var all: float = t["punches"] + t["obstacles"] + t.get("guards", 0) + t.get("poses", 0)
	var q := got / maxf(1.0, all)
	for step: Array in [[0.95, "S"], [0.85, "A"], [0.7, "B"], [0.5, "C"]]:
		if q >= step[0]:
			return step[1]
	return "D"


func total_kcal() -> float:
	var s := 0.0
	for e in sessions:
		s += float(e["kcal"])
	return s
