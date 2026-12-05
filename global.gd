extends Node

const SKINS := ["blue", "red", "starfish", "plumber", "clown", "noob", "rage star", "rubber boy", "crusader", "sorcerer"]

const ABILITY_OF := {"clown": "circus", "plumber": "pipes", "noob": "giant", "starfish": "flood", "rage star": "star", "rubber boy": "stretch", "crusader": "double", "sorcerer": "infinity"}
const ABILITIES := {
	"speed": {"name": "SPEED BOOST", "tip": "Run faster and get a much bigger green zone", "color": Color(0.25, 0.8, 0.3)},
	"circus": {"name": "DOODLE CIRCUS", "tip": "A circus drops on the clown. Enemies that walk inside it crawl and can't shoot", "color": Color(0.95, 0.25, 0.25)},
	"pipes": {"name": "WARP PIPES", "tip": "A pipe at each end of the court. Jump at one to pop out of the other", "color": Color(0.2, 0.75, 0.35)},
	"giant": {"name": "MEGA NOOB", "tip": "Twice as big. Blocks everything and can't be blocked", "color": Color(0.95, 0.75, 0.15)},
	"flood": {"name": "FLOOD", "tip": "The whole court floods. Your enemy is slow and can barely jump", "color": Color(0.3, 0.65, 1.0)},
	"star": {"name": "RAGE STAR", "tip": "A black and red star charges for 3 seconds, then lasers the enemy: stunned for 2 seconds", "color": Color(0.8, 0.08, 0.1)},
	"stretch": {"name": "GUM GUM GRAB", "tip": "Shoots out his arm. Hit an enemy and they are stunned, hit a wall and you get pulled to it", "color": Color(0.95, 0.35, 0.25)},
	"infinity": {"name": "INFINITY", "tip": "A barrier circles you for 3 seconds. The enemy can't get anywhere near you", "color": Color(0.45, 0.35, 1.0)},
	"double": {"name": "STAR PLATINUM", "tip": "Stops time for 2 seconds. Only you can move: take the ball and score", "color": Color(0.377, 0.224, 0.626, 1.0)}
}

var p1_skin := "blue"
var p2_skin := "red"
var vs_cpu := false

const COURT_MODES := ["regular", "graph", "notebook"]
const COURT_NAMES := {"regular": "CRUMPLED PAPER", "graph": "GRAPH PAPER", "notebook": "NOTEBOOK"}
var court_mode := "regular"

var music := AudioStreamPlayer.new()


func _ready() -> void:
	music.stream = load("res://music/loop.ogg")
	music.volume_db = -8.0
	add_child(music)
	music.finished.connect(music.play)
	music.play()

	add_default_key("p1_power", KEY_E)
	add_default_key("p2_power", KEY_PERIOD)


func add_default_key(action_name: String, default_key: Key) -> void:
	if InputMap.has_action(action_name):
		return
	InputMap.add_action(action_name)
	var key_event := InputEventKey.new()
	key_event.physical_keycode = default_key
	InputMap.action_add_event(action_name, key_event)


func ability_of(skin: String) -> String:
	return ABILITY_OF.get(skin, "speed")


func ability_name(ability: String) -> String:
	return ABILITIES[ability]["name"]


func ability_color(ability: String) -> Color:
	return ABILITIES[ability]["color"]


func skin_path(skin: String, pose: String) -> String:
	return "res://art/skins/%s/%s.png" % [skin, pose]


func next_court(current: String) -> String:
	return COURT_MODES[(COURT_MODES.find(current) + 1) % COURT_MODES.size()]


func next_skin(current: String, step: int) -> String:
	var skin_index := SKINS.find(current)
	skin_index = wrapi(skin_index + step, 0, SKINS.size())
	return SKINS[skin_index]
