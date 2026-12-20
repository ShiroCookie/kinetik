class_name StatsStore
extends RefCounted
## Keeps every finished session in user://kinetik_stats.json and derives
## streaks, the weekly goal and the last 7 days from it.

const PATH := "user://kinetik_stats.json"

var weekly_goal_min := 60
var sessions: Array = []
var path := PATH


func load_file(p_path := PATH) -> void:
	path = p_path
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		weekly_goal_min = int(parsed.get("weekly_goal_min", 60))
		sessions = parsed.get("sessions", [])


func save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"weekly_goal_min": weekly_goal_min, "sessions": sessions}, " "))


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


func total_kcal() -> float:
	var s := 0.0
	for e in sessions:
		s += float(e["kcal"])
	return s
