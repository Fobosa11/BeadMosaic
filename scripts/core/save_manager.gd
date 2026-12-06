extends Node

## Persistent, fully offline profile: coins, energy, unlocked patterns, best
## scores and a couple of comfort options. No network calls, no ads, no IAP.

signal profile_changed

const SAVE_PATH := "user://beadmosaic_profile.cfg"
const SAVE_VERSION := 1
const ENERGY_MAX := 100
const ENERGY_REGEN_SECONDS := 150
const MAX_LEVELS := 12

var coins: int = 1225
var energy: int = 54
var energy_timestamp: int = 0
var unlocked_count: int = 1
var total_levels: int = 1
var best_moves: Dictionary = {}
var best_stars: Dictionary = {}
var selected_level: int = 0
var haptics_enabled: bool = true
var motion_enabled: bool = true


func _ready() -> void:
	load_profile()
	process_mode = Node.PROCESS_MODE_ALWAYS


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_profile()


func load_profile() -> void:
	var config := ConfigFile.new()
	var error := config.load(SAVE_PATH)
	if error != OK:
		energy_timestamp = _now()
		save_profile()
		return
	coins = int(config.get_value("profile", "coins", coins))
	energy = int(config.get_value("profile", "energy", energy))
	energy_timestamp = int(config.get_value("profile", "energy_timestamp", _now()))
	unlocked_count = maxi(1, int(config.get_value("profile", "unlocked_count", 1)))
	best_moves = config.get_value("profile", "best_moves", {})
	best_stars = config.get_value("profile", "best_stars", {})
	selected_level = maxi(0, int(config.get_value("profile", "selected_level", 0)))
	haptics_enabled = bool(config.get_value("comfort", "haptics", true))
	motion_enabled = bool(config.get_value("comfort", "motion", true))
	_regenerate_energy()


func save_profile() -> void:
	var config := ConfigFile.new()
	config.set_value("meta", "version", SAVE_VERSION)
	config.set_value("profile", "coins", coins)
	config.set_value("profile", "energy", energy)
	config.set_value("profile", "energy_timestamp", energy_timestamp)
	config.set_value("profile", "unlocked_count", unlocked_count)
	config.set_value("profile", "best_moves", best_moves)
	config.set_value("profile", "best_stars", best_stars)
	config.set_value("profile", "selected_level", selected_level)
	config.set_value("comfort", "haptics", haptics_enabled)
	config.set_value("comfort", "motion", motion_enabled)
	config.save(SAVE_PATH)


func refresh_energy() -> int:
	_regenerate_energy()
	return energy


func _regenerate_energy() -> void:
	var now := _now()
	if energy_timestamp <= 0:
		energy_timestamp = now
		return
	if energy >= ENERGY_MAX:
		energy_timestamp = now
		return
	var elapsed := now - energy_timestamp
	if elapsed < 0:
		energy_timestamp = now
		return
	var gained := int(elapsed / ENERGY_REGEN_SECONDS)
	if gained > 0:
		energy = mini(ENERGY_MAX, energy + gained)
		if energy >= ENERGY_MAX:
			energy_timestamp = now
		else:
			energy_timestamp += gained * ENERGY_REGEN_SECONDS


func seconds_to_next_energy() -> int:
	_regenerate_energy()
	if energy >= ENERGY_MAX:
		return 0
	return maxi(0, ENERGY_REGEN_SECONDS - (_now() - energy_timestamp))


func consume_energy(amount: int = 1) -> bool:
	_regenerate_energy()
	if energy < amount:
		return false
	energy -= amount
	energy_timestamp = _now() if energy < ENERGY_MAX else energy_timestamp
	save_profile()
	profile_changed.emit()
	return true


func add_coins(amount: int) -> void:
	coins = maxi(0, coins + amount)
	save_profile()
	profile_changed.emit()


func spend_coins(amount: int) -> bool:
	if amount <= 0:
		return true
	if coins < amount:
		return false
	coins -= amount
	save_profile()
	profile_changed.emit()
	return true


func is_level_unlocked(index: int) -> bool:
	return index < unlocked_count


func complete_level(index: int, level_id: String, moves: int, stars: int, reward: int = 45) -> void:
	if index + 1 > unlocked_count:
		unlocked_count = mini(MAX_LEVELS, index + 2)
	if not best_moves.has(level_id) or moves < int(best_moves[level_id]):
		best_moves[level_id] = moves
	if not best_stars.has(level_id) or stars > int(best_stars[level_id]):
		best_stars[level_id] = stars
	coins += reward
	energy = mini(ENERGY_MAX, energy + 2)
	selected_level = maxi(selected_level, mini(index + 1, MAX_LEVELS - 1))
	save_profile()
	profile_changed.emit()


func get_best_moves(level_id: String) -> int:
	return int(best_moves.get(level_id, 0))


func get_best_stars(level_id: String) -> int:
	return int(best_stars.get(level_id, 0))


func set_selected_level(index: int) -> void:
	selected_level = maxi(0, index)
	save_profile()


func reset_progress() -> void:
	coins = 1225
	energy = ENERGY_MAX
	energy_timestamp = _now()
	unlocked_count = 1
	best_moves.clear()
	best_stars.clear()
	selected_level = 0
	save_profile()
	profile_changed.emit()


func set_haptics(enabled: bool) -> void:
	haptics_enabled = enabled
	save_profile()


func set_motion(enabled: bool) -> void:
	motion_enabled = enabled
	save_profile()


func haptic(milliseconds: int = 18) -> void:
	if haptics_enabled:
		Input.vibrate_handheld(milliseconds)


func _now() -> int:
	return int(Time.get_unix_time_from_system())
