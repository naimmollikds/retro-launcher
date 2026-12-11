extends Node2D

# CROWN & SHADOW
# Kingdom update: Supply Chain Interdependency & NPC Social Simulation

const WORLD_SIZE = Vector2(2400, 1600)
const PLAYER_SPEED = 230.0
const PLAYER_RADIUS = 10.0
const CASTLE_OFFSET = Vector2(200, 68)   # castle is drawn at its old coordinates, shifted by this

# Landmarks
const HOSPITAL = Rect2(1480, 200, 240, 130)
const SUPERMARKET = Rect2(1780, 230, 250, 100)
const TAVERN = Rect2(2090, 240, 170, 90)
const SCHOOL = Rect2(1330, 1330, 220, 90)
const CHURCH = Rect2(1700, 1330, 150, 90)
const BUS_LOT = Rect2(1320, 520, 340, 150)
const PETROL_LOT = Rect2(1700, 520, 360, 180)
const BARN = Rect2(800, 640, 170, 120)
const PLAZA_CENTER = Vector2(1200, 650)
const POND_CENTER = Vector2(2200, 640)
const ROYAL_RESIDENCE = Rect2(460, 95, 135, 95)
const CENTRAL_BANK = Rect2(950, 310, 145, 78)
const SUB_BRANCHES = [
	{"rect": Rect2(970, 520, 100, 62), "name": "FARM BANK"},      # Near Farmland & Plaza
	{"rect": Rect2(1425, 685, 100, 62), "name": "MARKET BANK"},   # Near Market Stalls
	{"rect": Rect2(1980, 725, 100, 62), "name": "EAST BANK"},     # Near Petrol & South-East Village
	{"rect": Rect2(1575, 1345, 100, 62), "name": "SOUTH BANK"}    # Between School & Mosque
]

# BDT Economy Prices
const BDT_PRICES = {
	"vegetable": 40,
	"rice": 55,
	"tomato": 20,
	"poultry": 200,
	"milk": 80,
	"meat": 800
}
const RICE_MILL_POS = Vector2(900, 1330)
const BUTCHER_SHOP_RECT = Rect2(1650, 740, 96, 68)
const LOCAL_VENDOR_POS = Vector2(1290, 845)
const SUPERMARKET_DELIVERY_POS = Vector2(1905, 345)

var player_position = Vector2(1200, 450)
var player_facing = Vector2(0, 1)
var player_anim_time = 0.0
var player_is_moving = false
var player_is_running = false
var player_is_crouching = false
var player_is_hidden = false
var entered_house_index: int = -1
var entered_royal_residence: bool = false
var house_collider_indices: Array = []
var animated_door_house_index: int = -1
var house_door_open_amount: float = 0.0
var house_door_target: float = 0.0
var house_door_close_timer: float = 0.0
var e_key_was_pressed: bool = false
var f_key_was_pressed: bool = false
var l_key_was_pressed: bool = false
var ledger_inspector_open: bool = false
var camera: Camera2D

# Android touch controls. Keyboard controls remain available on desktop.
const SHOW_TOUCH_CONTROLS_ON_DESKTOP = false
var mobile_move_vector: Vector2 = Vector2.ZERO
var mobile_run_pressed: bool = false
var mobile_crouch_pressed: bool = false
var mobile_interact_pressed: bool = false
var mobile_sabotage_pressed: bool = false
var mobile_ledger_pressed: bool = false
var mobile_ledger_steal_pressed: bool = false
var mobile_controls_layer: CanvasLayer

class MobileJoystick:
	extends Control
	signal direction_changed(value: Vector2)
	var knob: Vector2 = Vector2.ZERO
	var active_touch: int = -1
	var radius: float = 66.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(170, 170)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			if event.pressed and active_touch == -1:
				active_touch = event.index
				_update_stick(event.position)
			elif not event.pressed and event.index == active_touch:
				active_touch = -1
				knob = Vector2.ZERO
				direction_changed.emit(Vector2.ZERO)
				queue_redraw()
		elif event is InputEventScreenDrag and event.index == active_touch:
			_update_stick(event.position)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				active_touch = 0
				_update_stick(event.position)
			else:
				active_touch = -1
				knob = Vector2.ZERO
				direction_changed.emit(Vector2.ZERO)
				queue_redraw()
		elif event is InputEventMouseMotion and active_touch == 0 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_update_stick(event.position)

	func _update_stick(local_pos: Vector2) -> void:
		var center := size * 0.5
		var offset := local_pos - center
		if offset.length() > radius:
			offset = offset.normalized() * radius
		knob = offset / radius
		direction_changed.emit(knob)
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		draw_circle(center, radius + 10.0, Color(0.03, 0.05, 0.08, 0.38))
		draw_circle(center, radius, Color(0.72, 0.78, 0.86, 0.25))
		draw_arc(center, radius, 0.0, TAU, 48, Color(0.92, 0.95, 1.0, 0.65), 3.0)
		draw_circle(center + knob * radius, 29.0, Color(0.94, 0.96, 1.0, 0.78))


# Pre-generated scenery (built once so nothing flickers)
var grass_patches: Array = []
var grass_tufts: Array = []
var flowers: Array = []
var cobbles: Array = []
var border_trees: Array = []
var dirt_paths: Array = []
var houses: Array = []
var scenery_trees: Array = []

# Solid things the player can't walk through
var colliders: Array = []          # Rect2
var circle_colliders: Array = []   # Vector3(x, y, radius)
var ellipse_colliders: Array = []  # Rect2(center.x, center.y, radius_x, radius_y)

var view_rect: Rect2 = Rect2()

var farm_fences: Array = []
var stalls: Array = []
var cows: Array = []
var villagers: Array = []
var market_traders: Array = []
var industry_workers: Array = []
var farm_workers: Array = []
# Landmark life actors: busy market shoppers, gas station attendants & refueling vehicles,
# hospital doctors & patients, and school kids + gossiping mothers
var market_shoppers: Array = []
var gas_attendants: Array = []
var gas_customers: Array = []
var hospital_staff_and_patients: Array = []
var school_kids_and_mothers: Array = []
var landmark_chatter_timer: float = 0.0

# Living kingdom economy & supply chain interdependency
var kingdom_minutes: float = 6.0 * 60.0
var kingdom_day: int = 1
var forest_wood: int = 12
var farm_wheat: int = 4
var barn_milk: int = 4
var mill_wheat: int = 2
var mill_flour: int = 2
var bakery_flour: int = 2
var bakery_bread: int = 2
var market_bread: int = 6
var kingdom_gold: int = 120
var kingdom_bdt: int = 24000
var kingdom_food_supply: float = 100.0
var royal_loyalty: float = 100.0
var kingdom_control: float = 100.0
var economy_cart: Dictionary = {}
var households: Array = []
var supply_nodes: Dictionary = {}
var social_chatter: Array = []
var economy_message: String = "The kingdom is beginning its day."
var economy_message_timer: float = 8.0
var economy_update_accumulator: float = 0.0
var bakery_production_timer: float = 0.0
var wood_harvest_timer: float = 0.0
var milk_harvest_timer: float = 0.0
var last_food_check_hour: int = -1

# Five-section farm, rice mill, butcher shop, carts & storehouse tracking
var farm_sections: Dictionary = {
	"vegetable": {"label": "Vegetable", "stock": 10, "pos": Vector2(180, 940), "farmer_home_idx": -1, "timer": 0.0},
	"poultry":   {"label": "Poultry",   "stock": 8,  "pos": Vector2(540, 710), "farmer_home_idx": -1, "timer": 0.0},
	"rice":      {"label": "Rice",      "stock": 12, "pos": Vector2(240, 710), "farmer_home_idx": -1, "timer": 0.0},
	"tomato":    {"label": "Tomato",    "stock": 10, "pos": Vector2(540, 940), "farmer_home_idx": -1, "timer": 0.0},
	"cow":       {"label": "Cow",       "stock": 5,  "pos": Vector2(420, 1260), "farmer_home_idx": -1, "timer": 0.0}
}
var raw_paddy: int = 6
var milled_rice: int = 6
var rice_mill_timer: float = 0.0
var butcher_meat: int = 5
var last_butcher_cow_day: int = 0
var product_carts: Array = []
var home_buyers: Array = []
var cart_dispatch_timer: float = 0.0
var storehouse_stats: Dictionary = {
	"vegetable": {"supplied": 0, "consumed": 0, "supermarket": 4, "vendor": 4, "homes": 0},
	"rice":      {"supplied": 0, "consumed": 0, "supermarket": 4, "vendor": 4, "homes": 0},
	"tomato":    {"supplied": 0, "consumed": 0, "supermarket": 4, "vendor": 4, "homes": 0},
	"poultry":   {"supplied": 0, "consumed": 0, "supermarket": 3, "vendor": 3, "homes": 0},
	"milk":      {"supplied": 0, "consumed": 0, "supermarket": 3, "vendor": 3, "homes": 0},
	"meat":      {"supplied": 0, "consumed": 0, "supermarket": 3, "vendor": 3, "homes": 0}
}

# Realistic society extensions (rumor chains, sound ripples, unrest)
var kingdom_rumors: Array = []
var sound_ripples: Array = []
var society_ripple_timer: float = 0.0
var trader_trade_timer: float = 0.0

# Road navigator signboards, traffic lights & confidential castle ledger / assassin theft
var navigator_signs: Array = []
var traffic_lights: Array = []
var castle_ledger_pos: Vector2 = Vector2(1165, 293)
var confidential_economic_ledger: Dictionary = {
	"title": "CONFIDENTIAL ROYAL LEDGER",
	"stolen": false,
	"stolen_by": "",
	"stolen_at_day": 0,
	"snapshot_gold": 0,
	"snapshot_food": 0.0,
	"snapshot_wood": 0,
	"snapshot_wheat": 0,
	"snapshot_bread": 0,
	"snapshot_loyalty": 0.0,
	"snapshot_control": 0.0
}
var ledger_assassin: Dictionary = {}
var ledger_steal_progress: float = 0.0
var ledger_steal_cooldown: float = 0.0

# Royal patrols, throne room, ministers, and queen's private residence
var guard_units: Array = []
var guard_vision_range: float = 330.0
var guard_vision_half_angle: float = deg_to_rad(58.0)
var player_detected: bool = false
var king_throne_pos: Vector2 = Vector2(1195, 222)
var king_position: Vector2 = Vector2(1195, 222)
var king_facing: Vector2 = Vector2.DOWN
var king_anim_time: float = 0.0
var king_is_seated: bool = true
var king_seat_timer: float = 9.0
var king_route: Array = [Vector2(1195, 222), Vector2(1125, 260), Vector2(1265, 260), Vector2(1195, 295)]
var king_route_index: int = 0
var minister_chairs: Array = []
var ministers: Array = []
var council_chatter_timer: float = 5.0
var queen_data: Dictionary = {}
var queen_waypoints: Array = []
var queen_wp_index: int = 0

var lantern_positions: Array = []
var watch_towers: Array = []
var rock_positions: Array = []


func step_around_obstacles(pos: Vector2, desired_dir: Vector2, travel: float, guard: Dictionary) -> Vector2:
	if travel <= 0.001:
		return pos

	var dir = desired_dir.normalized()
	var full_step = dir * travel

	if not is_blocked(pos + full_step):
		return pos + full_step

	var slide_x = pos + Vector2(full_step.x, 0.0)
	var slide_y = pos + Vector2(0.0, full_step.y)
	var x_free = not is_blocked(slide_x)
	var y_free = not is_blocked(slide_y)
	if x_free and not y_free:
		return slide_x
	if y_free and not x_free:
		return slide_y

	var angles = [0.45, -0.45, 0.9, -0.9, 1.35, -1.35]
	for ang in angles:
		var steer_dir = dir.rotated(ang).normalized()
		var candidate = pos + steer_dir * travel
		if not is_blocked(candidate):
			guard["facing"] = steer_dir
			return candidate

	var perp_a = Vector2(-dir.y, dir.x).normalized() * travel
	var perp_b = Vector2(dir.y, -dir.x).normalized() * travel
	if not is_blocked(pos + perp_a):
		return pos + perp_a
	if not is_blocked(pos + perp_b):
		return pos + perp_b

	return pos


func _ready():
	camera = Camera2D.new()
	camera.position = player_position
	camera.zoom = Vector2(1, 1)
	add_child(camera)
	camera.make_current()
	generate_details()
	init_royal_court_and_residence()
	init_landmark_life()
	init_world_signage_and_ledger()
	_setup_mobile_controls()



func _setup_mobile_controls() -> void:
	if not OS.has_feature("mobile") and not SHOW_TOUCH_CONTROLS_ON_DESKTOP:
		return
	mobile_controls_layer = CanvasLayer.new()
	mobile_controls_layer.layer = 20
	add_child(mobile_controls_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mobile_controls_layer.add_child(root)

	var joystick := MobileJoystick.new()
	joystick.name = "MovementJoystick"
	joystick.anchor_left = 0.0
	joystick.anchor_top = 1.0
	joystick.anchor_right = 0.0
	joystick.anchor_bottom = 1.0
	joystick.offset_left = 24.0
	joystick.offset_top = -194.0
	joystick.offset_right = 194.0
	joystick.offset_bottom = -24.0
	joystick.direction_changed.connect(_on_mobile_joystick_changed)
	root.add_child(joystick)

	_add_mobile_button(root, "RUN", Vector2(-112, -190), Vector2(88, 62), _on_run_down, _on_run_up)
	_add_mobile_button(root, "CROUCH", Vector2(-214, -116), Vector2(88, 62), _on_crouch_down, _on_crouch_up)
	_add_mobile_button(root, "USE", Vector2(-112, -116), Vector2(88, 62), _on_interact_down, _on_interact_up)
	_add_mobile_button(root, "ACTION", Vector2(-112, -42), Vector2(88, 62), _on_sabotage_down, _on_sabotage_up)
	_add_mobile_button(root, "LEDGER", Vector2(-214, -42), Vector2(88, 62), _on_ledger_down, _on_ledger_up)

func _add_mobile_button(parent: Control, label: String, offset: Vector2, button_size: Vector2, down_callback: Callable, up_callback: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = button_size
	button.anchor_left = 1.0
	button.anchor_top = 1.0
	button.anchor_right = 1.0
	button.anchor_bottom = 1.0
	button.offset_left = offset.x
	button.offset_top = offset.y
	button.offset_right = offset.x + button_size.x
	button.offset_bottom = offset.y + button_size.y
	button.add_theme_font_size_override("font_size", 15)
	button.modulate = Color(1, 1, 1, 0.88)
	button.button_down.connect(down_callback)
	button.button_up.connect(up_callback)
	parent.add_child(button)

func _on_mobile_joystick_changed(value: Vector2) -> void:
	mobile_move_vector = value

func _on_run_down() -> void: mobile_run_pressed = true
func _on_run_up() -> void: mobile_run_pressed = false
func _on_crouch_down() -> void: mobile_crouch_pressed = true
func _on_crouch_up() -> void: mobile_crouch_pressed = false
func _on_interact_down() -> void: mobile_interact_pressed = true
func _on_interact_up() -> void: mobile_interact_pressed = false
func _on_sabotage_down() -> void: mobile_sabotage_pressed = true
func _on_sabotage_up() -> void: mobile_sabotage_pressed = false
func _on_ledger_down() -> void: mobile_ledger_pressed = true
func _on_ledger_up() -> void: mobile_ledger_pressed = false

func _process(delta):
	var direction = mobile_move_vector

	if Input.is_key_pressed(KEY_UP):
		direction.y -= 1
	if Input.is_key_pressed(KEY_DOWN):
		direction.y += 1
	if Input.is_key_pressed(KEY_LEFT):
		direction.x -= 1
	if Input.is_key_pressed(KEY_RIGHT):
		direction.x += 1

	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_RIGHT):
		direction = direction.normalized() if direction.length_squared() > 0.001 else Vector2.ZERO
	player_is_crouching = Input.is_key_pressed(KEY_CTRL) or mobile_crouch_pressed
	player_is_moving = direction.length_squared() > 0.001
	player_is_running = player_is_moving and (Input.is_key_pressed(KEY_SHIFT) or mobile_run_pressed) and not player_is_crouching

	if player_is_moving:
		direction = direction.normalized()
		player_facing = direction
		player_anim_time += delta * (13.0 if player_is_running else (4.0 if player_is_crouching else 8.0))
		var speed_multiplier = 1.55 if player_is_running else (0.48 if player_is_crouching else 1.0)
		var step = direction * PLAYER_SPEED * speed_multiplier * delta

		var inside_any_building = entered_house_index >= 0 or entered_royal_residence
		if not is_blocked(player_position + Vector2(step.x, 0), inside_any_building):
			player_position.x += step.x
		if not is_blocked(player_position + Vector2(0, step.y), inside_any_building):
			player_position.y += step.y

		if player_is_running and not inside_any_building and int(floor(player_anim_time)) % 4 == 0:
			emit_sound_ripple(player_position, 155.0)
	else:
		player_anim_time += delta * 2.0

	var e_key_is_pressed = Input.is_key_pressed(KEY_E) or mobile_interact_pressed
	if e_key_is_pressed and not e_key_was_pressed:
		handle_house_interaction()
	e_key_was_pressed = e_key_is_pressed

	var f_key_is_pressed = Input.is_key_pressed(KEY_F) or mobile_sabotage_pressed
	if f_key_is_pressed and not f_key_was_pressed:
		handle_sabotage_interaction()
	f_key_was_pressed = f_key_is_pressed

	var l_key_is_pressed = Input.is_key_pressed(KEY_L) or mobile_ledger_pressed
	if l_key_is_pressed and not l_key_was_pressed:
		toggle_ledger_inspector()
	l_key_was_pressed = l_key_is_pressed

	if (Input.is_key_pressed(KEY_G) or mobile_ledger_steal_pressed) and can_steal_castle_ledger():
		handle_ledger_steal_hold(delta)
	else:
		ledger_steal_progress = maxf(0.0, ledger_steal_progress - delta * 1.5)

	if entered_house_index >= 0:
		keep_player_inside_house()
	elif entered_royal_residence:
		keep_player_inside_royal_residence()

	if house_door_open_amount > 0.0 and entered_house_index < 0:
		house_door_close_timer -= delta
		if house_door_close_timer <= 0.0:
			house_door_target = 0.0
	house_door_open_amount = move_toward(house_door_open_amount, house_door_target, delta * 3.5)
	if house_door_open_amount <= 0.01 and house_door_target <= 0.0:
		animated_door_house_index = -1

	player_position.x = clampf(player_position.x, 20, WORLD_SIZE.x - 20)
	player_position.y = clampf(player_position.y, 20, WORLD_SIZE.y - 20)
	player_is_hidden = (entered_house_index >= 0 or entered_royal_residence) or (player_is_crouching and is_player_near_cover())
	camera.position = player_position
	update_villagers(delta)
	update_social_interactions(delta)
	update_market_traders(delta)
	update_farm_workers(delta)
	update_product_carts_and_buyers(delta)
	update_landmark_life(delta)
	update_kingdom_economy(delta)
	update_society_ripples(delta)
	update_traffic_lights(delta)
	update_assassin_ledger_theft(delta)
	update_guard_ai(delta)
	update_king_and_ministers(delta)
	update_queen_residence(delta)
	queue_redraw()


# ------------------------------------------------------------------
# Royal Court, Ministers, Council Chairs & Queen's Private Residence
# ------------------------------------------------------------------
func init_royal_court_and_residence():
	king_throne_pos = Vector2(1195, 222)
	king_position = king_throne_pos
	king_facing = Vector2.DOWN
	king_is_seated = true
	king_seat_timer = 9.0

	# Chairs placed in front of the King's throne in a curved council semicircle
	minister_chairs = [
		{"pos": Vector2(1145, 256), "facing": Vector2(0.35, -0.94).normalized(), "title": "Lord Vance", "role": "War Minister"},
		{"pos": Vector2(1178, 266), "facing": Vector2(0.12, -0.99).normalized(), "title": "Lady Merrin", "role": "Treasury"},
		{"pos": Vector2(1212, 266), "facing": Vector2(-0.12, -0.99).normalized(), "title": "Minister Thorne", "role": "Harvest & Trade"},
		{"pos": Vector2(1245, 256), "facing": Vector2(-0.35, -0.94).normalized(), "title": "Chancellor Sylas", "role": "Royal Advisor"}
	]

	ministers.clear()
	var m_colors = [Color("#8c2d35"), Color("#2c5b84"), Color("#396e46"), Color("#6d3b78")]
	for i in range(minister_chairs.size()):
		var mc: Dictionary = minister_chairs[i]
		ministers.append({
			"name": mc["title"],
			"role": mc["role"],
			"pos": mc["pos"],
			"seat_pos": mc["pos"],
			"facing": mc["facing"],
			"color": m_colors[i % m_colors.size()],
			"seated": true,
			"anim": float(i) * 1.1,
			"chatter_cd": 4.0 + float(i) * 2.5
		})

	# Private luxurious residence for the King's family & Queen
	colliders.append(Rect2(ROYAL_RESIDENCE.position + Vector2(-8, -28), ROYAL_RESIDENCE.size + Vector2(16, 28)))
	add_path([Vector2(ROYAL_RESIDENCE.position.x + ROYAL_RESIDENCE.size.x * 0.5, ROYAL_RESIDENCE.end.y), Vector2(ROYAL_RESIDENCE.position.x + ROYAL_RESIDENCE.size.x * 0.5, 215.0)], 20.0)

	queen_waypoints = [
		Vector2(ROYAL_RESIDENCE.position.x + 36, ROYAL_RESIDENCE.position.y + 42),
		Vector2(ROYAL_RESIDENCE.position.x + 98, ROYAL_RESIDENCE.position.y + 42),
		Vector2(ROYAL_RESIDENCE.position.x + 98, ROYAL_RESIDENCE.position.y + 68),
		Vector2(ROYAL_RESIDENCE.position.x + 36, ROYAL_RESIDENCE.position.y + 68)
	]
	queen_wp_index = 1
	queen_data = {
		"name": "Queen Isolde",
		"pos": queen_waypoints[0],
		"facing": Vector2.RIGHT,
		"anim": 0.0,
		"seated": true,
		"rest_timer": 5.0,
		"chatter_cd": 6.0
	}


func toggle_ledger_inspector():
	if not bool(confidential_economic_ledger.get("stolen", false)):
		economy_message = "Steal the Royal Ledger from the castle (Hold G) to read it anytime with L."
		economy_message_timer = 5.0
		return
	ledger_inspector_open = not ledger_inspector_open


func update_king_and_ministers(delta: float):
	council_chatter_timer -= delta
	if king_is_seated:
		king_position = king_throne_pos
		king_facing = Vector2.DOWN
		king_anim_time += delta * 1.4
		king_seat_timer -= delta
		if king_seat_timer <= 0.0:
			king_is_seated = false
			king_route_index = 1
	else:
		var target: Vector2 = king_route[king_route_index]
		var offset = target - king_position
		if offset.length() < 5.0:
			king_route_index = (king_route_index + 1) % king_route.size()
			if king_route_index == 0:
				king_is_seated = true
				king_seat_timer = 11.0
				king_position = king_throne_pos
				king_facing = Vector2.DOWN
		else:
			king_facing = offset.normalized()
			king_position += king_facing * minf(offset.length(), 26.0 * delta)
			king_anim_time += delta * 5.5

	for m in ministers:
		m["anim"] = float(m.get("anim", 0.0)) + delta * 1.6
		m["pos"] = m["seat_pos"]
		var to_king = king_position - m["pos"]
		if to_king.length_squared() > 1.0:
			m["facing"] = to_king.normalized()

	if council_chatter_timer <= 0.0:
		council_chatter_timer = 11.0
		var council_lines = [
			"Sire, grain & bread reserves stand at " + str(market_bread) + ".",
			"Treasury holds " + str(kingdom_gold) + " gold (" + str(kingdom_bdt) + " BDT); loyalty is " + str(int(royal_loyalty)) + "%.",
			"Keep the royal ledger guarded in the hall!",
			"The Queen rests safely in the royal manor."
		]
		var speaker: Dictionary = ministers[randi() % ministers.size()]
		spawn_chatter(speaker["pos"] + Vector2(0, -28), council_lines[randi() % council_lines.size()], Color("#ffe39e"), 3.6)


func update_queen_residence(delta: float):
	if queen_data.is_empty():
		return
	queen_data["anim"] = float(queen_data.get("anim", 0.0)) + delta * 3.5
	queen_data["chatter_cd"] = maxf(0.0, float(queen_data.get("chatter_cd", 0.0)) - delta)

	if bool(queen_data.get("seated", false)):
		queen_data["rest_timer"] = float(queen_data.get("rest_timer", 0.0)) - delta
		if float(queen_data.get("rest_timer", 0.0)) <= 0.0:
			queen_data["seated"] = false
			queen_wp_index = (queen_wp_index + 1) % queen_waypoints.size()
	else:
		var target: Vector2 = queen_waypoints[queen_wp_index]
		var qpos: Vector2 = queen_data["pos"]
		var offset = target - qpos
		if offset.length() <= 4.0:
			queen_data["pos"] = target
			queen_data["seated"] = true
			queen_data["rest_timer"] = randf_range(3.5, 6.5)
			if float(queen_data.get("chatter_cd", 0.0)) <= 0.0:
				queen_data["chatter_cd"] = 14.0
				spawn_chatter(target + Vector2(0, -26), "Peace in the royal chambers.", Color("#ffd6eb"), 3.2)
		else:
			queen_data["facing"] = offset.normalized()
			queen_data["pos"] = qpos + offset.normalized() * minf(offset.length(), 22.0 * delta)


func draw_throne_and_ministers():
	if not view_rect.grow(140).has_point(king_throne_pos):
		return

	draw_rect(Rect2(king_throne_pos.x - 18, king_throne_pos.y - 12, 36, 95), Color("#7d1c28"))
	draw_rect(Rect2(king_throne_pos.x - 16, king_throne_pos.y - 10, 32, 91), Color("#a82434"))
	draw_rect(Rect2(king_throne_pos.x - 18, king_throne_pos.y - 12, 36, 95), Color("#e6be5a"), false, 1.5)

	var tp = king_throne_pos
	draw_oval(tp + Vector2(2, 12), Vector2(18, 7), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(tp + Vector2(-14, -22), Vector2(28, 26)), Color("#611722"))
	draw_rect(Rect2(tp + Vector2(-14, -22), Vector2(28, 26)), Color("#e8be5a"), false, 2.0)
	draw_colored_polygon(PackedVector2Array([tp + Vector2(-14, -22), tp + Vector2(0, -32), tp + Vector2(14, -22)]), Color("#f2ca63"))
	draw_circle(tp + Vector2(0, -26), 3.0, Color("#b82535"))
	draw_rect(Rect2(tp + Vector2(-12, -2), Vector2(24, 12)), Color("#9e2230"))
	draw_rect(Rect2(tp + Vector2(-15, -8), Vector2(5, 16)), Color("#d9af48"))
	draw_rect(Rect2(tp + Vector2(10, -8), Vector2(5, 16)), Color("#d9af48"))
	draw_string(ThemeDB.fallback_font, tp + Vector2(-24, -35), "THRONE", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#ffe28a"))

	for mc in minister_chairs:
		var cp: Vector2 = mc["pos"]
		draw_oval(cp + Vector2(1, 8), Vector2(10, 4), Color(0, 0, 0, 0.28))
		draw_rect(Rect2(cp + Vector2(-7, -9), Vector2(14, 13)), Color("#4d2c1d"))
		draw_rect(Rect2(cp + Vector2(-7, -9), Vector2(14, 13)), Color("#c9a248"), false, 1.2)
		draw_rect(Rect2(cp + Vector2(-6, -1), Vector2(12, 7)), Color("#7a2832"))

	for m in ministers:
		var mp: Vector2 = m["pos"]
		var bob = sin(float(m.get("anim", 0.0))) * 0.9
		var mcol: Color = m["color"]
		draw_oval(mp + Vector2(-2, -4 + bob), Vector2(9, 8), mcol.darkened(0.2))
		draw_oval(mp + Vector2(0, -3 + bob), Vector2(8, 7), mcol)
		draw_line(mp + Vector2(-6, -5 + bob), mp + Vector2(6, -5 + bob), Color("#e3be62"), 1.6)
		draw_circle(mp + Vector2(0, -12 + bob), 5.0, Color("#e2b48a"))
		draw_rect(Rect2(mp + Vector2(-6, -18 + bob), Vector2(12, 3.5)), Color("#2b231e"))
		draw_rect(Rect2(mp + Vector2(-4, -20 + bob), Vector2(8, 2.5)), Color("#e3be62"))
		draw_string(ThemeDB.fallback_font, mp + Vector2(-24, -24 + bob), str(m["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#fff0c2"))


func draw_royal_residence_and_queen(t: float):
	if not view_rect.grow(160).has_point(ROYAL_RESIDENCE.position + ROYAL_RESIDENCE.size * 0.5):
		return

	if entered_royal_residence:
		var r = ROYAL_RESIDENCE
		draw_rect(r.grow(5), Color("#5c3a21"))
		draw_rect(r, Color("#7c2230"))
		draw_rect(Rect2(r.position + Vector2(10, 10), Vector2(r.size.x - 20, r.size.y - 20)), Color("#b88952"))
		draw_rect(Rect2(r.position + Vector2(28, 26), Vector2(r.size.x - 56, r.size.y - 52)), Color("#8a2636"))
		draw_rect(Rect2(r.position + Vector2(18, 16), Vector2(36, 22)), Color("#6b1d2b"))
		draw_rect(Rect2(r.position + Vector2(18, 16), Vector2(36, 22)), Color("#f0c862"), false, 1.5)
		draw_rect(Rect2(r.position + Vector2(86, 16), Vector2(28, 20)), Color("#f5ead0"))
		draw_rect(Rect2(r.position + Vector2(86, 16), Vector2(28, 20)), Color("#d4ab48"), false, 1.5)
	else:
		var r = ROYAL_RESIDENCE
		var cx = r.position.x + r.size.x * 0.5
		draw_colored_polygon(PackedVector2Array([
			r.position + Vector2(0, r.size.y),
			r.position + Vector2(r.size.x, r.size.y),
			r.position + Vector2(r.size.x + 36, r.size.y + 26),
			r.position + Vector2(36, r.size.y + 26)
		]), Color(0, 0, 0, 0.25))
		draw_rect(r, Color("#efe3c6"))
		draw_rect(r, Color("#5c3e26"), false, 2.5)
		draw_rect(Rect2(r.position.x, r.end.y - 10, r.size.x, 10), Color("#8c7b65"))
		draw_colored_polygon(PackedVector2Array([
			Vector2(r.position.x - 10, r.position.y + 8),
			Vector2(cx, r.position.y - 42),
			Vector2(r.end.x + 10, r.position.y + 8)
		]), Color("#5b2569"))
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx, r.position.y - 42),
			Vector2(r.end.x + 10, r.position.y + 8),
			Vector2(cx, r.position.y + 8)
		]), Color(0, 0, 0, 0.18))
		draw_line(Vector2(r.position.x - 10, r.position.y + 8), Vector2(r.end.x + 10, r.position.y + 8), Color("#ecc45c"), 2.5)
		draw_circle(Vector2(cx, r.position.y - 46), 4.0, Color("#f4cf68"))
		draw_sign(Vector2(cx - 46, r.position.y - 62), Vector2(92, 18), "ROYAL MANOR", Color("#5b2569"), Color("#ffe58f"), 10)
		draw_window(r.position + Vector2(18, 24), t)
		draw_window(r.position + Vector2(r.size.x - 36, 24), t)
		draw_rect(Rect2(cx - 12, r.end.y - 34, 24, 34), Color("#6b2330"))
		draw_rect(Rect2(cx - 12, r.end.y - 34, 24, 34), Color("#ecc45c"), false, 1.5)

	if not queen_data.is_empty():
		var qp: Vector2 = queen_data["pos"]
		var qbob = absf(sin(float(queen_data.get("anim", 0.0)))) * 1.2
		draw_oval(qp + Vector2(0, 10), Vector2(10, 4), Color(0, 0, 0, 0.3))
		draw_colored_polygon(PackedVector2Array([
			qp + Vector2(-6, -6 - qbob),
			qp + Vector2(6, -6 - qbob),
			qp + Vector2(11, 10),
			qp + Vector2(-11, 10)
		]), Color("#8b2652"))
		draw_line(qp + Vector2(-9, 8), qp + Vector2(9, 8), Color("#f2ca63"), 1.6)
		draw_circle(qp + Vector2(0, -12 - qbob), 5.2, Color("#edd0b0"))
		draw_colored_polygon(PackedVector2Array([
			qp + Vector2(-5, -16 - qbob),
			qp + Vector2(-2, -22 - qbob),
			qp + Vector2(0, -17 - qbob),
			qp + Vector2(2, -23 - qbob),
			qp + Vector2(5, -16 - qbob)
		]), Color("#f5cf64"))
		draw_string(ThemeDB.fallback_font, qp + Vector2(-26, -26 - qbob), "Queen Isolde", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#ffd9ec"))


# ------------------------------------------------------------------
# Busy Market, Gas Station, Hospital & School Life Simulation
# ------------------------------------------------------------------
func init_landmark_life():
	# All civilians are now represented by the 75 named household residents.
	# Keep vehicles and the existing landmark update systems, but do not spawn
	# duplicate anonymous shoppers, attendants, doctors, patients, mothers or children.
	market_shoppers.clear()
	gas_attendants.clear()
	gas_customers.clear()
	gas_customers.append({
		"kind": "taxi",
		"color": Color("#eab308"),
		"pos": Vector2(1705, 575),
		"pump_pos": Vector2(1815, 575),
		"exit_pos": Vector2(2050, 575),
		"state": "arriving",
		"fuel_timer": 0.0,
		"flip": false,
		"chatter_cd": 3.0
	})
	gas_customers.append({
		"kind": "car",
		"color": Color("#2f6fa8"),
		"pos": Vector2(2045, 650),
		"pump_pos": Vector2(1865, 650),
		"exit_pos": Vector2(1705, 650),
		"state": "refueling",
		"fuel_timer": 2.2,
		"flip": true,
		"chatter_cd": 5.0
	})
	gas_customers.append({
		"kind": "taxi",
		"color": Color("#f5c418"),
		"pos": Vector2(1705, 650),
		"pump_pos": Vector2(1915, 650),
		"exit_pos": Vector2(2050, 650),
		"state": "departing",
		"fuel_timer": 0.0,
		"flip": false,
		"chatter_cd": 6.5
	})
	hospital_staff_and_patients.clear()
	school_kids_and_mothers.clear()


func update_landmark_life(delta: float):
	landmark_chatter_timer += delta
	var market_ok = float(supply_nodes.get("market", {}).get("sabotage_timer", 0.0)) <= 0.0

	var stall_centers = [
		Vector2(1097, 848), Vector2(1327, 848), Vector2(1417, 848),
		Vector2(1507, 848), Vector2(1597, 848), Vector2(1200, 745)
	]
	for s_i in range(market_shoppers.size()):
		var sh = market_shoppers[s_i]
		sh["phase"] = float(sh["phase"]) + delta * 6.5
		sh["chatter_cd"] = maxf(0.0, float(sh["chatter_cd"]) - delta)

		if float(sh["wait_timer"]) > 0.0:
			sh["wait_timer"] = float(sh["wait_timer"]) - delta
			if float(sh["wait_timer"]) <= 0.0:
				if market_ok and market_bread > 0 and randf() < 0.45:
					market_bread -= 1
					kingdom_gold += 2
					if float(sh["chatter_cd"]) <= 0.0:
						sh["chatter_cd"] = 14.0
						spawn_chatter(sh["pos"] + Vector2(0, -24), "Buying fresh bread!", Color("#c6f0a8"), 2.6)
				sh["target"] = stall_centers[randi() % stall_centers.size()] + Vector2(randf_range(-16, 16), randf_range(-6, 14))
		else:
			var offset: Vector2 = sh["target"] - sh["pos"]
			if offset.length() <= 5.0:
				sh["wait_timer"] = randf_range(1.4, 3.2)
			else:
				sh["pos"] = sh["pos"] + offset.normalized() * minf(offset.length(), 44.0 * delta)

	for att in gas_attendants:
		att["phase"] = float(att["phase"]) + delta * 5.0
		att["chatter_cd"] = maxf(0.0, float(att["chatter_cd"]) - delta)
		if float(att["wait_timer"]) > 0.0:
			att["wait_timer"] = float(att["wait_timer"]) - delta
		else:
			var offset: Vector2 = att["target"] - att["pos"]
			if offset.length() <= 4.0:
				att["wait_timer"] = randf_range(1.5, 3.0)
				att["target"] = Vector2(randf_range(1805, 1915), 622)
			else:
				att["pos"] = att["pos"] + offset.normalized() * minf(offset.length(), 34.0 * delta)

	for gc in gas_customers:
		gc["chatter_cd"] = maxf(0.0, float(gc["chatter_cd"]) - delta)
		var gstate: String = str(gc["state"])
		if gstate == "arriving":
			var target: Vector2 = gc["pump_pos"]
			var offset: Vector2 = target - gc["pos"]
			if offset.length() <= 5.0:
				gc["pos"] = target
				gc["state"] = "refueling"
				gc["fuel_timer"] = randf_range(2.6, 4.2)
				if float(gc["chatter_cd"]) <= 0.0:
					gc["chatter_cd"] = 14.0
					var label = "Taxi filling up!" if str(gc["kind"]) == "taxi" else "Buying petrol!"
					spawn_chatter(gc["pos"] + Vector2(0, -24), label, Color("#ffe38e"), 2.8)
			else:
				gc["flip"] = offset.x < 0.0
				gc["pos"] = gc["pos"] + offset.normalized() * minf(offset.length(), 68.0 * delta)
		elif gstate == "refueling":
			gc["fuel_timer"] = float(gc["fuel_timer"]) - delta
			if float(gc["fuel_timer"]) <= 0.0:
				kingdom_gold += 4 if str(gc["kind"]) == "taxi" else 3
				gc["state"] = "departing"
		elif gstate == "departing":
			var target: Vector2 = gc["exit_pos"]
			var offset: Vector2 = target - gc["pos"]
			if offset.length() <= 6.0:
				gc["pos"] = Vector2(1705, 575) if randf() < 0.5 else Vector2(2045, 650)
				gc["pump_pos"] = Vector2(randf_range(1810, 1915), gc["pos"].y)
				gc["exit_pos"] = Vector2(2050, gc["pos"].y) if gc["pos"].x < 1850 else Vector2(1705, gc["pos"].y)
				gc["state"] = "arriving"
			else:
				gc["flip"] = offset.x < 0.0
				gc["pos"] = gc["pos"] + offset.normalized() * minf(offset.length(), 74.0 * delta)

	for hp in hospital_staff_and_patients:
		hp["phase"] = float(hp["phase"]) + delta * 5.8
		hp["chatter_cd"] = maxf(0.0, float(hp["chatter_cd"]) - delta)
		if float(hp["wait"]) > 0.0:
			hp["wait"] = float(hp["wait"]) - delta
		else:
			var wps: Array = hp["waypoints"]
			var wp_idx: int = int(hp["wp_idx"])
			var target: Vector2 = wps[wp_idx]
			var offset: Vector2 = target - hp["pos"]
			if offset.length() <= 5.0:
				hp["wait"] = randf_range(1.2, 2.6)
				hp["wp_idx"] = (wp_idx + 1) % wps.size()
				if float(hp["chatter_cd"]) <= 0.0:
					hp["chatter_cd"] = 13.0
					if str(hp["role"]) == "doctor":
						spawn_chatter(hp["pos"] + Vector2(0, -24), "Checking rounds.", Color("#b8ebff"), 2.6)
					else:
						spawn_chatter(hp["pos"] + Vector2(0, -24), "Heading for care.", Color("#f5d6b8"), 2.6)
			else:
				hp["pos"] = hp["pos"] + offset.normalized() * minf(offset.length(), 38.0 * delta)

	var gossip_lines = [
		"Did you hear the latest?",
		"The kids grow so fast!",
		"Bread prices at market...",
		"Watch out near the road!",
		"School bell is ringing!"
	]
	for km in school_kids_and_mothers:
		km["phase"] = float(km["phase"]) + delta * 6.0
		km["chatter_cd"] = maxf(0.0, float(km["chatter_cd"]) - delta)
		if str(km["role"]) == "kid":
			var goal: Vector2 = km["school_pos"] if bool(km["to_school"]) else km["home_pos"]
			var offset: Vector2 = goal - km["pos"]
			if offset.length() <= 5.0:
				km["to_school"] = not bool(km["to_school"])
				if float(km["chatter_cd"]) <= 0.0:
					km["chatter_cd"] = 16.0
					var kline = "Off to school!" if bool(km["to_school"]) else "Heading home!"
					spawn_chatter(km["pos"] + Vector2(0, -20), kline, Color("#fff2a6"), 2.4)
			else:
				km["pos"] = km["pos"] + offset.normalized() * minf(offset.length(), 42.0 * delta)
		else:
			var drift = Vector2(sin(float(km["phase"]) * 0.25) * 8.0, cos(float(km["phase"]) * 0.2) * 3.0)
			var base_p: Vector2 = km["home_pos"]
			km["pos"] = base_p + drift
			if float(km["chatter_cd"]) <= 0.0:
				km["chatter_cd"] = randf_range(10.0, 17.0)
				spawn_chatter(km["pos"] + Vector2(0, -24), gossip_lines[randi() % gossip_lines.size()], Color("#ffb8e0"), 2.8)


func draw_landmark_life():
	var t = Time.get_ticks_msec() / 1000.0

	for sh in market_shoppers:
		var spos: Vector2 = sh["pos"]
		if view_rect.has_point(spos):
			draw_villager(spos, sh["color"], t, float(sh["phase"]))

	for att in gas_attendants:
		var apos: Vector2 = att["pos"]
		if view_rect.has_point(apos):
			draw_villager(apos, att["color"], t, float(att["phase"]))
			draw_string(ThemeDB.fallback_font, apos + Vector2(-14, -22), "FUEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#ffe38e"))

	for gc in gas_customers:
		var gpos: Vector2 = gc["pos"]
		if view_rect.has_point(gpos):
			draw_vehicle(gpos, "car", gc["color"], bool(gc["flip"]), t)
			if str(gc["kind"]) == "taxi":
				draw_rect(Rect2(gpos + Vector2(-5, -25), Vector2(10, 4)), Color("#1a1a1e"))
				draw_string(ThemeDB.fallback_font, gpos + Vector2(-10, -27), "TAXI", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#fff078"))
			if str(gc["state"]) == "refueling":
				draw_string(ThemeDB.fallback_font, gpos + Vector2(-18, -35), "REFUELING", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#8ef59e"))

	for hp in hospital_staff_and_patients:
		var hpos: Vector2 = hp["pos"]
		if view_rect.has_point(hpos):
			draw_villager(hpos, hp["color"], t, float(hp["phase"]))
			var tag = "DR" if str(hp["role"]) == "doctor" else "PAT"
			var tcol = Color("#9be7ff") if str(hp["role"]) == "doctor" else Color("#ffd8b0")
			draw_string(ThemeDB.fallback_font, hpos + Vector2(-8, -22), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, tcol)

	for km in school_kids_and_mothers:
		var kpos: Vector2 = km["pos"]
		if view_rect.has_point(kpos):
			if str(km["role"]) == "kid":
				var bob = absf(sin(float(km["phase"]))) * 1.4
				draw_oval(kpos + Vector2(0, 8), Vector2(6, 2.5), Color(0, 0, 0, 0.28))
				draw_rect(Rect2(kpos + Vector2(-4, -6 - bob), Vector2(8, 11)), km["color"])
				draw_circle(kpos + Vector2(0, -10 - bob), 4.0, Color("#e2ba90"))
				draw_string(ThemeDB.fallback_font, kpos + Vector2(-6, -17), "KID", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color("#fff2a6"))
			else:
				draw_villager(kpos, km["color"], t, float(km["phase"]))
				draw_string(ThemeDB.fallback_font, kpos + Vector2(-10, -22), "MOM", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#ffc4e6"))


# ------------------------------------------------------------------
# Supply chain sabotage interaction (F key)
# ------------------------------------------------------------------
func get_nearest_sabotage_target() -> String:
	var best_key = ""
	var best_dist = 78.0
	for key in supply_nodes.keys():
		var node: Dictionary = supply_nodes[key]
		if float(node["sabotage_timer"]) > 0.0:
			continue
		var d = player_position.distance_to(node["position"])
		if d <= best_dist:
			best_dist = d
			best_key = key
	return best_key


func handle_sabotage_interaction():
	var key = get_nearest_sabotage_target()
	if key == "":
		return
	var node: Dictionary = supply_nodes[key]
	node["sabotage_timer"] = 95.0
	node["integrity"] = maxf(20.0, float(node["integrity"]) - 45.0)
	if key == "cart" and not economy_cart.is_empty():
		economy_cart["cargo"] = 0
		economy_cart["cargo_type"] = "none"
		economy_cart["sabotage_timer"] = 75.0
	elif key == "farm":
		farm_wheat = maxi(0, farm_wheat - 3)
		farm_sections["vegetable"]["stock"] = maxi(0, int(farm_sections["vegetable"]["stock"]) - 3)
		farm_sections["tomato"]["stock"] = maxi(0, int(farm_sections["tomato"]["stock"]) - 3)
		farm_sections["poultry"]["stock"] = maxi(0, int(farm_sections["poultry"]["stock"]) - 2)
		raw_paddy = maxi(0, raw_paddy - 3)
	elif key == "mill":
		mill_flour = maxi(0, mill_flour - 2)
		milled_rice = maxi(0, milled_rice - 3)
	elif key == "bakery":
		bakery_bread = maxi(0, bakery_bread - 2)
	elif key == "market":
		market_bread = maxi(0, market_bread - 3)
		storehouse_stats["vegetable"]["supermarket"] = maxi(0, int(storehouse_stats["vegetable"]["supermarket"]) - 2)
		storehouse_stats["rice"]["supermarket"] = maxi(0, int(storehouse_stats["rice"]["supermarket"]) - 2)
	elif key == "butcher":
		butcher_meat = maxi(0, butcher_meat - 3)
		storehouse_stats["meat"]["supermarket"] = 0
		storehouse_stats["meat"]["vendor"] = 0
		for pc in product_carts:
			if str(pc.get("product", "")) == "meat":
				pc["sabotage_timer"] = 75.0
				pc["qty"] = 0

	kingdom_control = maxf(0.0, kingdom_control - 3.5)
	royal_loyalty = maxf(0.0, royal_loyalty - 2.0)
	economy_message = "Sabotage! " + str(node["label"]) + " disrupted."
	economy_message_timer = 7.0
	spawn_chatter(node["position"] + Vector2(0, -24), "Sabotaged!", Color("#ff7666"), 4.0)
	emit_sound_ripple(node["position"], 210.0)
	register_rumor(str(node["label"]) + " sabotaged!", 0.85, not player_is_hidden)

	for v in villagers:
		if v[0].distance_to(player_position) <= 180.0 and not player_is_hidden:
			v[7] = "fleeing"
			v[8] = 5.5
			v[12] = maxf(0.0, float(v[12]) - 12.0)
			spawn_chatter(v[0] + Vector2(0, -26), "Help! Saboteur!", Color("#ffd269"), 4.0)
			alert_nearby_guards(v[0])


# ------------------------------------------------------------------
# House, Royal Manor entry, exit and door interaction
# ------------------------------------------------------------------
func handle_house_interaction():
	if entered_royal_residence:
		player_position = Vector2(ROYAL_RESIDENCE.position.x + ROYAL_RESIDENCE.size.x * 0.5, ROYAL_RESIDENCE.end.y + 12.0)
		entered_royal_residence = false
		player_is_hidden = false
		return

	if entered_house_index >= 0:
		var house_pos: Vector2 = houses[entered_house_index]
		player_position = house_pos + Vector2(45, 84)
		entered_house_index = -1
		house_door_target = 1.0
		house_door_close_timer = 0.55
		player_is_hidden = false
		return

	var manor_door = Vector2(ROYAL_RESIDENCE.position.x + ROYAL_RESIDENCE.size.x * 0.5, ROYAL_RESIDENCE.end.y)
	if player_position.distance_to(manor_door) <= 48.0:
		entered_royal_residence = true
		player_position = ROYAL_RESIDENCE.position + Vector2(ROYAL_RESIDENCE.size.x * 0.5, 56.0)
		player_facing = Vector2.UP
		player_is_hidden = true
		return

	var nearest_index = -1
	var nearest_distance = 999999.0
	for i in range(houses.size()):
		var door_pos: Vector2 = houses[i] + Vector2(45, 72)
		var distance = player_position.distance_to(door_pos)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_index = i
	if nearest_index >= 0 and nearest_distance <= 48.0:
		entered_house_index = nearest_index
		animated_door_house_index = nearest_index
		house_door_open_amount = 0.0
		house_door_target = 1.0
		house_door_close_timer = 0.0
		player_position = houses[nearest_index] + Vector2(45, 38)
		player_facing = Vector2.DOWN
		player_is_hidden = true


func keep_player_inside_house():
	var h: Vector2 = houses[entered_house_index]
	player_position.x = clampf(player_position.x, h.x + 13.0, h.x + 77.0)
	player_position.y = clampf(player_position.y, h.y + 12.0, h.y + 52.0)


func keep_player_inside_royal_residence():
	player_position.x = clampf(player_position.x, ROYAL_RESIDENCE.position.x + 14.0, ROYAL_RESIDENCE.end.x - 14.0)
	player_position.y = clampf(player_position.y, ROYAL_RESIDENCE.position.y + 14.0, ROYAL_RESIDENCE.end.y - 12.0)


func is_near_house_door() -> bool:
	if entered_house_index >= 0 or entered_royal_residence:
		return true
	var manor_door = Vector2(ROYAL_RESIDENCE.position.x + ROYAL_RESIDENCE.size.x * 0.5, ROYAL_RESIDENCE.end.y)
	if player_position.distance_to(manor_door) <= 48.0:
		return true
	for h in houses:
		if player_position.distance_to(h + Vector2(45, 72)) <= 48.0:
			return true
	return false


# ------------------------------------------------------------------
# Collision
# ------------------------------------------------------------------
func is_blocked(p: Vector2, allow_entered_house: bool = false) -> bool:
	var rr = PLAYER_RADIUS * PLAYER_RADIUS
	for collider_i in range(colliders.size()):
		if allow_entered_house and entered_house_index >= 0 and collider_i == house_collider_indices[entered_house_index]:
			continue
		var r: Rect2 = colliders[collider_i]
		if allow_entered_house and entered_royal_residence and r.intersects(ROYAL_RESIDENCE):
			continue
		var cx = clampf(p.x, r.position.x, r.position.x + r.size.x)
		var cy = clampf(p.y, r.position.y, r.position.y + r.size.y)
		if p.distance_squared_to(Vector2(cx, cy)) < rr:
			return true
	for c in circle_colliders:
		var lim = c.z + PLAYER_RADIUS
		if p.distance_squared_to(Vector2(c.x, c.y)) < lim * lim:
			return true
	for e in ellipse_colliders:
		var dx = (p.x - e.position.x) / (e.size.x + PLAYER_RADIUS)
		var dy = (p.y - e.position.y) / (e.size.y + PLAYER_RADIUS)
		if dx * dx + dy * dy < 1.0:
			return true
	return false


func vis(r: Rect2) -> bool:
	return view_rect.intersects(r)


# ------------------------------------------------------------------
# One-time world generation
# ------------------------------------------------------------------
func add_path(points: Array, width: float):
	dirt_paths.append({"pts": PackedVector2Array(points), "w": width})


func add_house(p: Vector2, lane_y: float):
	houses.append(p)
	house_collider_indices.append(colliders.size())
	colliders.append(Rect2(p.x - 10, p.y - 35, 100, 100))
	var house_number = houses.size()
	var family_size = 2 + (house_number % 3)
	households.append({
		"number": house_number,
		"position": p,
		"family_size": family_size,
		"members": ["Adult 1", "Adult 2"] if family_size == 2 else (["Adult 1", "Adult 2", "Child"] if family_size == 3 else ["Adult 1", "Adult 2", "Child 1", "Child 2"]),
		"food": 6 + (house_number % 4),
		"morale": 85.0,
		"assigned_profession": "unassigned",
		"knock_timer": 0.0,
		"buyer_active": false
	})
	add_path([Vector2(p.x + 45, p.y + 66), Vector2(p.x + 45, lane_y)], 18.0)


func add_cobbles(x0: float, x1: float, y0: float, y1: float, rng: RandomNumberGenerator):
	var row = 0
	var y = y0
	while y < y1:
		var x = x0 - 10.0 + (11.0 if row % 2 == 1 else 0.0)
		while x < x1:
			var w = rng.randf_range(16, 24)
			var cx0 = maxf(x, x0)
			var cx1 = minf(x + w - 2.0, x1)
			if cx1 > cx0 + 4.0:
				var shade = rng.randf_range(-0.07, 0.07)
				var base = Color("#a49b83")
				var col = base.lightened(shade) if shade > 0 else base.darkened(-shade)
				cobbles.append({
					"rect": Rect2(cx0, y, cx1 - cx0, minf(9.5, y1 - y)),
					"color": col
				})
			x += w
		y += 11.0
		row += 1


func generate_details():
	var rng = RandomNumberGenerator.new()
	rng.seed = 1337

	for i in 260:
		grass_patches.append({
			"pos": Vector2(rng.randf_range(0, WORLD_SIZE.x), rng.randf_range(0, WORLD_SIZE.y)),
			"r": rng.randf_range(30, 95),
			"light": rng.randf() > 0.5
		})

	for i in 2300:
		grass_tufts.append({
			"pos": Vector2(rng.randf_range(0, WORLD_SIZE.x), rng.randf_range(0, WORLD_SIZE.y)),
			"h": rng.randf_range(4, 9),
			"shade": rng.randf()
		})

	var flower_colors = [Color("#e8d86a"), Color("#ece9f2"), Color("#c96a8a"), Color("#9a7ad0")]
	for i in 240:
		flowers.append({
			"pos": Vector2(rng.randf_range(10, WORLD_SIZE.x - 10), rng.randf_range(10, WORLD_SIZE.y - 10)),
			"col": flower_colors[rng.randi() % flower_colors.size()]
		})

	add_cobbles(0.0, WORLD_SIZE.x, 400.0, 500.0, rng)
	add_cobbles(1150.0, 1250.0, 500.0, WORLD_SIZE.y, rng)

	var cols = int(WORLD_SIZE.x / 55.0) + 3
	for i in range(-2, cols):
		var x = i * 55.0 + rng.randf_range(-10, 10)
		border_trees.append(Vector2(x, -75 + rng.randf_range(-10, 10)))
		border_trees.append(Vector2(x, -22 + rng.randf_range(-10, 10)))
		border_trees.append(Vector2(x + 25, WORLD_SIZE.y + 22 + rng.randf_range(-10, 10)))
		border_trees.append(Vector2(x + 25, WORLD_SIZE.y + 70 + rng.randf_range(-10, 10)))
	var rows = int(WORLD_SIZE.y / 55.0) + 1
	for i in range(0, rows):
		var y = i * 55.0
		border_trees.append(Vector2(-75 + rng.randf_range(-10, 10), y))
		border_trees.append(Vector2(-22 + rng.randf_range(-10, 10), y + 25))
		border_trees.append(Vector2(WORLD_SIZE.x + 22 + rng.randf_range(-10, 10), y))
		border_trees.append(Vector2(WORLD_SIZE.x + 70 + rng.randf_range(-10, 10), y + 25))

	# ---------------- Village cluster 1 (north-west, leaving space for Royal Manor) ----------------
	for p in [Vector2(120, 90), Vector2(260, 130), Vector2(680, 90), Vector2(820, 130)]:
		add_house(p, 215.0)
	for p in [Vector2(140, 290), Vector2(300, 300), Vector2(470, 285), Vector2(640, 300), Vector2(800, 290)]:
		add_house(p, 400.0)
	add_path([Vector2(80, 215), Vector2(900, 215)], 22.0)
	add_path([Vector2(900, 215), Vector2(900, 400)], 22.0)
	circle_colliders.append(Vector3(960, 262, 14))

	# ---------------- Village cluster 2 (south-east) ----------------
	for p in [Vector2(1330, 900), Vector2(1500, 930), Vector2(1670, 900), Vector2(1840, 930), Vector2(2010, 900), Vector2(2170, 930)]:
		add_house(p, 1030.0)
	for p in [Vector2(1330, 1110), Vector2(1500, 1090), Vector2(1670, 1110), Vector2(1840, 1090), Vector2(2010, 1110), Vector2(2170, 1090)]:
		add_house(p, 1240.0)
	add_path([Vector2(1250, 1030), Vector2(2270, 1030)], 22.0)
	add_path([Vector2(1250, 1240), Vector2(2270, 1240)], 22.0)
	add_path([Vector2(1250, 1470), Vector2(2270, 1470)], 22.0)

	# ---------------- Public buildings ----------------
	colliders.append(Rect2(HOSPITAL.position.x - 8, HOSPITAL.position.y - 16, HOSPITAL.size.x + 16, HOSPITAL.size.y + 16))
	colliders.append(Rect2(1722, 318, 60, 28))
	add_path([Vector2(1600, 332), Vector2(1600, 400)], 44.0)

	colliders.append(Rect2(SUPERMARKET.position.x - 6, SUPERMARKET.position.y - 12, SUPERMARKET.size.x + 12, SUPERMARKET.size.y + 12))
	colliders.append(Rect2(1808, 358, 44, 22))
	colliders.append(Rect2(1908, 358, 44, 22))

	colliders.append(Rect2(TAVERN.position.x - 12, TAVERN.position.y - 46, TAVERN.size.x + 24, TAVERN.size.y + 46))
	add_path([Vector2(2175, 332), Vector2(2175, 400)], 30.0)
	colliders.append(Rect2(2052, 298, 22, 22))
	circle_colliders.append(Vector3(2080, 322, 10))

	colliders.append(Rect2(SCHOOL.position.x - 10, SCHOOL.position.y - 20, SCHOOL.size.x + 20, SCHOOL.size.y + 20))
	add_path([Vector2(1440, 1422), Vector2(1440, 1470)], 40.0)
	colliders.append(Rect2(CHURCH.position.x - 10, CHURCH.position.y - 24, CHURCH.size.x + 20, CHURCH.size.y + 24))
	add_path([Vector2(1775, 1422), Vector2(1775, 1470)], 34.0)
# ---------------- Central Bank & 4 Sub-Branches ----------------
	colliders.append(Rect2(CENTRAL_BANK.position.x - 8, CENTRAL_BANK.position.y - 24, CENTRAL_BANK.size.x + 16, CENTRAL_BANK.size.y + 24))
	add_path([Vector2(CENTRAL_BANK.position.x + CENTRAL_BANK.size.x * 0.5, CENTRAL_BANK.end.y), Vector2(CENTRAL_BANK.position.x + CENTRAL_BANK.size.x * 0.5, 400.0)], 24.0)
	for sb in SUB_BRANCHES:
		var sr: Rect2 = sb["rect"]
		colliders.append(Rect2(sr.position.x - 6, sr.position.y - 18, sr.size.x + 12, sr.size.y + 18))
	colliders.append(Rect2(1339, 526, 122, 46))
	colliders.append(Rect2(1500, 590, 130, 38))
	circle_colliders.append(Vector3(1470, 550, 5))

	for px in [1810.0, 1860.0, 1910.0]:
		colliders.append(Rect2(px - 8, 598, 16, 34))
	circle_colliders.append(Vector3(1772, 612, 5))
	circle_colliders.append(Vector3(1952, 612, 5))
	circle_colliders.append(Vector3(1722, 642, 4))
	colliders.append(Rect2(1970, 572, 88, 92))
	colliders.append(Rect2(1813, 660, 44, 22))

	stalls = []
	var stall_canopies = [Color("#c23a2c"), Color("#2f6fa8"), Color("#2f8a4a"), Color("#d98a2a"), Color("#8a3a8a")]
	var stall_cloths = [Color("#d94a3a"), Color("#e8b43a"), Color("#8fcf4c"), Color("#e8e0c8"), Color("#c96a8a")]
	for stall_i in range(10):
		var row_i = int(stall_i / 5)
		var col_i = stall_i % 5
		stalls.append([Vector2(1050 + col_i * 112, 760 + row_i * 112), stall_canopies[col_i], stall_cloths[col_i]])
	for s in stalls:
		colliders.append(Rect2(s[0].x, s[0].y, 74, 52))

	market_traders.clear()
	var trader_colors = [Color("#6b4935"), Color("#3f596d"), Color("#536b3b"), Color("#7a4b63"), Color("#80602f")]
	var trader_names = ["Maren", "Tobias", "Orin", "Sera", "Bram"]
	for i in range(stalls.size()):
		market_traders.append({
			"name": trader_names[i % trader_names.size()],
			"position": stalls[i][0] + Vector2(38, 68),
			"color": trader_colors[i % trader_colors.size()],
			"work_time": float(i) * 1.3,
			"mood": "calm",
			"chatter_cooldown": float(i) * 2.5
		})
	industry_workers = [
		{"name": "Miller Hobb", "position": Vector2(955, 1350), "color": Color("#8b6842"), "work_time": 0.0, "role": "miller", "chatter_cooldown": 3.0},
		{"name": "Baker Clara", "position": Vector2(1345, 850), "color": Color("#9a563c"), "work_time": 1.2, "role": "baker", "chatter_cooldown": 5.0},
		{"name": "Butcher Garo", "position": Vector2(1698, 822), "color": Color("#8c2d2d"), "work_time": 2.1, "role": "butcher", "chatter_cooldown": 4.5}
	]
	circle_colliders.append(Vector3(PLAZA_CENTER.x, PLAZA_CENTER.y, 36))

	# ---------------- Farm (south-west) ----------------
	farm_fences = [
		[Vector2(60, 560), Vector2(410, 560)],
		[Vector2(470, 560), Vector2(1040, 560)],
		[Vector2(60, 560), Vector2(60, 1500)],
		[Vector2(60, 1500), Vector2(1040, 1500)],
		[Vector2(1040, 560), Vector2(1040, 1500)]
	]
	colliders.append(Rect2(56, 556, 354, 8))
	colliders.append(Rect2(470, 556, 574, 8))
	colliders.append(Rect2(56, 556, 8, 948))
	colliders.append(Rect2(56, 1496, 988, 8))
	colliders.append(Rect2(1036, 556, 8, 948))
	colliders.append(Rect2(BARN.position.x - 10, BARN.position.y - 40, BARN.size.x + 20, BARN.size.y + 40))
	colliders.append(Rect2(976, 735, 48, 35))
	circle_colliders.append(Vector3(260, 740, 6))

	# Butcher Shop building near market/east route
	colliders.append(Rect2(BUTCHER_SHOP_RECT.position.x - 6, BUTCHER_SHOP_RECT.position.y - 14, BUTCHER_SHOP_RECT.size.x + 12, BUTCHER_SHOP_RECT.size.y + 14))

	# Assign vegetable, poultry, and tomato farmers from distinct houses
	var veg_home_idx = 0
	var pou_home_idx = 1
	var tom_home_idx = 2
	var rice_home_idx = 3
	var cow_home_idx = 4

	farm_sections["vegetable"]["farmer_home_idx"] = veg_home_idx
	farm_sections["poultry"]["farmer_home_idx"] = pou_home_idx
	farm_sections["tomato"]["farmer_home_idx"] = tom_home_idx
	farm_sections["rice"]["farmer_home_idx"] = rice_home_idx
	farm_sections["cow"]["farmer_home_idx"] = cow_home_idx

	if veg_home_idx < households.size():
		households[veg_home_idx]["assigned_profession"] = "vegetable_farmer"
	if pou_home_idx < households.size():
		households[pou_home_idx]["assigned_profession"] = "poultry_farmer"
	if tom_home_idx < households.size():
		households[tom_home_idx]["assigned_profession"] = "tomato_farmer"
	if rice_home_idx < households.size():
		households[rice_home_idx]["assigned_profession"] = "rice_farmer"
	if cow_home_idx < households.size():
		households[cow_home_idx]["assigned_profession"] = "cow_farmer"

	farm_workers.clear()
	var worker_specs = [
		{"name": "Alden",  "section": "vegetable", "pos": Vector2(210, 950), "home_idx": veg_home_idx},
		{"name": "Bess",   "section": "poultry",   "pos": Vector2(560, 710), "home_idx": pou_home_idx},
		{"name": "Corin",  "section": "tomato",    "pos": Vector2(560, 950), "home_idx": tom_home_idx},
		{"name": "Dora",   "section": "rice",      "pos": Vector2(250, 710), "home_idx": rice_home_idx},
		{"name": "MiloF",  "section": "cow",       "pos": Vector2(460, 1260), "home_idx": cow_home_idx}
	]
	for farmer_i in range(worker_specs.size()):
		var ws: Dictionary = worker_specs[farmer_i]
		var h_idx: int = int(ws["home_idx"])
		var home_pt = houses[h_idx] + Vector2(45, 76) if h_idx < houses.size() else Vector2(865, 1000)
		farm_workers.append({
			"name": ws["name"],
			"section": ws["section"],
			"position": ws["pos"],
			"home": home_pt,
			"work_position": ws["pos"],
			"work_time": float(farmer_i) * 0.7,
			"facing": 1.0,
			"state": "working",
			"routine_timer": 0.0,
			"produce_timer": 0.0,
			"carrying": 0,
			"loyalty": 88.0,
			"travel_route": [],
			"travel_index": 0
		})
	if households.size() > 0:
		households[households.size() - 1]["assigned_profession"] = "farmers"
		households[households.size() - 1]["members"] = ["Alden", "Bess", "Corin", "Dora"]

	product_carts = [
		{"product": "vegetable", "dest": "supermarket", "pos": Vector2(240, 960), "target_pos": SUPERMARKET_DELIVERY_POS, "qty": 0, "anim": 0.0, "sabotage_timer": 0.0},
		{"product": "vegetable", "dest": "vendor",      "pos": Vector2(260, 960), "target_pos": LOCAL_VENDOR_POS,      "qty": 0, "anim": 0.0, "sabotage_timer": 0.0},
		{"product": "vegetable", "dest": "home",        "pos": Vector2(280, 960), "target_pos": Vector2(185, 215),       "qty": 0, "anim": 0.0, "sabotage_timer": 0.0, "home_idx": 0},
		{"product": "poultry",   "dest": "supermarket", "pos": Vector2(580, 725), "target_pos": SUPERMARKET_DELIVERY_POS, "qty": 0, "anim": 0.0, "sabotage_timer": 0.0},
		{"product": "poultry",   "dest": "vendor",      "pos": Vector2(600, 725), "target_pos": LOCAL_VENDOR_POS,      "qty": 0, "anim": 0.0, "sabotage_timer": 0.0},
		{"product": "poultry",   "dest": "home",        "pos": Vector2(620, 725), "target_pos": Vector2(345, 400),       "qty": 0, "anim": 0.0, "sabotage_timer": 0.0, "home_idx": 5},
		{"product": "tomato",    "dest": "supermarket", "pos": Vector2(580, 965), "target_pos": SUPERMARKET_DELIVERY_POS, "qty": 0, "anim": 0.0, "sabotage_timer": 0.0},
		{"product": "tomato",    "dest": "vendor",      "pos": Vector2(600, 965), "target_pos": LOCAL_VENDOR_POS,      "qty": 0, "anim": 0.0, "sabotage_timer": 0.0},
		{"product": "tomato",    "dest": "home",        "pos": Vector2(620, 965), "target_pos": Vector2(1375, 1030),     "qty": 0, "anim": 0.0, "sabotage_timer": 0.0, "home_idx": 9},
		{"product": "rice",      "dest": "supermarket", "pos": Vector2(900, 1345),"target_pos": SUPERMARKET_DELIVERY_POS, "qty": 0, "anim": 0.0, "sabotage_timer": 0.0},
		{"product": "rice",      "dest": "vendor",      "pos": Vector2(915, 1345),"target_pos": LOCAL_VENDOR_POS,      "qty": 0, "anim": 0.0, "sabotage_timer": 0.0},
		{"product": "milk",      "dest": "supermarket", "pos": Vector2(830, 740), "target_pos": SUPERMARKET_DELIVERY_POS, "qty": 0, "anim": 0.0, "sabotage_timer": 0.0},
		{"product": "milk",      "dest": "vendor",      "pos": Vector2(850, 740), "target_pos": LOCAL_VENDOR_POS,      "qty": 0, "anim": 0.0, "sabotage_timer": 0.0},
		{"product": "milk",      "dest": "home",        "pos": Vector2(870, 740), "target_pos": Vector2(1545, 1240),     "qty": 0, "anim": 0.0, "sabotage_timer": 0.0, "home_idx": 16},
		{"product": "meat",      "dest": "supermarket", "pos": Vector2(1698, 815),"target_pos": SUPERMARKET_DELIVERY_POS, "qty": 0, "anim": 0.0, "sabotage_timer": 0.0},
		{"product": "meat",      "dest": "vendor",      "pos": Vector2(1680, 815),"target_pos": LOCAL_VENDOR_POS,      "qty": 0, "anim": 0.0, "sabotage_timer": 0.0},
		{"product": "meat",      "dest": "home",        "pos": Vector2(1715, 815),"target_pos": Vector2(1885, 1030),     "qty": 0, "anim": 0.0, "sabotage_timer": 0.0, "home_idx": 12}
	]

	home_buyers.clear()
	for h_i in range(households.size()):
		var hp: Vector2 = households[h_i]["position"] + Vector2(45, 76)
		home_buyers.append({
			"house_idx": h_i,
			"home_pos": hp,
			"pos": hp,
			"active": false,
			"timer": 0.0,
			"product": "vegetable"
		})

	economy_cart = {
		"position": Vector2(700, 900),
		"route": [],
		"route_index": 0,
		"state": "waiting_farm",
		"cargo": 0,
		"cargo_type": "none",
		"speed": 58.0,
		"anim": 0.0,
		"wait_timer": 0.0,
		"sabotage_timer": 0.0
	}

	supply_nodes = {
		"farm": {"label": "Farm Granary", "position": Vector2(885, 765), "integrity": 100.0, "sabotage_timer": 0.0},
		"mill": {"label": "Rice & Grain Mill", "position": Vector2(900, 1330), "integrity": 100.0, "sabotage_timer": 0.0},
		"bakery": {"label": "Market Bakery", "position": Vector2(1380, 850), "integrity": 100.0, "sabotage_timer": 0.0},
		"market": {"label": "Market Stalls", "position": Vector2(1290, 845), "integrity": 100.0, "sabotage_timer": 0.0},
		"butcher": {"label": "Butcher Shop", "position": Vector2(1698, 812), "integrity": 100.0, "sabotage_timer": 0.0},
		"cart": {"label": "Supply Cart", "position": Vector2(700, 900), "integrity": 100.0, "sabotage_timer": 0.0}
	}

	colliders.append(Rect2(878, 1290, 44, 40))
	colliders.append(Rect2(786, 1090, 32, 22))
	colliders.append(Rect2(822, 1102, 32, 22))
	add_house(Vector2(820, 920), 1050.0)
	configure_kingswell_population()
	add_path([Vector2(440, 500), Vector2(440, 1050)], 30.0)
	add_path([Vector2(865, 990), Vector2(865, 1050), Vector2(440, 1050)], 22.0)
	add_path([Vector2(885, 765), Vector2(885, 835), Vector2(440, 835)], 22.0)
	cows = [
		[Vector2(220, 1180), 0.0], [Vector2(420, 1260), 1.3], [Vector2(600, 1160), 2.6],
		[Vector2(330, 1380), 3.9], [Vector2(650, 1340), 5.1]
	]

	# ---------------- Castle (walls, towers, moat) ----------------
	var o = CASTLE_OFFSET
	var castle_rects = [
		Rect2(850, 80, 300, 26),
		Rect2(850, 80, 26, 220),
		Rect2(1124, 80, 26, 220),
		Rect2(850, 274, 126, 26),
		Rect2(1024, 274, 126, 26),
		Rect2(950, 45, 100, 90),
		Rect2(826, 56, 348, 24),
		Rect2(826, 56, 24, 262),
		Rect2(1150, 56, 24, 262),
		Rect2(826, 300, 150, 18),
		Rect2(1024, 300, 150, 18),
		Rect2(1070, 225, 22, 22)
	]
	for r in castle_rects:
		colliders.append(Rect2(r.position + o, r.size))
	for c in [Vector2(850, 80), Vector2(1150, 80), Vector2(850, 300), Vector2(1150, 300)]:
		circle_colliders.append(Vector3(c.x + o.x, c.y + o.y, 26))
	circle_colliders.append(Vector3(918 + o.x, 226 + o.y, 14))
	circle_colliders.append(Vector3(1100 + o.x, 240 + o.y, 11))

	watch_towers = [Vector2(30, 392), Vector2(30, 576), Vector2(2370, 392), Vector2(2370, 576)]
	for w in watch_towers:
		colliders.append(Rect2(w.x - 20, w.y - 62, 40, 62))

	ellipse_colliders.append(Rect2(POND_CENTER.x, POND_CENTER.y, 106, 56))
	circle_colliders.append(Vector3(1085, 650, 15))

	for x in [100.0, 350.0, 600.0, 850.0, 1050.0, 1400.0, 1650.0, 1900.0, 2150.0]:
		lantern_positions.append(Vector2(x, 396))
	for y in [720.0, 900.0, 1100.0, 1300.0, 1500.0]:
		lantern_positions.append(Vector2(1146, y))
		lantern_positions.append(Vector2(1254, y))
	for l in lantern_positions:
		circle_colliders.append(Vector3(l.x, l.y, 5))

	rock_positions = [Vector2(960, 350), Vector2(2300, 520), Vector2(1080, 1000), Vector2(2340, 1250), Vector2(40, 1250), Vector2(40, 480)]
	for r in rock_positions:
		circle_colliders.append(Vector3(r.x, r.y, 12))

	scenery_trees = [
		Vector2(60, 40), Vector2(985, 70), Vector2(1000, 200), Vector2(1410, 70), Vector2(1410, 310),
		Vector2(1800, 100), Vector2(1870, 140), Vector2(1940, 90), Vector2(2010, 135),
		Vector2(2300, 100), Vector2(2335, 210), Vector2(2320, 330), Vector2(45, 170), Vector2(45, 340),
		Vector2(1090, 545), Vector2(1100, 900), Vector2(1105, 1130), Vector2(1100, 1300), Vector2(1100, 1450),
		Vector2(1300, 1540), Vector2(1500, 1545), Vector2(1700, 1540), Vector2(1900, 1545), Vector2(2100, 1540),
		Vector2(2300, 1500), Vector2(2335, 1300), Vector2(2330, 1130), Vector2(2335, 940), Vector2(2330, 760),
		Vector2(2330, 560), Vector2(60, 1545), Vector2(300, 1550), Vector2(560, 1548), Vector2(820, 1545), Vector2(1000, 1548)
	]
	for tr in scenery_trees:
		circle_colliders.append(Vector3(tr.x, tr.y + 22, 9))

	guard_units = [
		{"position": Vector2(360, 450), "route": [Vector2(260, 450), Vector2(2200, 450)], "target": 1, "facing": Vector2.RIGHT, "speed": 62.0, "anim": 0.2},
		{"position": Vector2(1140, 680), "route": [Vector2(1140, 560), Vector2(1140, 1480)], "target": 1, "facing": Vector2.RIGHT, "speed": 54.0, "anim": 1.4},
		{"position": Vector2(300, 215), "route": [Vector2(100, 215), Vector2(900, 215)], "target": 1, "facing": Vector2.RIGHT, "speed": 48.0, "anim": 2.8},
		{"position": Vector2(1500, 1030), "route": [Vector2(1320, 1030), Vector2(2220, 1030)], "target": 1, "facing": Vector2.RIGHT, "speed": 58.0, "anim": 4.1},
		{"position": Vector2(1600, 382), "route": [Vector2(1450, 382), Vector2(2200, 382)], "target": 1, "facing": Vector2.RIGHT, "speed": 46.0, "anim": 4.7},
		{"position": Vector2(1200, 250), "route": [Vector2(1090, 225), Vector2(1310, 225), Vector2(1310, 320), Vector2(1090, 320)], "target": 1, "facing": Vector2.RIGHT, "speed": 34.0, "anim": 5.2},
		{"position": Vector2(525, 225), "route": [Vector2(475, 225), Vector2(580, 225)], "target": 1, "facing": Vector2.RIGHT, "speed": 32.0, "anim": 5.8}
	]

	for guard in guard_units:
		guard["state"] = "unaware"
		guard["suspicion"] = 0.0
		guard["last_known_position"] = guard["position"]
		guard["search_timer"] = 0.0
		guard["search_angle"] = 0.0


# ------------------------------------------------------------------
# Main drawing
# ------------------------------------------------------------------
func _draw():
	var t = Time.get_ticks_msec() / 1000.0
	view_rect = Rect2(player_position - Vector2(900, 600), Vector2(1800, 1200))

	draw_rect(Rect2(-900, -900, WORLD_SIZE.x + 1800, WORLD_SIZE.y + 1800), Color("#16281a"))
	draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), Color("#587d42"))

	for p in grass_patches:
		if view_rect.has_point(p["pos"]):
			var c = Color(0.45, 0.62, 0.3, 0.22) if p["light"] else Color(0.2, 0.36, 0.18, 0.22)
			draw_oval(p["pos"], Vector2(p["r"], p["r"] * 0.65), c)

	for g in grass_tufts:
		var gp: Vector2 = g["pos"]
		if view_rect.has_point(gp):
			var gc = Color("#3f6a30") if g["shade"] < 0.5 else Color("#7aa355")
			var sway = sin(t * 1.5 + gp.x * 0.05) * 1.2
			draw_line(gp, gp + Vector2(sway - 2, -g["h"]), gc, 1.2)
			draw_line(gp, gp + Vector2(sway + 2, -g["h"] * 0.8), gc, 1.2)

	for f in flowers:
		if view_rect.has_point(f["pos"]):
			draw_line(f["pos"], f["pos"] + Vector2(0, 4), Color("#3f6a30"), 1.0)
			draw_circle(f["pos"], 2.0, f["col"])

	for bt in border_trees:
		if view_rect.has_point(bt):
			draw_tree(bt, 1.15, true)

	draw_farm_ground()

	for dp in dirt_paths:
		draw_dirt_path(dp["pts"], dp["w"])

	if vis(Rect2(1144, 500, 112, 1100)):
		draw_rect(Rect2(1144, 500, 112, 1100), Color("#6e6552"))
		draw_rect(Rect2(1150, 500, 100, 1100), Color("#a49b83"))

	draw_rect(Rect2(0, 394, 2400, 112), Color("#6e6552"))
	draw_rect(Rect2(0, 400, 2400, 100), Color("#a49b83"))
	for c in cobbles:
		if view_rect.has_point(c["rect"].position):
			draw_rect(c["rect"], c["color"])
	draw_line(Vector2(0, 430), Vector2(2400, 430), Color(0, 0, 0, 0.10), 3.0)
	draw_line(Vector2(0, 470), Vector2(2400, 470), Color(0, 0, 0, 0.10), 3.0)
	draw_line(Vector2(0, 401), Vector2(2400, 401), Color(0, 0, 0, 0.25), 3.0)
	draw_line(Vector2(0, 499), Vector2(2400, 499), Color(0, 0, 0, 0.2), 3.0)
	draw_line(Vector2(1180, 500), Vector2(1180, 1600), Color(0, 0, 0, 0.10), 3.0)
	draw_line(Vector2(1220, 500), Vector2(1220, 1600), Color(0, 0, 0, 0.10), 3.0)
	draw_line(Vector2(1151, 500), Vector2(1151, 1600), Color(0, 0, 0, 0.22), 3.0)
	draw_line(Vector2(1249, 500), Vector2(1249, 1600), Color(0, 0, 0, 0.22), 3.0)
	draw_road_signs_and_traffic_lights()

	if vis(Rect2(POND_CENTER - Vector2(130, 80), Vector2(260, 160))):
		draw_pond(POND_CENTER, t)

	if vis(Rect2(PLAZA_CENTER - Vector2(120, 80), Vector2(240, 160))):
		draw_plaza(t)

	if vis(BUS_LOT):
		draw_bus_stop(BUS_LOT, t)
	if vis(PETROL_LOT):
		draw_petrol(PETROL_LOT, t)
	if vis(BUTCHER_SHOP_RECT.grow(60)):
		draw_butcher_shop(BUTCHER_SHOP_RECT)

	if vis(Rect2(1000, 0, 420, 440)):
		draw_set_transform(CASTLE_OFFSET, 0.0, Vector2.ONE)
		draw_castle(t)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	draw_throne_and_ministers()
	draw_royal_residence_and_queen(t)

	for house_i in range(houses.size()):
		var h: Vector2 = houses[house_i]
		if vis(Rect2(h.x - 30, h.y - 70, 170, 190)):
			if house_i == entered_house_index:
				draw_house_interior(h)
			else:
				draw_house(h, house_i)
				draw_house_number_plate(h, house_i)
				var hh = households[house_i]
				var food_tag = " [Food:" + str(hh["food"]) + "]"
				draw_string(ThemeDB.fallback_font, h + Vector2(24, 88), "K-%02d" % (house_i + 1) + food_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#fff0bd"))
			draw_bush(h + Vector2(-7, 68))
			draw_bush(h + Vector2(102, 67))

	draw_well(Vector2(960, 262))
	draw_public_park(t)

	if vis(Rect2(HOSPITAL.position - Vector2(20, 80), HOSPITAL.size + Vector2(120, 140))):
		draw_hospital(HOSPITAL, t)
		draw_vehicle(Vector2(1752, 346), "ambulance", Color("#f4f6f7"), false, t)
	if vis(Rect2(SUPERMARKET.position - Vector2(20, 60), SUPERMARKET.size + Vector2(40, 140))):
		draw_supermarket(SUPERMARKET, t)
	if vis(Rect2(TAVERN.position - Vector2(40, 80), TAVERN.size + Vector2(80, 120))):
		draw_tavern(TAVERN, t)
		draw_crate(Vector2(2052, 298))
		draw_barrel(Vector2(2080, 322))
	if vis(Rect2(SCHOOL.position - Vector2(20, 60), SCHOOL.size + Vector2(40, 100))):
		draw_school(SCHOOL, t)
	if vis(Rect2(CHURCH.position - Vector2(20, 120), CHURCH.size + Vector2(40, 160))):
		draw_church(CHURCH, t)

	for s in stalls:
		if vis(Rect2(s[0].x - 20, s[0].y - 20, 120, 100)):
			draw_stall(s[0], s[1], s[2])
	draw_sign(Vector2(1368, 755), Vector2(94, 20), "BAKERY", Color("#795735"), Color("#f4e5bd"), 11)

	# Named household residents are rendered once in the civilian layer below.
	# The worker records above remain active for the existing economy simulation.
	draw_landmark_life()

	draw_farm_structures(t)

	for pc in product_carts:
		if int(pc.get("qty", 0)) > 0 and view_rect.grow(60).has_point(pc["pos"]):
			draw_product_cart(pc["pos"], str(pc["product"]), str(pc["dest"]), int(pc["qty"]), float(pc["anim"]))

	if not economy_cart.is_empty() and view_rect.grow(50).has_point(economy_cart["position"]):
		draw_supply_cart(economy_cart["position"], str(economy_cart["cargo_type"]), int(economy_cart["cargo"]), float(economy_cart["anim"]))

	for key in supply_nodes.keys():
		var node: Dictionary = supply_nodes[key]
		var npos: Vector2 = node["position"]
		if float(node["sabotage_timer"]) > 0.0 and view_rect.has_point(npos):
			for i in 4:
				var sp = fmod(t * 0.9 + float(i) * 0.25, 1.0)
				draw_circle(npos + Vector2(sin(t * 4.0 + i) * 6.0, -10.0 - sp * 38.0), 5.0 + sp * 8.0, Color(0.18, 0.16, 0.16, 0.45 * (1.0 - sp)))
			draw_string(ThemeDB.fallback_font, npos + Vector2(-34, -26), "SABOTAGED", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#ff6b5b"))

	draw_campfire(Vector2(1085, 650), t)

	for r in rock_positions:
		if view_rect.has_point(r):
			draw_rock(r)

	for l in lantern_positions:
		if view_rect.has_point(l):
			draw_lantern(l, t)

	for w in watch_towers:
		if view_rect.has_point(w):
			draw_watch_tower(w, t)

	var span = WORLD_SIZE.x + 400.0
	draw_vehicle(Vector2(fmod(t * 70.0, span) - 200.0, 480), "bus", Color("#d9a21f"), false, t)
	draw_vehicle(Vector2(span - fmod(t * 95.0 + 600.0, span) - 200.0, 440), "car", Color("#2f6fa8"), true, t)
	draw_vehicle(Vector2(fmod(t * 120.0 + 1300.0, span) - 200.0, 480), "car", Color("#b5342c"), false, t)
	draw_vehicle(Vector2(span - fmod(t * 60.0 + 1500.0, span) - 200.0, 440), "bus", Color("#3a8a5a"), true, t)

	draw_sound_ripples()

	for v in villagers:
		var vp: Vector2 = v[0]
		if view_rect.has_point(vp):
			draw_villager(vp, v[2], t, v[3])
			var v_loyalty = float(v[12])
			var name_col = Color("#d8e6c8") if v_loyalty >= 60.0 else Color("#f2a663")
			draw_string(ThemeDB.fallback_font, vp + Vector2(-16, -22), str(v[9]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, name_col)
			var role_label = "FARMER / DRIVER" if str(v[16]) == "driver_vegetable_tomato_farmer" else str(v[16]).replace("_", " ").to_upper()
			draw_string(ThemeDB.fallback_font, vp + Vector2(-20, -12), role_label, HORIZONTAL_ALIGNMENT_LEFT, 120, 6, Color("#f0d9a8"))
			if v[7] == "fleeing":
				draw_string(ThemeDB.fallback_font, vp + Vector2(-4, -33), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffcf55"))
			elif v[7] == "chatting":
				draw_string(ThemeDB.fallback_font, vp + Vector2(-10, -33), "...", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#9fe3ff"))

	for chat in social_chatter:
		var cpos: Vector2 = chat["pos"]
		if view_rect.has_point(cpos):
			var msg: String = str(chat["text"])
			var box_w = maxf(64.0, float(msg.length()) * 5.6 + 10.0)
			draw_rect(Rect2(cpos + Vector2(-box_w * 0.5, -16), Vector2(box_w, 16)), Color(0.08, 0.09, 0.08, 0.84))
			draw_string(ThemeDB.fallback_font, cpos + Vector2(-box_w * 0.5 + 5, -4), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, chat["color"])

	for guard in guard_units:
		var gp: Vector2 = guard["position"]
		if view_rect.grow(guard_vision_range).has_point(gp):
			draw_guard_vision(gp, guard["facing"], guard_vision_range, guard_vision_half_angle, guard["state"])

	draw_assassin(player_position, player_facing, player_is_moving, player_is_running, player_anim_time)
	if player_is_hidden:
		draw_string(ThemeDB.fallback_font, player_position + Vector2(-27, -31), "HIDDEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#b8d7a0"))
	elif player_is_crouching:
		draw_string(ThemeDB.fallback_font, player_position + Vector2(-30, -31), "CROUCHING", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#d8c99a"))

	for tree in scenery_trees:
		if view_rect.has_point(tree):
			draw_tree(tree, 1.0, false)

	for guard in guard_units:
		var gp: Vector2 = guard["position"]
		if view_rect.grow(30).has_point(gp):
			draw_guard(gp, guard["facing"], guard["anim"])
			draw_guard_status(gp, guard["state"], float(guard["suspicion"]))

	draw_castle_ledger_and_assassin(t)

	if view_rect.grow(40).has_point(king_position):
		draw_king(king_position, king_facing, king_anim_time)

	draw_time_of_day_atmosphere(t)

	if is_near_house_door():
		var prompt = "E  -  Leave" if (entered_house_index >= 0 or entered_royal_residence) else "E  -  Enter"
		draw_string(ThemeDB.fallback_font, player_position + Vector2(-48, -34), prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#fff0bd"))
	else:
		var sab_key = get_nearest_sabotage_target()
		if sab_key != "":
			var sab_label = str(supply_nodes[sab_key]["label"])
			draw_string(ThemeDB.fallback_font, player_position + Vector2(-62, -34), "F  -  Sabotage " + sab_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ff9678"))
		elif can_steal_castle_ledger():
			var pct = int(clampf(ledger_steal_progress, 0.0, 1.0) * 100.0)
			draw_string(ThemeDB.fallback_font, player_position + Vector2(-86, -34), "Hold G - Steal Royal Ledger (" + str(pct) + "%)", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffd166"))

	# Expanded Supply Chain & Kingdom Control HUD
	var hud_pos = player_position + Vector2(-850, -555)
	var clock_hour = int(floor(kingdom_minutes / 60.0)) % 24
	var clock_minute = int(floor(kingdom_minutes)) % 60
	var clock_text = "%02d:%02d" % [clock_hour, clock_minute]
	draw_rect(Rect2(hud_pos, Vector2(440, 215)), Color(0.08, 0.10, 0.08, 0.88))
	draw_string(ThemeDB.fallback_font, hud_pos + Vector2(12, 18), "KINGDOM  |  DAY " + str(kingdom_day) + "  " + clock_text + "  |  Gold " + str(kingdom_gold) + "  |  " + str(kingdom_bdt) + " BDT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#f0dfb0"))
	draw_string(ThemeDB.fallback_font, hud_pos + Vector2(12, 36), "Veg:" + str(farm_sections["vegetable"]["stock"]) + "(40৳)  Rice:" + str(milled_rice) + "(55৳)  Tom:" + str(farm_sections["tomato"]["stock"]) + "(20৳)", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#e6d5a8"))
	draw_string(ThemeDB.fallback_font, hud_pos + Vector2(12, 52), "Pou:" + str(farm_sections["poultry"]["stock"]) + "(200৳)  Milk:" + str(barn_milk) + "(80৳)  Meat:" + str(butcher_meat) + "(800৳)", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#ffe29e"))
	draw_string(ThemeDB.fallback_font, hud_pos + Vector2(12, 70), "Sup/Con -> Veg:" + str(storehouse_stats["vegetable"]["supplied"]) + "/" + str(storehouse_stats["vegetable"]["consumed"]) + "  Rice:" + str(storehouse_stats["rice"]["supplied"]) + "/" + str(storehouse_stats["rice"]["consumed"]) + "  Meat:" + str(storehouse_stats["meat"]["supplied"]) + "/" + str(storehouse_stats["meat"]["consumed"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#b9d69a"))
	draw_string(ThemeDB.fallback_font, hud_pos + Vector2(12, 86), "Sup/Con -> Tom:" + str(storehouse_stats["tomato"]["supplied"]) + "/" + str(storehouse_stats["tomato"]["consumed"]) + "  Pou:" + str(storehouse_stats["poultry"]["supplied"]) + "/" + str(storehouse_stats["poultry"]["consumed"]) + "  Milk:" + str(storehouse_stats["milk"]["supplied"]) + "/" + str(storehouse_stats["milk"]["consumed"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#b9d69a"))
	draw_string(ThemeDB.fallback_font, hud_pos + Vector2(12, 106), "Food " + str(int(kingdom_food_supply)) + "%  |  Loyalty " + str(int(royal_loyalty)) + "%  |  Control " + str(int(kingdom_control)) + "%", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#b9d69a"))

	var disrupted: Array = []
	for k in supply_nodes.keys():
		if float(supply_nodes[k]["sabotage_timer"]) > 0.0:
			disrupted.append(str(supply_nodes[k]["label"]))
	var chain_status = "Supply Chain: Operational" if disrupted.is_empty() else "Disrupted: " + ", ".join(disrupted)
	var chain_col = Color("#9fd48b") if disrupted.is_empty() else Color("#ff7c6b")
	draw_string(ThemeDB.fallback_font, hud_pos + Vector2(12, 126), chain_status, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, chain_col)

	var rumor_line = "Rumor: " + str(kingdom_rumors[kingdom_rumors.size() - 1]["text"]) if not kingdom_rumors.is_empty() else "Rumor: Life in the kingdom is steady."
	draw_string(ThemeDB.fallback_font, hud_pos + Vector2(12, 146), rumor_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#cfe5f5"))

	var ledger_hint = "[L] Stolen Ledger: STOLEN (Press L to inspect)" if bool(confidential_economic_ledger.get("stolen", false)) else "[L] Stolen Ledger: Locked in Castle"
	var ledger_hint_col = Color("#ffd166") if bool(confidential_economic_ledger.get("stolen", false)) else Color("#a8b2bd")
	draw_string(ThemeDB.fallback_font, hud_pos + Vector2(12, 166), ledger_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ledger_hint_col)

	if economy_message_timer > 0.0:
		draw_string(ThemeDB.fallback_font, hud_pos + Vector2(12, 186), economy_message, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#f3c875"))

	if ledger_inspector_open:
		draw_stolen_ledger_inspector()

	if player_detected:
		draw_string(ThemeDB.fallback_font, player_position + Vector2(-48, -42), "SPOTTED!", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#ff5b52"))


func draw_stolen_ledger_inspector():
	var panel_pos = player_position + Vector2(220, -240)
	var panel_size = Vector2(450, 265)
	draw_rect(Rect2(panel_pos + Vector2(4, 4), panel_size), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(panel_pos, panel_size), Color(0.11, 0.09, 0.07, 0.94))
	draw_rect(Rect2(panel_pos, panel_size), Color("#e3b959"), false, 2.0)

	draw_string(ThemeDB.fallback_font, panel_pos + Vector2(16, 24), "STOLEN ROYAL LEDGER — ECONOMIC REPORT  [Press L to Close]", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffd66b"))
	draw_line(panel_pos + Vector2(14, 32), panel_pos + Vector2(panel_size.x - 14, 32), Color("#7a6030"), 1.5)

	var snap_gold = int(confidential_economic_ledger.get("snapshot_gold", 0))
	var snap_food = int(round(float(confidential_economic_ledger.get("snapshot_food", 0.0))))
	var snap_wood = int(confidential_economic_ledger.get("snapshot_wood", 0))
	var snap_wheat = int(confidential_economic_ledger.get("snapshot_wheat", 0))
	var snap_bread = int(confidential_economic_ledger.get("snapshot_bread", 0))
	var snap_loyalty = int(round(float(confidential_economic_ledger.get("snapshot_loyalty", 0.0))))
	var snap_control = int(round(float(confidential_economic_ledger.get("snapshot_control", 0.0))))
	var stolen_day = int(confidential_economic_ledger.get("stolen_at_day", 1))
	var thief_name = str(confidential_economic_ledger.get("stolen_by", "Unknown"))

	draw_string(ThemeDB.fallback_font, panel_pos + Vector2(16, 52), "Stolen on Day " + str(stolen_day) + " by " + thief_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#e8d39c"))
	draw_string(ThemeDB.fallback_font, panel_pos + Vector2(16, 74), "Recorded Treasury: " + str(snap_gold) + " Gold  |  Current: " + str(kingdom_gold) + " Gold / " + str(kingdom_bdt) + " BDT", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#fff2cc"))
	draw_string(ThemeDB.fallback_font, panel_pos + Vector2(16, 94), "Recorded Food: " + str(snap_food) + "%  |  Current Food: " + str(int(kingdom_food_supply)) + "%", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#c8e8a8"))
	draw_string(ThemeDB.fallback_font, panel_pos + Vector2(16, 114), "Recorded Stock: Wood " + str(snap_wood) + "  Wheat " + str(snap_wheat) + "  Bread " + str(snap_bread), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#e6d5a8"))
	draw_string(ThemeDB.fallback_font, panel_pos + Vector2(16, 134), "Current Stock:  Rice " + str(milled_rice) + "  Milk " + str(barn_milk) + "  Meat " + str(butcher_meat), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#d4e6f5"))
	draw_string(ThemeDB.fallback_font, panel_pos + Vector2(16, 154), "Recorded Loyalty: " + str(snap_loyalty) + "%  |  Control: " + str(snap_control) + "%", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#ffd180"))
	draw_string(ThemeDB.fallback_font, panel_pos + Vector2(16, 174), "Live Loyalty:     " + str(int(royal_loyalty)) + "%  |  Control: " + str(int(kingdom_control)) + "%", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#a8e6cf"))

	var avg_morale = 0.0
	var hungry_homes = 0
	for hh in households:
		avg_morale += float(hh.get("morale", 0.0))
		if int(hh.get("food", 0)) <= 2:
			hungry_homes += 1
	if households.size() > 0:
		avg_morale /= float(households.size())

	var econ_verdict = "Economy Condition: PROSPEROUS & STABLE"
	var verdict_col = Color("#8ef59e")
	if int(kingdom_food_supply) < 45 or int(kingdom_control) < 45:
		econ_verdict = "Economy Condition: CRITICAL SHORTAGE / UNREST"
		verdict_col = Color("#ff7666")
	elif int(kingdom_food_supply) < 75 or int(kingdom_control) < 75:
		econ_verdict = "Economy Condition: STRAINED — WATCH SUPPLY LINES"
		verdict_col = Color("#ffd166")

	draw_string(ThemeDB.fallback_font, panel_pos + Vector2(16, 200), "Avg Household Morale: " + str(int(round(avg_morale))) + "%  |  Low-Food Homes: " + str(hungry_homes) + "/" + str(households.size()), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#f2e6c9"))
	draw_string(ThemeDB.fallback_font, panel_pos + Vector2(16, 226), econ_verdict, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, verdict_col)


# ------------------------------------------------------------------
# Realistic society: atmosphere, sound ripples, rumors & ripples
# ------------------------------------------------------------------
func get_day_time_float() -> float:
	return fmod(kingdom_minutes / 60.0, 24.0)


func is_night_time() -> bool:
	var hr = get_day_time_float()
	return hr >= 20.0 or hr < 5.5


func draw_time_of_day_atmosphere(t: float):
	var hr = get_day_time_float()
	var tint = Color(0, 0, 0, 0)
	var lantern_boost = 0.0

	if hr >= 5.5 and hr < 8.0:
		var k = (hr - 5.5) / 2.5
		tint = Color(0.98, 0.78, 0.55, 0.10 * (1.0 - k))
		lantern_boost = 0.25 * (1.0 - k)
	elif hr >= 17.5 and hr < 20.5:
		var k = (hr - 17.5) / 3.0
		tint = Color(0.85, 0.45, 0.22, 0.18 * k)
		lantern_boost = 0.75 * k
	elif hr >= 20.5 or hr < 5.5:
		tint = Color(0.08, 0.14, 0.30, 0.26)
		lantern_boost = 1.0

	if tint.a > 0.005:
		draw_rect(view_rect.grow(80), tint)

	if lantern_boost > 0.02:
		var pulse = 0.92 + 0.08 * sin(t * 4.5)
		for l in lantern_positions:
			if view_rect.grow(80).has_point(l):
				draw_circle(l + Vector2(8, -22), 46.0, Color(1.0, 0.76, 0.34, 0.11 * lantern_boost * pulse))
		draw_circle(Vector2(1085, 650), 95.0, Color(1.0, 0.62, 0.22, 0.12 * lantern_boost * pulse))


func emit_sound_ripple(origin: Vector2, radius: float):
	if sound_ripples.size() > 14:
		sound_ripples.pop_front()
	sound_ripples.append({
		"pos": origin,
		"max_radius": radius,
		"age": 0.0,
		"duration": 0.75
	})
	for v in villagers:
		if v[7] == "calm" and v[0].distance_to(origin) <= radius:
			if str(v[10]) == "cautious" and randf() < 0.25:
				spawn_chatter(v[0] + Vector2(0, -25), "Did you hear footsteps?", Color("#e6d8ad"), 2.4)
	for guard in guard_units:
		if guard["state"] == "unaware" and guard["position"].distance_to(origin) <= radius * 1.15:
			guard["suspicion"] = minf(100.0, float(guard["suspicion"]) + 22.0)
			guard["last_known_position"] = origin
			if float(guard["suspicion"]) >= 55.0:
				guard["state"] = "investigating"


func update_sound_ripples(delta: float):
	for i in range(sound_ripples.size() - 1, -1, -1):
		sound_ripples[i]["age"] = float(sound_ripples[i]["age"]) + delta
		if float(sound_ripples[i]["age"]) >= float(sound_ripples[i]["duration"]):
			sound_ripples.remove_at(i)


func draw_sound_ripples():
	for r in sound_ripples:
		var prog = clampf(float(r["age"]) / float(r["duration"]), 0.0, 1.0)
		var rad = lerpf(8.0, float(r["max_radius"]), prog)
		var alpha = 0.35 * (1.0 - prog)
		if view_rect.grow(rad).has_point(r["pos"]):
			draw_arc(r["pos"], rad, 0.0, TAU, 28, Color(0.95, 0.85, 0.55, alpha), 1.4, true)


func register_rumor(text: String, tension: float = 0.5, blames_shadow: bool = false):
	if kingdom_rumors.size() > 12:
		kingdom_rumors.pop_front()
	kingdom_rumors.append({
		"text": text,
		"tension": tension,
		"blames_shadow": blames_shadow,
		"age": 0.0
	})


func update_society_ripples(delta: float):
	update_sound_ripples(delta)
	for r in kingdom_rumors:
		r["age"] = float(r["age"]) + delta

	society_ripple_timer += delta
	if society_ripple_timer < 10.0:
		return
	society_ripple_timer = 0.0

	var mill_down = float(supply_nodes["mill"]["sabotage_timer"]) > 0.0
	var bakery_down = float(supply_nodes["bakery"]["sabotage_timer"]) > 0.0
	var market_down = float(supply_nodes["market"]["sabotage_timer"]) > 0.0
	var farm_down = float(supply_nodes["farm"]["sabotage_timer"]) > 0.0
	var butcher_down = float(supply_nodes["butcher"]["sabotage_timer"]) > 0.0

	if butcher_down or butcher_meat <= 0:
		kingdom_food_supply = maxf(0.0, kingdom_food_supply - 0.5)
		register_rumor("Meat supply running low or sabotaged!", 0.75, false)

	if market_bread <= 1 or bakery_down or mill_down:
		kingdom_food_supply = maxf(0.0, kingdom_food_supply - 0.65)
		royal_loyalty = maxf(0.0, royal_loyalty - 0.45)
		for hh in households:
			hh["morale"] = maxf(0.0, float(hh["morale"]) - 0.8)
		if market_bread == 0 and (mill_down or bakery_down):
			register_rumor("Bread shortage hitting households!", 0.75, false)

	if farm_down and farm_wheat == 0:
		kingdom_control = maxf(0.0, kingdom_control - 0.4)

	if not market_down and market_bread >= 4 and royal_loyalty >= 75.0:
		for hh in households:
			hh["morale"] = minf(100.0, float(hh["morale"]) + 0.35)


# ------------------------------------------------------------------
# Social life, gossip, and NPC-to-NPC interactions
# ------------------------------------------------------------------
func spawn_chatter(pos: Vector2, text: String, col: Color = Color("#f7edd4"), duration: float = 3.2):
	if social_chatter.size() > 12:
		social_chatter.pop_front()
	social_chatter.append({
		"pos": pos,
		"text": text,
		"color": col,
		"timer": duration
	})


func update_social_interactions(delta: float):
	for i in range(social_chatter.size() - 1, -1, -1):
		social_chatter[i]["timer"] = float(social_chatter[i]["timer"]) - delta
		social_chatter[i]["pos"] = social_chatter[i]["pos"] + Vector2(0, -6.0 * delta)
		if float(social_chatter[i]["timer"]) <= 0.0:
			social_chatter.remove_at(i)

	for i in range(villagers.size()):
		var v1 = villagers[i]
		v1[13] = maxf(0.0, float(v1[13]) - delta)
		if v1[7] != "calm" or float(v1[13]) > 0.0:
			continue

		for j in range(i + 1, villagers.size()):
			var v2 = villagers[j]
			if v2[7] != "calm" or float(v2[13]) > 0.0:
				continue
			if v1[0].distance_to(v2[0]) <= 36.0:
				var is_friends = int(v1[14]) == j or int(v2[14]) == i
				v1[7] = "chatting"
				v1[8] = 3.2 if is_friends else 2.6
				v1[13] = 15.0
				v2[7] = "chatting"
				v2[8] = 3.2 if is_friends else 2.6
				v2[13] = 15.0

				var blend = 0.45 if is_friends else 0.25
				var avg_loyalty = (float(v1[12]) + float(v2[12])) * 0.5
				v1[12] = lerpf(float(v1[12]), avg_loyalty, blend)
				v2[12] = lerpf(float(v2[12]), avg_loyalty, blend)

				var mid = (v1[0] + v2[0]) * 0.5 + Vector2(0, -28)
				var line = pick_social_line(v1, v2, is_friends)
				spawn_chatter(mid, line, Color("#9fe3ff") if is_friends else Color("#e8f2d8"), 3.2)
				break

	for trader in market_traders:
		trader["chatter_cooldown"] = maxf(0.0, float(trader["chatter_cooldown"]) - delta)
		if float(trader["chatter_cooldown"]) <= 0.0:
			for v in villagers:
				if v[0].distance_to(trader["position"]) <= 85.0:
					trader["chatter_cooldown"] = 18.0
					var line = "Fresh bread & rice for sale!" if market_bread > 2 else "No flour from the mill!"
					spawn_chatter(trader["position"] + Vector2(0, -28), line, Color("#ffe39e"), 3.0)
					break


func pick_social_line(v1: Array, v2: Array, is_friends: bool = false) -> String:
	var h_idx = int(v1[11])
	var hh_food = int(households[h_idx]["food"]) if h_idx < households.size() else 5
	if not kingdom_rumors.is_empty():
		var latest: Dictionary = kingdom_rumors[kingdom_rumors.size() - 1]
		if float(latest["age"]) < 45.0:
			return str(latest["text"])
	if float(supply_nodes["bakery"]["sabotage_timer"]) > 0.0 or float(supply_nodes["mill"]["sabotage_timer"]) > 0.0:
		return "Someone wrecked the supply line!"
	if hh_food <= 2 or market_bread <= 1:
		return "Our pantry is nearly empty..."
	if float(v1[12]) < 55.0 or float(v2[12]) < 55.0:
		return "The King isn't protecting us."
	var clock_hour = int(floor(kingdom_minutes / 60.0)) % 24
	if clock_hour >= 18:
		return "Heading to the tavern tonight?"
	if is_friends:
		return "Good to see you, friend."
	return "Quiet morning in the village."


# ------------------------------------------------------------------
# Market trader & industry worker routines
# ------------------------------------------------------------------
func update_market_traders(delta: float):
	for trader in market_traders:
		trader["work_time"] = float(trader["work_time"]) + delta
	for worker in industry_workers:
		worker["work_time"] = float(worker["work_time"]) + delta

	trader_trade_timer += delta
	if trader_trade_timer >= 16.0:
		trader_trade_timer = 0.0
		if market_bread > 3 and float(supply_nodes["market"]["sabotage_timer"]) <= 0.0:
			market_bread -= 1
			kingdom_gold += 3


func update_farm_workers(delta: float):
	var farm_sabotaged = float(supply_nodes["farm"]["sabotage_timer"]) > 0.0
	for farmer in farm_workers:
		farmer["work_time"] = float(farmer["work_time"]) + delta
		farmer["routine_timer"] = float(farmer["routine_timer"]) + delta

		var state: String = str(farmer["state"])
		var target: Vector2 = farmer["work_position"]
		var sec_key: String = str(farmer.get("section", "vegetable"))

		if state == "working" or state == "working_again":
			if not farm_sabotaged:
				var efficiency = 1.25 if forest_wood > 0 else 0.7
				farmer["produce_timer"] = float(farmer["produce_timer"]) + delta * efficiency
				if float(farmer["produce_timer"]) >= 22.0:
					farmer["produce_timer"] = 0.0
					if sec_key == "rice":
						raw_paddy = mini(40, raw_paddy + 2)
						farm_sections["rice"]["stock"] = raw_paddy
					elif sec_key == "cow":
						barn_milk = mini(30, barn_milk + 1)
						farm_sections["cow"]["stock"] = maxi(1, int(farm_sections["cow"]["stock"]))
					else:
						if farm_sections.has(sec_key):
							farm_sections[sec_key]["stock"] = mini(40, int(farm_sections[sec_key]["stock"]) + 2)
					if sec_key == "vegetable" or sec_key == "tomato":
						farm_wheat += 1
					if forest_wood > 0 and randf() < 0.35:
						forest_wood -= 1

			var shift_limit = 120.0 if state == "working" else 180.0
			if float(farmer["routine_timer"]) >= shift_limit:
				farmer["state"] = "going_home" if state == "working" else "going_market"
				farmer["routine_timer"] = 0.0
				if state == "working":
					economy_message = str(farmer["name"]) + " (" + sec_key + ") heading home for meal."
					economy_message_timer = 5.0
		elif state == "going_home":
			target = farmer["home"]
			if farmer["position"].distance_to(target) <= 9.0:
				farmer["state"] = "eating"
				farmer["routine_timer"] = 0.0
		elif state == "eating":
			if float(farmer["routine_timer"]) >= 20.0:
				farmer["state"] = "returning_to_field"
				farmer["routine_timer"] = 0.0
		elif state == "returning_to_field":
			target = farmer["work_position"]
			if farmer["position"].distance_to(target) <= 9.0:
				farmer["state"] = "working_again"
				farmer["routine_timer"] = 0.0
		elif state == "going_market":
			if farmer["travel_route"].is_empty():
				farmer["travel_route"] = [Vector2(440, 1050), Vector2(440, 520), Vector2(1200, 450), Vector2(1200, 780), Vector2(1380, 850)]
				farmer["travel_index"] = 0
			if move_farmer_on_route(farmer, delta):
				farmer["state"] = "shopping"
				farmer["routine_timer"] = 0.0
				farmer["travel_route"] = []
				if market_bread > 0:
					market_bread -= 1
					kingdom_gold += 3
					spawn_chatter(farmer["position"] + Vector2(0, -24), "Bought bread for home!", Color("#b8e6a3"), 3.0)
				else:
					farmer["loyalty"] = maxf(0.0, float(farmer["loyalty"]) - 6.0)
					spawn_chatter(farmer["position"] + Vector2(0, -24), "Market stalls are empty!", Color("#ff9c78"), 3.0)
		elif state == "shopping":
			if float(farmer["routine_timer"]) >= 12.0:
				farmer["state"] = "going_home_after_market"
				farmer["routine_timer"] = 0.0
		elif state == "going_home_after_market":
			if farmer["travel_route"].is_empty():
				farmer["travel_route"] = [Vector2(1200, 450), Vector2(440, 520), Vector2(440, 1050), farmer["home"]]
				farmer["travel_index"] = 0
			if move_farmer_on_route(farmer, delta):
				farmer["state"] = "sleeping"
				farmer["routine_timer"] = 0.0
				farmer["travel_route"] = []
		elif state == "sleeping":
			if int(kingdom_minutes / 60.0) % 24 == 6 and int((kingdom_minutes - delta) / 60.0) % 24 != 6:
				farmer["state"] = "returning_to_field"
				farmer["routine_timer"] = 0.0

		if state in ["going_home", "returning_to_field"]:
			var offset: Vector2 = target - farmer["position"]
			if offset.length() > 2.0:
				var step = offset.normalized() * minf(offset.length(), 38.0 * delta)
				farmer["position"] = farmer["position"] + step
				farmer["facing"] = signf(offset.x) if absf(offset.x) > 1.0 else 1.0


func move_farmer_on_route(farmer: Dictionary, delta: float) -> bool:
	var route: Array = farmer["travel_route"]
	var index: int = int(farmer["travel_index"])
	if index >= route.size():
		return true
	var target: Vector2 = route[index]
	var offset: Vector2 = target - farmer["position"]
	if offset.length() <= 8.0:
		farmer["travel_index"] = index + 1
		return int(farmer["travel_index"]) >= route.size()
	var step = offset.normalized() * minf(offset.length(), 42.0 * delta)
	farmer["position"] = farmer["position"] + step
	if absf(offset.x) > 1.0:
		farmer["facing"] = signf(offset.x)
	return false


func update_kingdom_economy(delta: float):
	for key in supply_nodes.keys():
		var node: Dictionary = supply_nodes[key]
		if float(node["sabotage_timer"]) > 0.0:
			node["sabotage_timer"] = maxf(0.0, float(node["sabotage_timer"]) - delta)
			if float(node["sabotage_timer"]) <= 0.0:
				node["integrity"] = 100.0
				economy_message = str(node["label"]) + " has been repaired."
				economy_message_timer = 5.0

	var previous_hour = int(floor(kingdom_minutes / 60.0)) % 24
	kingdom_minutes += delta
	var current_hour = int(floor(kingdom_minutes / 60.0)) % 24
	if current_hour < previous_hour:
		kingdom_day += 1

	# Daily cow sent to butcher shop every game day
	if kingdom_day != last_butcher_cow_day:
		last_butcher_cow_day = kingdom_day
		if float(supply_nodes["butcher"]["sabotage_timer"]) <= 0.0 and int(farm_sections["cow"]["stock"]) > 0:
			farm_sections["cow"]["stock"] = int(farm_sections["cow"]["stock"]) - 1
			butcher_meat += 4
			storehouse_stats["meat"]["supplied"] = int(storehouse_stats["meat"]["supplied"]) + 4
			economy_message = "Day " + str(kingdom_day) + ": 1 cow sent to Butcher Shop (+4 meat)."
			economy_message_timer = 6.0

	if economy_message_timer > 0.0:
		economy_message_timer = maxf(0.0, economy_message_timer - delta)

	wood_harvest_timer += delta
	if wood_harvest_timer >= 22.0:
		wood_harvest_timer = 0.0
		forest_wood = mini(25, forest_wood + 1)

	milk_harvest_timer += delta
	if milk_harvest_timer >= 25.0 and farm_wheat > 0:
		milk_harvest_timer = 0.0
		barn_milk = mini(20, barn_milk + 1)

	# Rice mill converts paddy field rice into milled rice
	var mill_ok = float(supply_nodes["mill"]["sabotage_timer"]) <= 0.0
	if raw_paddy > 0 and mill_ok:
		rice_mill_timer += delta
		if rice_mill_timer >= 10.0:
			rice_mill_timer = 0.0
			raw_paddy -= 1
			milled_rice += 1
			farm_sections["rice"]["stock"] = raw_paddy
	else:
		rice_mill_timer = 0.0

	if mill_wheat > 0 and mill_ok:
		economy_update_accumulator += delta
		if economy_update_accumulator >= 12.0:
			economy_update_accumulator = 0.0
			mill_wheat -= 1
			mill_flour += 1
	else:
		economy_update_accumulator = 0.0

	var bakery_ok = float(supply_nodes["bakery"]["sabotage_timer"]) <= 0.0
	bakery_production_timer += delta
	if bakery_flour > 0 and bakery_ok and bakery_production_timer >= 8.0:
		bakery_production_timer = 0.0
		bakery_flour -= 1
		var yield_amount = 1
		if forest_wood > 0:
			forest_wood -= 1
			yield_amount += 1
		if barn_milk > 0:
			barn_milk -= 1
			yield_amount += 1
		bakery_bread += yield_amount

	var market_ok = float(supply_nodes["market"]["sabotage_timer"]) <= 0.0
	if bakery_bread > 0 and market_ok:
		market_bread += bakery_bread
		bakery_bread = 0

	var absolute_hour = int(floor(kingdom_minutes / 60.0))
	if absolute_hour != last_food_check_hour:
		last_food_check_hour = absolute_hour
		if current_hour == 7 or current_hour == 12 or current_hour == 18:
			for hh in households:
				if int(hh["food"]) > 0:
					hh["food"] = int(hh["food"]) - 1
					hh["morale"] = minf(100.0, float(hh["morale"]) + 1.5)
				elif market_bread > 0 and market_ok:
					market_bread -= 1
					kingdom_gold += 2
					hh["morale"] = minf(100.0, float(hh["morale"]) + 1.0)
				else:
					hh["morale"] = maxf(0.0, float(hh["morale"]) - 6.0)
					kingdom_food_supply = maxf(0.0, kingdom_food_supply - 1.5)

			var loyalty_sum = 0.0
			for v in villagers:
				var h_idx = int(v[11])
				if h_idx < households.size():
					var hh_morale = float(households[h_idx]["morale"])
					if hh_morale < 50.0:
						v[12] = maxf(0.0, float(v[12]) - 4.5)
					else:
						v[12] = minf(100.0, float(v[12]) + 1.0)
				loyalty_sum += float(v[12])
			if villagers.size() > 0:
				royal_loyalty = loyalty_sum / float(villagers.size())

	if kingdom_food_supply > 75.0 and market_bread > 2:
		kingdom_food_supply = minf(100.0, kingdom_food_supply + delta * 0.08)

	var active_nodes = 0
	for k in supply_nodes.keys():
		if float(supply_nodes[k]["sabotage_timer"]) <= 0.0:
			active_nodes += 1
	var infra_score = (float(active_nodes) / float(supply_nodes.size())) * 100.0
	var target_control = royal_loyalty * 0.5 + kingdom_food_supply * 0.3 + infra_score * 0.2
	kingdom_control = move_toward(kingdom_control, target_control, delta * 0.6)

	update_supply_cart(delta)


func update_product_carts_and_buyers(delta: float):
	cart_dispatch_timer += delta
	if cart_dispatch_timer >= 7.0:
		cart_dispatch_timer = 0.0
		for pc in product_carts:
			if int(pc.get("qty", 0)) > 0:
				continue
			if float(pc.get("sabotage_timer", 0.0)) > 0.0:
				continue
			var prod: String = str(pc["product"])
			var dest: String = str(pc["dest"])
			if prod == "meat" and float(supply_nodes["butcher"]["sabotage_timer"]) > 0.0:
				continue
			if prod == "rice" and float(supply_nodes["mill"]["sabotage_timer"]) > 0.0:
				continue
			if prod != "meat" and float(supply_nodes["farm"]["sabotage_timer"]) > 0.0:
				continue

			var load_amt = 0
			if prod == "rice":
				if milled_rice >= 2:
					load_amt = 2
					milled_rice -= 2
			elif prod == "milk":
				if barn_milk >= 2:
					load_amt = 2
					barn_milk -= 2
			elif prod == "meat":
				if butcher_meat >= 2:
					load_amt = 2
					butcher_meat -= 2
			elif farm_sections.has(prod) and int(farm_sections[prod]["stock"]) >= 2:
				load_amt = 2
				farm_sections[prod]["stock"] = int(farm_sections[prod]["stock"]) - 2

			if load_amt > 0:
				pc["qty"] = load_amt
				if prod == "rice":
					pc["pos"] = RICE_MILL_POS
				elif prod == "milk":
					pc["pos"] = Vector2(830, 740)
				elif prod == "meat":
					pc["pos"] = Vector2(1698, 812)
				else:
					pc["pos"] = farm_sections[prod]["pos"]

				if dest == "supermarket":
					pc["target_pos"] = SUPERMARKET_DELIVERY_POS
				elif dest == "vendor":
					pc["target_pos"] = LOCAL_VENDOR_POS
				else:
					var h_idx = int(pc.get("home_idx", 0)) % max(1, households.size())
					pc["target_pos"] = households[h_idx]["position"] + Vector2(45, 76)
				var cart_start: Vector2 = pc["pos"]
				var cart_end: Vector2 = pc["target_pos"]
				# Route to the horizontal town road, then along the north-south market road.
				pc["route"] = [cart_start, Vector2(cart_start.x, 450), Vector2(1180, 450), Vector2(1180, cart_end.y), cart_end]
				pc["route_index"] = 1

	for pc in product_carts:
		if float(pc.get("sabotage_timer", 0.0)) > 0.0:
			pc["sabotage_timer"] = maxf(0.0, float(pc["sabotage_timer"]) - delta)
			continue
		var qty = int(pc.get("qty", 0))
		if qty <= 0:
			continue
		pc["anim"] = float(pc.get("anim", 0.0)) + delta * 6.0
		var pos: Vector2 = pc["pos"]
		var route: Array = pc.get("route", [])
		var route_index: int = int(pc.get("route_index", 0))
		var tgt: Vector2 = route[route_index] if route_index < route.size() else pc["target_pos"]
		var diff = tgt - pos
		if diff.length() <= 10.0 and route_index + 1 < route.size():
			pc["route_index"] = route_index + 1
			pc["pos"] = tgt
			continue
		if diff.length() <= 10.0:
			var prod: String = str(pc["product"])
			var dest: String = str(pc["dest"])
			var unit_bdt = int(BDT_PRICES.get(prod, 40))
			kingdom_bdt += qty * unit_bdt
			if storehouse_stats.has(prod):
				storehouse_stats[prod]["supplied"] = int(storehouse_stats[prod]["supplied"]) + qty
				if dest == "supermarket":
					storehouse_stats[prod]["supermarket"] = int(storehouse_stats[prod]["supermarket"]) + qty
				elif dest == "vendor":
					storehouse_stats[prod]["vendor"] = int(storehouse_stats[prod]["vendor"]) + qty
				else:
					storehouse_stats[prod]["homes"] = int(storehouse_stats[prod]["homes"]) + qty
					var h_idx = int(pc.get("home_idx", 0))
					if h_idx < households.size():
						households[h_idx]["food"] = int(households[h_idx]["food"]) + qty
						trigger_home_buyer(h_idx, prod)
			pc["qty"] = 0
		else:
			pc["pos"] = pos + diff.normalized() * minf(diff.length(), 62.0 * delta)

	for hb in home_buyers:
		if bool(hb.get("active", false)):
			hb["timer"] = float(hb.get("timer", 0.0)) - delta
			var h_pos: Vector2 = hb["home_pos"]
			var front_pt = h_pos + Vector2(0, 14)
			hb["pos"] = hb["pos"].move_toward(front_pt, 35.0 * delta)
			if float(hb["timer"]) <= 0.0:
				hb["active"] = false
				hb["pos"] = h_pos


func trigger_home_buyer(h_idx: int, prod: String):
	if h_idx < 0 or h_idx >= home_buyers.size():
		return
	var hb: Dictionary = home_buyers[h_idx]
	hb["active"] = true
	hb["timer"] = 4.5
	hb["product"] = prod
	if storehouse_stats.has(prod):
		storehouse_stats[prod]["consumed"] = int(storehouse_stats[prod]["consumed"]) + 1
	spawn_chatter(hb["home_pos"] + Vector2(0, -26), "Door knocked! Buying " + prod + " (" + str(BDT_PRICES.get(prod, 40)) + " BDT)", Color("#c9f29b"), 3.2)


func draw_product_cart(pos: Vector2, prod: String, dest: String, qty: int, anim: float):
	var bounce = sin(anim) * 1.0
	var cart_col = Color("#7a5230")
	if prod == "milk":
		cart_col = Color("#6e8ca6")
	elif prod == "meat":
		cart_col = Color("#8f2d2d")
	elif prod == "rice":
		cart_col = Color("#9c7c44")
	draw_oval(pos + Vector2(0, 10), Vector2(16, 4), Color(0, 0, 0, 0.28))
	draw_rect(Rect2(pos + Vector2(-12, -6 + bounce), Vector2(24, 11)), cart_col)
	draw_circle(pos + Vector2(-7, 6), 4, Color("#2c2219"))
	draw_circle(pos + Vector2(7, 6), 4, Color("#2c2219"))
	draw_string(ThemeDB.fallback_font, pos + Vector2(-24, -12 + bounce), prod.substr(0, 3).to_upper() + "->" + dest.substr(0, 3).to_upper() + " x" + str(qty), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#fff3c4"))


func draw_home_buyers(t: float):
	for hb in home_buyers:
		if bool(hb.get("active", false)):
			var bp: Vector2 = hb["pos"]
			if view_rect.has_point(bp):
				draw_villager(bp, Color("#4f87a8"), t, float(hb.get("house_idx", 0)))


func draw_butcher_shop(r: Rect2):
	var cx = r.position.x + r.size.x * 0.5
	draw_box(r, Color("#c9b8a3"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(r.position.x - 6, r.position.y + 4),
		Vector2(cx, r.position.y - 28),
		Vector2(r.end.x + 6, r.position.y + 4)
	]), Color("#7d2626"))
	draw_sign(Vector2(cx - 42, r.position.y - 44), Vector2(84, 16), "BUTCHER", Color("#7d2626"), Color.WHITE, 10)
	draw_glass(Rect2(r.position.x + 12, r.position.y + 22, 24, 20))
	draw_rect(Rect2(cx + 8, r.end.y - 32, 18, 24), Color("#4a2d1b"))


func update_supply_cart(delta: float):
	if economy_cart.is_empty():
		return
	if float(economy_cart.get("sabotage_timer", 0.0)) > 0.0:
		economy_cart["sabotage_timer"] = maxf(0.0, float(economy_cart["sabotage_timer"]) - delta)
		supply_nodes["cart"]["position"] = economy_cart["position"]
		return

	economy_cart["anim"] = float(economy_cart["anim"]) + delta * 5.0
	var state: String = str(economy_cart["state"])
	if state == "waiting_farm":
		if farm_wheat >= 3 and float(supply_nodes["farm"]["sabotage_timer"]) <= 0.0:
			economy_cart["cargo"] = mini(8, farm_wheat)
			farm_wheat -= int(economy_cart["cargo"])
			economy_cart["cargo_type"] = "wheat"
			economy_cart["state"] = "to_mill"
			economy_cart["route"] = [Vector2(700, 900), Vector2(865, 1050), Vector2(900, 1330)]
			economy_cart["route_index"] = 0
	elif state == "to_mill":
		if move_supply_cart_along_route(delta):
			mill_wheat += int(economy_cart["cargo"])
			economy_cart["cargo"] = 0
			economy_cart["cargo_type"] = "none"
			economy_cart["state"] = "mill_wait"
			economy_cart["wait_timer"] = 14.0
			economy_message = "A cart delivered wheat to the windmill."
			economy_message_timer = 5.0
	elif state == "mill_wait":
		economy_cart["wait_timer"] = float(economy_cart["wait_timer"]) - delta
		if float(economy_cart["wait_timer"]) <= 0.0 and mill_flour >= 3 and float(supply_nodes["mill"]["sabotage_timer"]) <= 0.0:
			economy_cart["cargo"] = mini(8, mill_flour)
			mill_flour -= int(economy_cart["cargo"])
			economy_cart["cargo_type"] = "flour"
			economy_cart["state"] = "to_bakery"
			economy_cart["route"] = [Vector2(900, 1330), Vector2(440, 1050), Vector2(440, 520), Vector2(1200, 450), Vector2(1200, 780), Vector2(1380, 850)]
			economy_cart["route_index"] = 0
	elif state == "to_bakery":
		if move_supply_cart_along_route(delta):
			bakery_flour += int(economy_cart["cargo"])
			economy_cart["cargo"] = 0
			economy_cart["cargo_type"] = "none"
			economy_cart["state"] = "returning_farm"
			economy_cart["route"] = [Vector2(1380, 850), Vector2(1200, 450), Vector2(440, 520), Vector2(440, 1050), Vector2(865, 1000), Vector2(700, 900)]
			economy_cart["route_index"] = 0
			economy_message = "Flour reached the market bakery."
			economy_message_timer = 5.0
	elif state == "returning_farm":
		if move_supply_cart_along_route(delta):
			economy_cart["state"] = "waiting_farm"

	supply_nodes["cart"]["position"] = economy_cart["position"]


func move_supply_cart_along_route(delta: float) -> bool:
	var route: Array = economy_cart["route"]
	var index: int = int(economy_cart["route_index"])
	if index >= route.size():
		return true
	var target: Vector2 = route[index]
	var offset = target - economy_cart["position"]
	if offset.length() <= 6.0:
		economy_cart["route_index"] = index + 1
		return int(economy_cart["route_index"]) >= route.size()
	var step = offset.normalized() * minf(offset.length(), float(economy_cart["speed"]) * delta)
	economy_cart["position"] = economy_cart["position"] + step
	return false


func draw_supply_cart(pos: Vector2, cargo_type: String, cargo: int, anim: float):
	var bounce = sin(anim) * 1.0
	draw_oval(pos + Vector2(0, 12), Vector2(24, 5), Color(0, 0, 0, 0.3))
	for wx in [-15.0, 15.0]:
		draw_circle(pos + Vector2(wx, 7), 6, Color("#34291f"))
		draw_circle(pos + Vector2(wx, 7), 2.5, Color("#b6a58a"))
	draw_rect(Rect2(pos + Vector2(-22, -8 + bounce), Vector2(44, 15)), Color("#80552f"))
	draw_rect(Rect2(pos + Vector2(-19, -12 + bounce), Vector2(38, 5)), Color("#b58a50"))
	for i in mini(cargo, 5):
		var goods_color = Color("#d8b34f") if cargo_type == "wheat" else Color("#e2d6b8")
		draw_rect(Rect2(pos + Vector2(-14 + i * 6, -18 + bounce), Vector2(5, 7)), goods_color)
	draw_line(pos + Vector2(-22, -2), pos + Vector2(-34, 5), Color("#5a3b24"), 3.0)
	draw_line(pos + Vector2(22, -2), pos + Vector2(34, 5), Color("#5a3b24"), 3.0)


# ------------------------------------------------------------------
# Civilian routines, daily errands, panic and witness alerts
# ------------------------------------------------------------------
func get_villager_daily_spot(villager: Array, clock_hour: int) -> Vector2:
	var h_idx: int = int(villager[11])
	var role: String = str(villager[16])
	var age_group: String = str(villager[19])
	var home_pos: Vector2 = villager[15]
	var work_pos: Vector2 = villager[20]
	var shift: String = str(villager[21])
	var secondary_work_pos: Vector2 = villager[22] if villager.size() > 22 else home_pos
	var school_pos = Vector2(1440, 1460)
	var park_pos = Vector2(1200, 725)

	# Children: school during the day, the public park in the evening, home otherwise.
	if age_group == "child":
		if clock_hour >= 7 and clock_hour < 15:
			return school_pos + Vector2(float(h_idx % 4) * 12.0, float(h_idx % 3) * 5.0)
		if clock_hour >= 17 and clock_hour < 20:
			return park_pos + Vector2(float(h_idx % 5) * 14.0, float(h_idx % 3) * 8.0)
		return home_pos

	# Housewives take their own children to school and accompany them to the park.
	if role == "housewife":
		var has_children = h_idx < households.size() and int(households[h_idx].get("children", 0)) > 0
		if has_children and clock_hour >= 7 and clock_hour < 8:
			return school_pos + Vector2(float(h_idx % 4) * 12.0 + 8.0, float(h_idx % 3) * 5.0 + 8.0)
		if has_children and clock_hour >= 17 and clock_hour < 19:
			return park_pos + Vector2(float(h_idx % 5) * 14.0 + 8.0, float(h_idx % 3) * 8.0 + 8.0)
		return home_pos

	if role == "retired":
		if clock_hour >= 16 and clock_hour < 18:
			return park_pos + Vector2(float(h_idx % 4) * 16.0, 20.0)
		return home_pos

	# Rafiq covers the vegetable and tomato plots together in the morning,
	# then takes one of the town's four driving shifts in the afternoon.
	if role == "driver_vegetable_tomato_farmer":
		if clock_hour >= 6 and clock_hour < 14:
			return work_pos
		if clock_hour >= 14 and clock_hour < 22:
			return secondary_work_pos
		return home_pos

	# Working residents follow their assigned shift; off-duty and non-employed adults
	# spend daytime hours around the market/plaza instead of wandering randomly.
	if is_resident_on_shift(role, shift, clock_hour):
		return work_pos
	if role in ["housewife", "retired"]:
		return home_pos
	if clock_hour >= 8 and clock_hour < 18:
		return Vector2(1280 + float(h_idx % 5) * 24.0, 940 + float(h_idx % 3) * 16.0)
	return home_pos


func is_resident_on_shift(role: String, shift: String, clock_hour: int) -> bool:
	match role:
		"cattle_worker", "driver", "royal_attendant", "palace_servant":
			if shift == "B":
				return clock_hour >= 14 and clock_hour < 22
			return clock_hour >= 6 and clock_hour < 14
		"vendor", "doctor":
			if shift == "B":
				return clock_hour >= 15 and clock_hour < 23
			return clock_hour >= 7 and clock_hour < 15
		"banker":
			return clock_hour >= 8 and clock_hour < 17
		"petrol_worker":
			return clock_hour >= 6 and clock_hour < 18
		"supermarket_worker":
			return clock_hour >= 8 and clock_hour < 20
		"poultry_worker", "rice_field_worker", "rice_mill_manager", "vegetable_tomato_farmer":
			return clock_hour >= 6 and clock_hour < 14
		"teacher":
			return clock_hour >= 7 and clock_hour < 15
		_:
			return false

func configure_kingswell_population():
	var household_specs = [
		{"address": "Kingswell, Oak Street 01, House K-01", "members": [
			{"name": "Abdul Karim", "gender": "male", "age": "adult", "role": "cattle_worker", "shift": "A"},
			{"name": "Salma Begum", "gender": "female", "age": "adult", "role": "doctor", "shift": "A"},
			{"name": "Rafiq Karim", "gender": "male", "age": "adult", "role": "driver_vegetable_tomato_farmer", "shift": "A"},
			{"name": "Ayan Karim", "gender": "male", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 02, House K-02", "members": [
			{"name": "Jamal Uddin", "gender": "male", "age": "adult", "role": "cattle_worker", "shift": "A"},
			{"name": "Nasima Begum", "gender": "female", "age": "adult", "role": "doctor", "shift": "B"},
			{"name": "Farzana Jamal", "gender": "female", "age": "adult", "role": "petrol_worker", "shift": ""},
			{"name": "Nabil Jamal", "gender": "male", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 03, House K-03", "members": [
			{"name": "Mahmud Hasan", "gender": "male", "age": "adult", "role": "cattle_worker", "shift": "B"},
			{"name": "Rokeya Hasan", "gender": "female", "age": "adult", "role": "banker", "shift": ""},
			{"name": "Imran Hasan", "gender": "male", "age": "adult", "role": "driver", "shift": "B"},
			{"name": "Tania Hasan", "gender": "female", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 04, House K-04", "members": [
			{"name": "Kamal Hossain", "gender": "male", "age": "adult", "role": "cattle_worker", "shift": "B"},
			{"name": "Shirin Hossain", "gender": "female", "age": "adult", "role": "banker", "shift": ""},
			{"name": "Nusrat Hossain", "gender": "female", "age": "adult", "role": "housewife", "shift": ""},
			{"name": "Sami Hossain", "gender": "male", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 05, House K-05", "members": [
			{"name": "Anwar Ali", "gender": "male", "age": "adult", "role": "vendor", "shift": "A"},
			{"name": "Farida Ali", "gender": "female", "age": "adult", "role": "banker", "shift": ""},
			{"name": "Arif Ali", "gender": "male", "age": "adult", "role": "poultry_worker", "shift": ""},
			{"name": "Rima Ali", "gender": "female", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 06, House K-06", "members": [
			{"name": "Selim Ahmed", "gender": "male", "age": "adult", "role": "vendor", "shift": "A"},
			{"name": "Jahanara Ahmed", "gender": "female", "age": "adult", "role": "teacher", "shift": ""},
			{"name": "Mitu Ahmed", "gender": "female", "age": "adult", "role": "housewife", "shift": ""},
			{"name": "Rashed Ahmed", "gender": "male", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 07, House K-07", "members": [
			{"name": "Harun Rashid", "gender": "male", "age": "adult", "role": "vendor", "shift": "A"},
			{"name": "Ayesha Rashid", "gender": "female", "age": "adult", "role": "teacher", "shift": ""},
			{"name": "Tanvir Rashid", "gender": "male", "age": "adult", "role": "rice_mill_manager", "shift": ""},
			{"name": "Sumi Rashid", "gender": "female", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 08, House K-08", "members": [
			{"name": "Masud Rana", "gender": "male", "age": "adult", "role": "vendor", "shift": "A"},
			{"name": "Laila Rana", "gender": "female", "age": "adult", "role": "teacher", "shift": ""},
			{"name": "Nayeem Rana", "gender": "male", "age": "adult", "role": "rice_field_worker", "shift": ""},
			{"name": "Rupa Rana", "gender": "female", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 09, House K-09", "members": [
			{"name": "Bashir Ahmed", "gender": "male", "age": "adult", "role": "vendor", "shift": "A"},
			{"name": "Fatema Ahmed", "gender": "female", "age": "adult", "role": "royal_attendant", "shift": "A"},
			{"name": "Shila Ahmed", "gender": "female", "age": "adult", "role": "housewife", "shift": ""},
			{"name": "Rifat Ahmed", "gender": "male", "age": "child", "role": "student", "shift": ""},
			{"name": "Shahid Khan", "gender": "male", "age": "adult", "role": "rice_field_worker", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 10, House K-10", "members": [
			{"name": "Habib Rahman", "gender": "male", "age": "adult", "role": "vendor", "shift": "B"},
			{"name": "Monowara Rahman", "gender": "female", "age": "adult", "role": "royal_attendant", "shift": "B"},
			{"name": "Mahfuz Alam", "gender": "male", "age": "adult", "role": "driver", "shift": "B"},
			{"name": "Shakil Rahman", "gender": "male", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 11, House K-11", "members": [
			{"name": "Tarek Hossain", "gender": "male", "age": "adult", "role": "vendor", "shift": "B"},
			{"name": "Parvin Hossain", "gender": "female", "age": "adult", "role": "royal_attendant", "shift": "A"},
			{"name": "Ruma Begum", "gender": "female", "age": "adult", "role": "housewife", "shift": ""},
			{"name": "Morsheda Hossain", "gender": "female", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 12, House K-12", "members": [
			{"name": "Yusuf Khan", "gender": "male", "age": "adult", "role": "vendor", "shift": "B"},
			{"name": "Salma Khan", "gender": "female", "age": "adult", "role": "royal_attendant", "shift": "B"},
			{"name": "Joya Akter", "gender": "female", "age": "adult", "role": "housewife", "shift": ""},
			{"name": "Nusrin Khan", "gender": "female", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 13, House K-13", "members": [
			{"name": "Shafiq Islam", "gender": "male", "age": "adult", "role": "vendor", "shift": "B"},
			{"name": "Hasina Islam", "gender": "female", "age": "adult", "role": "palace_servant", "shift": "A"},
			{"name": "Sultana Parvin", "gender": "female", "age": "adult", "role": "supermarket_worker", "shift": ""},
			{"name": "Jannat Islam", "gender": "female", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 14, House K-14", "members": [
			{"name": "Rashid Miah", "gender": "male", "age": "adult", "role": "vendor", "shift": "B"},
			{"name": "Bilkis Miah", "gender": "female", "age": "adult", "role": "palace_servant", "shift": "B"},
			{"name": "Fahim Miah", "gender": "male", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 15, House K-15", "members": [
			{"name": "Faisal Ahmed", "gender": "male", "age": "adult", "role": "doctor", "shift": "A"},
			{"name": "Nasrin Ahmed", "gender": "female", "age": "adult", "role": "palace_servant", "shift": "A"}
		]},
		{"address": "Kingswell, Oak Street 16, House K-16", "members": [
			{"name": "Kamrul Islam", "gender": "male", "age": "adult", "role": "doctor", "shift": "B"},
			{"name": "Rubina Islam", "gender": "female", "age": "adult", "role": "palace_servant", "shift": "B"}
		]},
		{"address": "Kingswell, Oak Street 17, House K-17", "members": [
			{"name": "Saiful Haque", "gender": "male", "age": "adult", "role": "banker", "shift": ""},
			{"name": "Shahana Haque", "gender": "female", "age": "adult", "role": "housewife", "shift": ""},
			{"name": "Emon Haque", "gender": "male", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 18, House K-18", "members": [
			{"name": "Mizanur Rahman", "gender": "male", "age": "adult", "role": "banker", "shift": ""},
			{"name": "Tahmina Rahman", "gender": "female", "age": "adult", "role": "housewife", "shift": ""},
			{"name": "Tuhin Rahman", "gender": "male", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 19, House K-19", "members": [
			{"name": "Jahangir Alam", "gender": "male", "age": "adult", "role": "banker", "shift": ""},
			{"name": "Shapla Alam", "gender": "female", "age": "adult", "role": "housewife", "shift": ""},
			{"name": "Mahi Alam", "gender": "female", "age": "child", "role": "student", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 20, House K-20", "members": [
			{"name": "Rezaul Karim", "gender": "male", "age": "adult", "role": "petrol_worker", "shift": ""},
			{"name": "Roksana Karim", "gender": "female", "age": "adult", "role": "housewife", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 21, House K-21", "members": [
			{"name": "Badrul Alam", "gender": "male", "age": "adult", "role": "supermarket_worker", "shift": ""},
			{"name": "Nasima Alam", "gender": "female", "age": "adult", "role": "housewife", "shift": ""}
		]},
		{"address": "Kingswell, Oak Street 22, House K-22", "members": [
			{"name": "Monir Hossain", "gender": "male", "age": "adult", "role": "driver", "shift": "A"},
			{"name": "Amena Hossain", "gender": "female", "age": "adult", "role": "housewife", "shift": ""}
		]}
	]

	if houses.size() != 22:
		push_error("Kingswell population setup expected 22 houses, found %d." % houses.size())
		return

	households.clear()
	villagers.clear()
	var vendor_positions: Array = []
	for stall_i in range(10):
		var row_i = int(stall_i / 5)
		var col_i = stall_i % 5
		vendor_positions.append(Vector2(1088 + col_i * 112, 828 + row_i * 112))
	var doctor_positions = [Vector2(1540, 365), Vector2(1650, 365), Vector2(1525, 390), Vector2(1645, 390)]
	var banker_positions = [Vector2(1020, 410), Vector2(1020, 615), Vector2(1475, 780), Vector2(2030, 820), Vector2(1625, 1440), Vector2(970, 615)]
	var cattle_positions = [Vector2(220, 1180), Vector2(420, 1260), Vector2(600, 1160), Vector2(330, 1380)]
	var driver_positions = [Vector2(1360, 480), Vector2(1450, 480), Vector2(1540, 480), Vector2(1630, 480)]
	var teacher_positions = [Vector2(1380, 1470), Vector2(1440, 1470), Vector2(1500, 1470)]
	var palace_positions = [Vector2(490, 205), Vector2(520, 205), Vector2(550, 205), Vector2(580, 205)]
	var cow_i = 0
	var vendor_i = 0
	var doctor_i = 0
	var banker_i = 0
	var driver_i = 0
	var teacher_i = 0
	var attendant_i = 0
	var servant_i = 0

	for h_idx in range(household_specs.size()):
		var spec: Dictionary = household_specs[h_idx]
		var home: Vector2 = houses[h_idx] + Vector2(45, 76)
		var member_names: Array = []
		var child_count = 0
		var household_roles: Array = []
		for m_idx in range(spec["members"].size()):
			var member: Dictionary = spec["members"][m_idx]
			var role: String = str(member["role"])
			var work_pos: Vector2 = home
			match role:
				"cattle_worker":
					work_pos = cattle_positions[cow_i % cattle_positions.size()]
					cow_i += 1
				"vendor":
					work_pos = vendor_positions[vendor_i % vendor_positions.size()]
					vendor_i += 1
				"doctor":
					work_pos = doctor_positions[doctor_i % doctor_positions.size()]
					doctor_i += 1
				"banker":
					work_pos = banker_positions[banker_i % banker_positions.size()]
					banker_i += 1
				"driver":
					work_pos = driver_positions[driver_i % driver_positions.size()]
					driver_i += 1
				"petrol_worker":
					work_pos = Vector2(1880, 650)
				"supermarket_worker":
					work_pos = Vector2(1905, 345)
				"poultry_worker":
					work_pos = Vector2(560, 710)
				"rice_mill_manager":
					work_pos = Vector2(900, 1330)
				"rice_field_worker":
					work_pos = Vector2(250, 710) if member["name"] == "Nayeem Rana" else Vector2(420, 710)
				"vegetable_tomato_farmer", "driver_vegetable_tomato_farmer":
					work_pos = Vector2(210, 950)
					if role == "driver_vegetable_tomato_farmer":
						driver_i += 1
				"teacher":
					work_pos = teacher_positions[teacher_i % teacher_positions.size()]
					teacher_i += 1
				"royal_attendant":
					work_pos = palace_positions[attendant_i % palace_positions.size()]
					attendant_i += 1
				"palace_servant":
					work_pos = palace_positions[servant_i % palace_positions.size()]
					servant_i += 1
				_:
					work_pos = home

			var color: Color
			if str(member["age"]) == "child":
				color = Color("#3b73a8") if str(member["gender"]) == "male" else Color("#b84a62")
				child_count += 1
			elif str(member["gender"]) == "female":
				color = Color("#9b5b83")
			else:
				color = Color("#527b91")

			var spread = Vector2(float((m_idx % 3) - 1) * 11.0, float(m_idx / 3) * 9.0)
			var start_pos = home + spread
			var idx = villagers.size()
			villagers.append([
				start_pos, 30.0, color, float(idx) * 0.8,
				home.x, home.x + 16.0, 25.0 + float(idx % 4) * 2.0,
				"calm", 0.0, str(member["name"]),
				"brave" if idx % 7 == 0 else ("greedy" if idx % 5 == 0 else "cautious"),
				h_idx, 88.0 - float(idx % 3) * 3.0, float(idx % 9),
				(idx + 1) % 75, home, role, str(spec["address"]),
				str(member["gender"]), str(member["age"]), work_pos, str(member["shift"]),
				driver_positions[(driver_i - 1) % driver_positions.size()] if role == "driver_vegetable_tomato_farmer" else home
			])
			member_names.append(str(member["name"]))
			if not household_roles.has(role):
				household_roles.append(role)

		households.append({
			"number": h_idx + 1,
			"address": str(spec["address"]),
			"position": houses[h_idx],
			"family_size": spec["members"].size(),
			"members": member_names,
			"children": child_count,
			"food": 6 + (h_idx % 4),
			"morale": 85.0,
			"assigned_profession": ", ".join(household_roles),
			"knock_timer": 0.0,
			"buyer_active": false
		})

	# Ten named market vendors: five work the morning shift and five the evening shift.
	market_traders.clear()
	var vendor_names = ["Anwar Ali", "Selim Ahmed", "Harun Rashid", "Masud Rana", "Bashir Ahmed",
		"Habib Rahman", "Tarek Hossain", "Yusuf Khan", "Shafiq Islam", "Rashid Miah"]
	for i in range(vendor_names.size()):
		market_traders.append({
			"name": vendor_names[i],
			"position": vendor_positions[i % vendor_positions.size()],
			"color": Color("#6b4935") if i % 2 == 0 else Color("#3f596d"),
			"work_time": float(i) * 1.3,
			"mood": "calm",
			"shift": "A" if i < 5 else "B",
			"chatter_cooldown": float(i) * 2.5
		})

	# Named farm work records keep the existing supply-chain production simulation alive.
	# Rafiq works the vegetable and tomato plots simultaneously.
	farm_workers.clear()
	var farm_specs = [
		{"name": "Rafiq Karim", "section": "vegetable", "pos": Vector2(210, 950), "home_idx": 0},
		{"name": "Rafiq Karim", "section": "tomato", "pos": Vector2(560, 950), "home_idx": 0},
		{"name": "Arif Ali", "section": "poultry", "pos": Vector2(560, 710), "home_idx": 4},
		{"name": "Nayeem Rana", "section": "rice", "pos": Vector2(250, 710), "home_idx": 7},
		{"name": "Shahid Khan", "section": "rice", "pos": Vector2(420, 710), "home_idx": 8},
		{"name": "Abdul Karim", "section": "cow", "pos": cattle_positions[0], "home_idx": 0},
		{"name": "Jamal Uddin", "section": "cow", "pos": cattle_positions[1], "home_idx": 1},
		{"name": "Mahmud Hasan", "section": "cow", "pos": cattle_positions[2], "home_idx": 2},
		{"name": "Kamal Hossain", "section": "cow", "pos": cattle_positions[3], "home_idx": 3}
	]
	for farmer_i in range(farm_specs.size()):
		var fs: Dictionary = farm_specs[farmer_i]
		var f_home_idx: int = int(fs["home_idx"])
		var f_home: Vector2 = houses[f_home_idx] + Vector2(45, 76)
		farm_workers.append({
			"name": fs["name"], "section": fs["section"],
			"position": fs["pos"], "home": f_home, "work_position": fs["pos"],
			"work_time": float(farmer_i) * 0.7, "facing": 1.0,
			"state": "working", "routine_timer": 0.0, "produce_timer": 0.0,
			"carrying": 0, "loyalty": 88.0, "travel_route": [], "travel_index": 0
		})

	industry_workers.clear()
	industry_workers.append({
		"name": "Tanvir Rashid", "position": Vector2(900, 1330),
		"color": Color("#8b6842"), "work_time": 0.0,
		"role": "rice_mill_manager", "chatter_cooldown": 3.0
	})

	# Refresh household delivery destinations now that all 22 named homes exist.
	home_buyers.clear()
	for h_i in range(households.size()):
		var buyer_home: Vector2 = households[h_i]["position"] + Vector2(45, 76)
		home_buyers.append({
			"house_idx": h_i, "home_pos": buyer_home, "pos": buyer_home,
			"active": false, "timer": 0.0, "product": "vegetable"
		})

	# Match the existing economy's farm ownership fields to the actual resident farmers.
	farm_sections["vegetable"]["farmer_home_idx"] = 0
	farm_sections["tomato"]["farmer_home_idx"] = 0
	farm_sections["poultry"]["farmer_home_idx"] = 4
	farm_sections["rice"]["farmer_home_idx"] = 7
	farm_sections["cow"]["farmer_home_idx"] = 0
	households[0]["assigned_profession"] = "cattle_worker, vegetable_tomato_farmer, driver"
	households[4]["assigned_profession"] = "vendor, poultry_worker"
	households[7]["assigned_profession"] = "vendor, rice_field_worker"
	households[8]["assigned_profession"] = "vendor, rice_field_worker"


func update_villagers(delta: float):
	var clock_hour = int(floor(kingdom_minutes / 60.0)) % 24

	for villager in villagers:
		var pos: Vector2 = villager[0]
		var home_x: float = float(villager[4])
		var patrol_range: float = float(villager[1])
		var mood: String = villager[7]
		var personality: String = str(villager[10])
		var h_idx: int = int(villager[11])
		var distance_to_player = pos.distance_to(player_position)

		var notice_distance = 105.0 if player_is_running else 82.0
		if is_night_time():
			notice_distance *= 0.75
		if player_is_crouching:
			notice_distance = 48.0
		if entered_house_index >= 0 or entered_royal_residence:
			notice_distance = 0.0

		if mood != "fleeing" and distance_to_player <= notice_distance and not player_is_hidden:
			villager[7] = "fleeing"
			villager[8] = 4.5
			if personality == "brave":
				spawn_chatter(pos + Vector2(0, -26), "Guards! Over here!", Color("#ffd269"), 3.0)
			else:
				spawn_chatter(pos + Vector2(0, -26), "A shadow! Run!", Color("#ff9c78"), 3.0)
			register_rumor("Someone spotted near " + str(villager[9]) + "!", 0.7, true)
			alert_nearby_guards(pos)
			mood = "fleeing"

		if mood == "fleeing":
			villager[8] = maxf(0.0, float(villager[8]) - delta)
			var away = pos - player_position
			if away.length_squared() < 0.01:
				away = Vector2.RIGHT
			away = away.normalized()
			var flee_step = away * 76.0 * delta
			var next_pos = pos + flee_step
			if not is_blocked(next_pos):
				villager[0] = next_pos
			else:
				var side_step = Vector2(-away.y, away.x) * 65.0 * delta
				if not is_blocked(pos + side_step):
					villager[0] = pos + side_step
			if float(villager[8]) <= 0.0 and distance_to_player > 190.0:
				villager[7] = "calm"
				villager[5] = home_x - patrol_range * 0.55
			continue

		if mood == "chatting":
			villager[8] = maxf(0.0, float(villager[8]) - delta)
			if float(villager[8]) <= 0.0:
				villager[7] = "calm"
			continue

		if str(villager[19]) != "child" and str(villager[16]) == "housewife" and h_idx < households.size() and int(households[h_idx]["food"]) <= 2 and clock_hour >= 8 and clock_hour <= 17:
			var market_spot = Vector2(1290, 845)
			if pos.distance_to(market_spot) > 18.0:
				move_villager_toward(villager, market_spot, delta, float(villager[6]) * 1.15)
				continue
			elif market_bread > 0 and float(supply_nodes["market"]["sabotage_timer"]) <= 0.0:
				market_bread -= 1
				households[h_idx]["food"] = int(households[h_idx]["food"]) + 3
				kingdom_gold += 2
				spawn_chatter(pos + Vector2(0, -26), "Got bread for the family.", Color("#bfe6a8"), 3.0)
				continue

		var resident_role: String = str(villager[16])
		var resident_age: String = str(villager[19])
		if clock_hour >= 18 and clock_hour <= 21 and resident_age != "child" and (resident_role == "housewife" or resident_role == "retired"):
			var social_spot = Vector2(1200, 725)
			if pos.distance_to(social_spot) > 28.0:
				move_villager_toward(villager, social_spot, delta, float(villager[6]))
				continue

		var daily_spot = get_villager_daily_spot(villager, clock_hour)
		if daily_spot != Vector2.ZERO and pos.distance_to(daily_spot) > 22.0:
			move_villager_toward(villager, daily_spot, delta, float(villager[6]) * 0.95)
			continue

		var home_pos: Vector2 = villager[15]
		if absf(pos.y - home_pos.y) > 12.0:
			move_villager_toward(villager, home_pos, delta, float(villager[6]))
			continue

		var target_x: float = float(villager[5])
		var offset_x = target_x - pos.x
		if absf(offset_x) < 3.0:
			villager[5] = home_x + patrol_range * 0.55 if target_x < home_x else home_x - patrol_range * 0.55
		else:
			var step_x = signf(offset_x) * minf(absf(offset_x), float(villager[6]) * delta)
			var next_walk_pos = pos + Vector2(step_x, 0)
			if not is_blocked(next_walk_pos):
				villager[0] = next_walk_pos
			else:
				villager[5] = home_x - patrol_range * 0.55 if target_x > home_x else home_x + patrol_range * 0.55


func move_villager_toward(villager: Array, target: Vector2, delta: float, spd: float):
	var pos: Vector2 = villager[0]
	var offset = target - pos
	if offset.length() <= 3.0:
		return
	var step = offset.normalized() * minf(offset.length(), spd * delta)
	if not is_blocked(pos + Vector2(step.x, 0)):
		pos.x += step.x
	if not is_blocked(pos + Vector2(0, step.y)):
		pos.y += step.y
	villager[0] = pos


func alert_nearby_guards(witness_position: Vector2):
	for guard in guard_units:
		if guard["position"].distance_to(witness_position) <= 430.0:
			guard["last_known_position"] = player_position
			guard["suspicion"] = maxf(float(guard["suspicion"]), 70.0)
			if guard["state"] == "unaware":
				guard["state"] = "investigating"


# ------------------------------------------------------------------
# Guard awareness and investigation AI
# ------------------------------------------------------------------
func update_guard_ai(delta: float):
	player_detected = false

	for guard in guard_units:
		var state: String = guard["state"]
		var can_see_player = is_player_in_guard_vision(guard)
		if entered_house_index >= 0 or entered_royal_residence:
			can_see_player = false

		if can_see_player:
			guard["last_known_position"] = player_position
			var detection_rate = 43.0 if player_is_running else 34.0
			if is_night_time():
				detection_rate *= 0.82
			if player_is_crouching:
				detection_rate *= 0.65
			guard["suspicion"] = minf(100.0, float(guard["suspicion"]) + detection_rate * delta)

			if state == "searching" or state == "investigating" or state == "returning":
				guard["state"] = "alert"
			elif float(guard["suspicion"]) >= 100.0:
				guard["state"] = "alert"
			elif float(guard["suspicion"]) > 0.0:
				guard["state"] = "suspicious"

		state = guard["state"]
		if state == "alert":
			if can_see_player:
				move_guard_toward(guard, player_position, delta, float(guard["speed"]) * 1.35)
			else:
				guard["state"] = "searching"
				guard["search_timer"] = 6.0
				guard["search_angle"] = guard["facing"].angle()
				state = "searching"
			player_detected = true

		elif state == "suspicious":
			if not can_see_player:
				guard["state"] = "investigating"
				state = "investigating"

		if state == "investigating":
			var last_pos: Vector2 = guard["last_known_position"]
			if guard["position"].distance_to(last_pos) > 12.0:
				move_guard_toward(guard, last_pos, delta, float(guard["speed"]) * 1.2)
			else:
				guard["state"] = "searching"
				guard["search_timer"] = 5.0
				guard["search_angle"] = guard["facing"].angle()
			state = guard["state"]

		if state == "searching":
			guard["search_timer"] = float(guard["search_timer"]) - delta
			guard["search_angle"] = float(guard["search_angle"]) + delta * 2.0
			guard["facing"] = Vector2(cos(float(guard["search_angle"])), sin(float(guard["search_angle"])))
			guard["anim"] = float(guard["anim"]) + delta * 5.0

			if can_see_player:
				guard["state"] = "alert"
				guard["last_known_position"] = player_position
			elif float(guard["search_timer"]) <= 0.0:
				guard["state"] = "returning"
				guard["suspicion"] = 0.0

		if guard["state"] == "returning":
			var route: Array = guard["route"]
			if route.size() > 0:
				var wp: Vector2 = route[int(guard["target"]) % route.size()]
				if guard["position"].distance_to(wp) <= 10.0:
					guard["state"] = "unaware"
				else:
					move_guard_toward(guard, wp, delta, float(guard["speed"]))
			else:
				guard["state"] = "unaware"

		if guard["state"] == "alert":
			player_detected = true

		if guard["state"] == "unaware":
			update_one_guard_patrol(guard, delta)


func move_guard_toward(guard: Dictionary, target: Vector2, delta: float, move_speed: float):
	var pos: Vector2 = guard["position"]
	var offset = target - pos
	if offset.length() <= 5.0:
		return

	var desired_dir = offset.normalized()
	guard["facing"] = desired_dir
	var travel = minf(offset.length(), move_speed * delta)
	var next_pos = step_around_obstacles(pos, desired_dir, travel, guard)

	guard["position"] = next_pos
	guard["anim"] = float(guard["anim"]) + delta * 10.0


func update_one_guard_patrol(guard: Dictionary, delta: float):
	var route: Array = guard["route"]
	if route.size() < 2:
		return

	var target: Vector2 = route[int(guard["target"])]
	var pos: Vector2 = guard["position"]
	var offset = target - pos
	if offset.length() < 8.0:
		guard["target"] = (int(guard["target"]) + 1) % route.size()
		target = route[int(guard["target"])]
		offset = target - pos

	if offset.length_squared() > 0.01:
		var desired_dir = offset.normalized()
		guard["facing"] = desired_dir
		var travel = minf(offset.length(), float(guard["speed"]) * delta)
		var next_pos = step_around_obstacles(pos, desired_dir, travel, guard)

		if next_pos.distance_to(pos) < 0.05:
			guard["stuck_timer"] = float(guard.get("stuck_timer", 0.0)) + delta
			if float(guard["stuck_timer"]) >= 0.75:
				guard["stuck_timer"] = 0.0
				guard["target"] = (int(guard["target"]) + 1) % route.size()
			return

		guard["stuck_timer"] = 0.0
		guard["position"] = next_pos
		guard["anim"] = float(guard["anim"]) + delta * 9.0


func is_player_in_guard_vision(guard: Dictionary) -> bool:
	var origin: Vector2 = guard["position"]
	var facing: Vector2 = guard["facing"]
	var to_player = player_position - origin
	var distance = to_player.length()
	var effective_range = guard_vision_range * (0.78 if is_night_time() else 1.0)
	if distance > effective_range or distance < 0.001:
		return false
	if absf(facing.angle_to(to_player / distance)) > guard_vision_half_angle:
		return false

	var blocked = is_vision_ray_blocked(origin, player_position)
	if player_is_hidden and blocked:
		return distance <= 72.0
	return not blocked


func is_player_near_cover() -> bool:
	for r in colliders:
		var closest = Vector2(
			clampf(player_position.x, r.position.x, r.position.x + r.size.x),
			clampf(player_position.y, r.position.y, r.position.y + r.size.y)
		)
		if player_position.distance_to(closest) <= 42.0:
			return true
	for c in circle_colliders:
		if player_position.distance_to(Vector2(c.x, c.y)) <= c.z + 42.0:
			return true
	for e in ellipse_colliders:
		var closest = Vector2(
			clampf(player_position.x, e.position.x - e.size.x, e.position.x + e.size.x),
			clampf(player_position.y, e.position.y - e.size.y, e.position.y + e.size.y)
		)
		if player_position.distance_to(closest) <= 42.0:
			return true
	for tree in scenery_trees:
		if player_position.distance_to(tree) <= 58.0:
			return true
	return false


func is_vision_ray_blocked(origin: Vector2, destination: Vector2) -> bool:
	var ray = destination - origin
	var steps = maxi(2, int(ray.length() / 9.0))
	for i in range(1, steps):
		if is_vision_point_blocked(origin + ray * (float(i) / float(steps))):
			return true
	return false


func is_vision_point_blocked(p: Vector2) -> bool:
	for r in colliders:
		if r.has_point(p):
			return true
	for c in circle_colliders:
		if p.distance_squared_to(Vector2(c.x, c.y)) < c.z * c.z:
			return true
	for e in ellipse_colliders:
		var dx = (p.x - e.position.x) / maxf(e.size.x, 1.0)
		var dy = (p.y - e.position.y) / maxf(e.size.y, 1.0)
		if dx * dx + dy * dy < 1.0:
			return true
	for tree in scenery_trees:
		if p.distance_squared_to(tree + Vector2(0, -2)) < 24.0 * 24.0:
			return true
	return false


func draw_guard_vision(origin: Vector2, facing: Vector2, vision_range: float, half_angle: float, state: String = "unaware"):
	var effective_range = vision_range * (0.78 if is_night_time() else 1.0)
	var points = PackedVector2Array([origin])
	var segments = 24
	var start_angle = facing.angle() - half_angle
	for i in range(segments + 1):
		var angle = start_angle + (half_angle * 2.0) * float(i) / float(segments)
		var ray_dir = Vector2(cos(angle), sin(angle))
		var end_point = origin + ray_dir * effective_range
		var ray = end_point - origin
		var steps = int(effective_range / 16.0)
		for j in range(1, steps + 1):
			var sample = origin + ray * (float(j) / float(steps))
			if is_vision_point_blocked(sample):
				end_point = sample
				break
		points.append(end_point)
	points.append(origin)

	var fill_color = Color(0.92, 0.12, 0.10, 0.13)
	var line_color = Color(1.0, 0.30, 0.20, 0.34)
	if state == "suspicious" or state == "investigating":
		fill_color = Color(1.0, 0.72, 0.12, 0.18)
		line_color = Color(1.0, 0.82, 0.25, 0.55)
	elif state == "alert":
		fill_color = Color(1.0, 0.05, 0.03, 0.25)
		line_color = Color(1.0, 0.12, 0.08, 0.75)
	elif state == "searching":
		fill_color = Color(0.95, 0.55, 0.12, 0.16)
		line_color = Color(1.0, 0.72, 0.22, 0.48)

	draw_colored_polygon(points, fill_color)
	draw_polyline(points, line_color, 1.4, true)


func draw_guard_status(pos: Vector2, state: String, suspicion: float):
	if state == "unaware":
		return

	var marker_pos = pos + Vector2(0, -39)
	if state == "suspicious":
		var bar = Rect2(marker_pos + Vector2(-13, 0), Vector2(26, 5))
		draw_rect(bar, Color(0.08, 0.08, 0.08, 0.85))
		draw_rect(Rect2(bar.position, Vector2(26.0 * clampf(suspicion / 100.0, 0.0, 1.0), 5)), Color("#f3c64e"))
		draw_rect(bar, Color("#f5e4b2"), false, 1.0)
	elif state == "investigating" or state == "searching":
		draw_circle(marker_pos + Vector2(0, 2), 9, Color("#e7a92e"))
		draw_string(ThemeDB.fallback_font, marker_pos + Vector2(-3.5, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#241b0d"))
	elif state == "alert":
		draw_circle(marker_pos + Vector2(0, 2), 10, Color("#d9342e"))
		draw_string(ThemeDB.fallback_font, marker_pos + Vector2(-3.5, 7), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)


func draw_guard(pos: Vector2, facing: Vector2, anim_time: float):
	var side = Vector2(-facing.y, facing.x)
	var stride = sin(anim_time)
	var bob = absf(sin(anim_time * 2.0)) * 1.8
	var body = pos + Vector2(0, -bob)
	draw_oval(pos + Vector2(2, 15), Vector2(17, 6), Color(0, 0, 0, 0.34))
	draw_line(body + side * (-4.0) + facing * 2.0, body + side * (-5.0) + facing * (9.0 + stride * 3.0), Color("#302a2b"), 4.2)
	draw_line(body + side * 4.0 + facing * 2.0, body + side * 5.0 + facing * (9.0 - stride * 3.0), Color("#302a2b"), 4.2)
	draw_colored_polygon(PackedVector2Array([body + side * -9.0, body + facing * -7.0 + side * -8.0, body + facing * 11.0 + side * -6.0, body + facing * 15.0, body + facing * 11.0 + side * 7.0, body + facing * -7.0 + side * 8.0]), Color("#682329"))
	draw_oval(body, Vector2(9, 11), Color("#9b3035"))
	draw_oval(body + facing * -1.5, Vector2(7, 8), Color("#9ca5aa"))
	draw_line(body + side * -7.0 + facing * -4.0, body + side * 7.0 + facing * -4.0, Color("#e0bd68"), 2.0)
	draw_circle(body + facing * -10.0, 7.2, Color("#c6c3b9"))
	draw_arc(body + facing * -10.0, 7.5, PI, TAU, 18, Color("#565d65"), 3.0, true)
	draw_line(body + facing * -16.0, body + facing * -19.0 + side * 2.0, Color("#d9b45e"), 2.0)
	var shield = body + side * 10.0 + facing * 1.0
	draw_colored_polygon(PackedVector2Array([shield + side * -5.0, shield + facing * -7.0, shield + side * 5.0, shield + facing * 10.0, shield + side * 0.0 + facing * 14.0]), Color("#6d2730"))
	draw_colored_polygon(PackedVector2Array([shield + side * -3.0, shield + facing * -5.0, shield + side * 3.0, shield + facing * 9.0, shield + facing * 11.0]), Color("#d4ad55"))
	draw_circle(shield + facing * 3.0, 2.2, Color("#f2df9a"))
	var spear_start = body - side * 10.0 + facing * -4.0
	var spear_end = spear_start + facing * 34.0
	draw_line(spear_start, spear_end, Color("#54371f"), 2.8)
	draw_colored_polygon(PackedVector2Array([spear_end, spear_end + facing * 9.0 + side * 2.5, spear_end + facing * 9.0 - side * 2.5]), Color("#d6dce0"))


func draw_king(pos: Vector2, facing: Vector2, anim_time: float):
	var side = Vector2(-facing.y, facing.x)
	var stride = sin(anim_time) if not king_is_seated else 0.0
	var bob = (absf(sin(anim_time * 2.0)) * 1.5) if not king_is_seated else (sin(anim_time * 1.5) * 0.6)
	var body = pos + Vector2(0, -bob)

	draw_oval(pos + Vector2(2, 14), Vector2(19, 6.5), Color(0, 0, 0, 0.34))
	draw_colored_polygon(PackedVector2Array([
		body + side * -12.0,
		body + facing * -8.0 + side * -10.0,
		body + facing * 14.0 + side * -11.0,
		body + facing * 18.0,
		body + facing * 14.0 + side * 11.0,
		body + facing * -8.0 + side * 10.0
	]), Color("#5e1c6b"))
	draw_line(body + side * -9.0, body + facing * 13.0 + side * -9.0, Color("#f2c85b"), 2.2)
	draw_line(body + side * 9.0, body + facing * 13.0 + side * 9.0, Color("#f2c85b"), 2.2)
	draw_line(body + side * -8.0 + facing * 2.0, body + side * 8.0 + facing * 2.0, Color("#f5cf64"), 2.2)

	draw_line(body + side * -4.5 + facing * 2.0, body + side * -5.0 + facing * (9.5 + stride * 2.0), Color("#2d2228"), 4.2)
	draw_line(body + side * 4.5 + facing * 2.0, body + side * 5.0 + facing * (9.5 - stride * 2.0), Color("#2d2228"), 4.2)

	var scepter_base = body + side * 11.0 + facing * 4.0
	var scepter_top = scepter_base + Vector2(0, -18.0)
	draw_line(scepter_base, scepter_top, Color("#ecc358"), 2.4)
	draw_circle(scepter_top, 3.2, Color("#d93246"))

	draw_oval(body + facing * -10.0, Vector2(7.2, 7.5), Color("#e3b086"))
	draw_oval(body + facing * -7.5, Vector2(5.5, 4.0), Color("#6e4b35"))
	var crown_base = body + facing * -16.0
	draw_rect(Rect2(crown_base + Vector2(-8, -3), Vector2(16, 5)), Color("#e0b243"))
	draw_colored_polygon(PackedVector2Array([
		crown_base + Vector2(-8, -3),
		crown_base + Vector2(-6, -11),
		crown_base + Vector2(-2, -5),
		crown_base + Vector2(0, -13),
		crown_base + Vector2(2, -5),
		crown_base + Vector2(6, -11),
		crown_base + Vector2(8, -3)
	]), Color("#f7d063"))
	draw_circle(crown_base + Vector2(0, -5), 2.2, Color("#c72638"))
	draw_circle(crown_base + Vector2(-5, -4), 1.5, Color("#2c78c9"))
	draw_circle(crown_base + Vector2(5, -4), 1.5, Color("#2c78c9"))
	draw_string(ThemeDB.fallback_font, crown_base + Vector2(-12, -16), "KING", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#ffe58f"))


# ------------------------------------------------------------------
# Assassin animation
# ------------------------------------------------------------------
func draw_assassin(pos: Vector2, facing: Vector2, moving: bool, running: bool, anim_time: float):
	var stride = sin(anim_time) if moving else 0.0
	var bob = absf(sin(anim_time * 2.0)) * (3.0 if running else 1.8) if moving else sin(anim_time * 1.5) * 0.7
	var cloak_sway = sin(anim_time) * (3.0 if moving else 1.0)
	var face_front = facing.y > 0.45
	var face_back = facing.y < -0.45
	var face_side = absf(facing.x) >= absf(facing.y)
	var side_sign = 1.0 if facing.x >= 0.0 else -1.0

	draw_oval(pos + Vector2(2, 15), Vector2(18, 6), Color(0, 0, 0, 0.36))

	var leg_swing = stride * (5.0 if running else 3.5)
	var left_foot = Vector2(-5.0 - leg_swing, 9.0 + bob)
	var right_foot = Vector2(5.0 + leg_swing, 9.0 + bob)
	if face_side:
		left_foot.x *= side_sign
		right_foot.x *= side_sign
	draw_line(pos + Vector2(-4, 3 - bob), pos + left_foot, Color("#17191f"), 4.0)
	draw_line(pos + Vector2(4, 3 - bob), pos + right_foot, Color("#17191f"), 4.0)
	draw_oval(pos + left_foot, Vector2(4.5, 2.5), Color("#17191f"))
	draw_oval(pos + right_foot, Vector2(4.5, 2.5), Color("#17191f"))

	var cloak_center = pos + Vector2(0, bob) + Vector2(-facing.x * 3.0, -facing.y * 2.0)
	draw_colored_polygon(PackedVector2Array([
		cloak_center + Vector2(-10, -7),
		cloak_center + Vector2(10, -7),
		cloak_center + Vector2(13 + cloak_sway, 7),
		cloak_center + Vector2(7, 13),
		cloak_center + Vector2(-8, 12),
		cloak_center + Vector2(-13 - cloak_sway, 6)
	]), Color("#20232b"))
	draw_polyline(PackedVector2Array([
		cloak_center + Vector2(-10, -5),
		cloak_center + Vector2(-8, 8),
		cloak_center + Vector2(0, 12),
		cloak_center + Vector2(8, 8),
		cloak_center + Vector2(10, -5)
	]), Color("#414554"), 1.4, true)

	var arm_swing = stride * (4.5 if running else 3.0)
	var arm_y = -1.0 + bob
	var left_arm_end = pos + Vector2(-12 - arm_swing, arm_y + 5)
	var right_arm_end = pos + Vector2(12 + arm_swing, arm_y + 5)
	if face_side:
		left_arm_end = pos + Vector2(-side_sign * 10, arm_y + 4 - arm_swing)
		right_arm_end = pos + Vector2(side_sign * 11, arm_y + 4 + arm_swing)
	draw_line(pos + Vector2(-8, -3 + bob), left_arm_end, Color("#171a22"), 4.0)
	draw_line(pos + Vector2(8, -3 + bob), right_arm_end, Color("#171a22"), 4.0)
	draw_circle(left_arm_end, 2.5, Color("#b98c6b"))
	draw_circle(right_arm_end, 2.5, Color("#b98c6b"))

	draw_oval(pos + Vector2(0, bob - 1), Vector2(10, 12), Color("#252936"))
	draw_oval(pos + Vector2(-2, bob - 3), Vector2(6, 8), Color("#343b4d"))
	draw_line(pos + Vector2(-6, bob + 2), pos + Vector2(6, bob + 2), Color("#8a2222"), 2.5)
	draw_circle(pos + Vector2(0, bob + 2), 2.0, Color("#c49a55"))

	var head_pos = pos + Vector2(0, -11 + bob)
	draw_circle(head_pos, 8.5, Color("#11141b"))
	draw_circle(head_pos + Vector2(-1.5, -1.5), 5.8, Color("#292e3b"))
	if face_front:
		draw_oval(head_pos + Vector2(0, 2), Vector2(5.2, 3.0), Color("#07080b"))
		draw_circle(head_pos + Vector2(-2.2, 1.7), 1.0, Color("#e8e2c8"))
		draw_circle(head_pos + Vector2(2.2, 1.7), 1.0, Color("#e8e2c8"))
	elif face_side:
		draw_oval(head_pos + Vector2(side_sign * 4.0, 1.5), Vector2(2.2, 3.0), Color("#07080b"))
		draw_circle(head_pos + Vector2(side_sign * 4.0, 1.0), 0.9, Color("#e8e2c8"))
	elif not face_back:
		draw_oval(head_pos + Vector2(0, 2), Vector2(4.0, 2.0), Color("#07080b"))

	var blade_start = pos + Vector2(9.0 * side_sign, 1.0 + bob)
	var blade_end = blade_start + (Vector2(9, -5) if face_side else Vector2(7, -7))
	draw_line(blade_start, blade_end, Color("#c9d2dc"), 2.0)
	draw_line(blade_start + Vector2(0, 2), blade_end + Vector2(0, 2), Color("#59616c"), 1.0)


# ------------------------------------------------------------------
# Small helpers
# ------------------------------------------------------------------
func draw_oval(center: Vector2, radii: Vector2, color: Color, segments: int = 28):
	var pts = PackedVector2Array()
	for i in segments:
		var a = TAU * float(i) / float(segments)
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	draw_colored_polygon(pts, color)


func draw_oval_outline(center: Vector2, radii: Vector2, color: Color, width: float, segments: int = 32):
	var pts = PackedVector2Array()
	for i in range(segments + 1):
		var a = TAU * float(i) / float(segments)
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	draw_polyline(pts, color, width, true)


func draw_dirt_path(pts: PackedVector2Array, width: float):
	var bounds = Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		bounds = bounds.expand(p)
	if not vis(bounds.grow(width)):
		return
	draw_polyline(pts, Color("#5c4a33"), width + 6.0, true)
	draw_polyline(pts, Color("#8a7350"), width, true)
	draw_polyline(pts, Color(1, 1, 1, 0.05), width * 0.4, true)


func draw_sign(pos: Vector2, size: Vector2, text: String, bg: Color, fg: Color, font_size: int = 14):
	draw_rect(Rect2(pos, size), bg)
	draw_rect(Rect2(pos, size), Color(0, 0, 0, 0.55), false, 2.0)
	draw_string(ThemeDB.fallback_font, pos + Vector2(0, size.y * 0.5 + font_size * 0.35), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, fg)


func draw_glass(r: Rect2):
	draw_rect(r, Color("#9cc8e6"))
	draw_colored_polygon(
		PackedVector2Array([r.position, r.position + Vector2(r.size.x * 0.5, 0), r.position + Vector2(0, r.size.y * 0.6)]),
		Color(1, 1, 1, 0.25)
	)
	draw_rect(r, Color("#3b4a55"), false, 1.5)


func draw_box(r: Rect2, wall: Color):
	var p = r.position
	draw_colored_polygon(
		PackedVector2Array([
			p + Vector2(0, r.size.y),
			p + Vector2(r.size.x, r.size.y),
			p + Vector2(r.size.x + 40, r.size.y + 30),
			p + Vector2(40, r.size.y + 30)
		]),
		Color(0, 0, 0, 0.25)
	)
	draw_rect(r, wall)
	draw_rect(Rect2(p.x + r.size.x - 14, p.y, 14, r.size.y), Color(0, 0, 0, 0.10))
	draw_rect(Rect2(p.x, p.y + r.size.y - 8, r.size.x, 8), Color("#6f6a62"))


func draw_tree(pos: Vector2, s: float, dark: bool):
	var t = Time.get_ticks_msec() / 1000.0
	var sway = sin(t * 0.9 + pos.x * 0.03) * 1.5 * s
	draw_oval(pos + Vector2(12 * s, 18 * s), Vector2(30 * s, 14 * s), Color(0, 0, 0, 0.25))
	draw_rect(Rect2(pos + Vector2(-5 * s, 8 * s), Vector2(10 * s, 24 * s)), Color("#4a3322"))
	draw_rect(Rect2(pos + Vector2(1 * s, 8 * s), Vector2(4 * s, 24 * s)), Color(0, 0, 0, 0.2))
	var c1 = Color("#1d3a22") if dark else Color("#294e2c")
	var c2 = Color("#2a5229") if dark else Color("#416d36")
	var c3 = Color("#3b6a35") if dark else Color("#5d8f45")
	draw_circle(pos + Vector2(-12 * s + sway, 4 * s), 17 * s, c1)
	draw_circle(pos + Vector2(12 * s + sway, 5 * s), 17 * s, c1)
	draw_circle(pos + Vector2(sway, -2 * s), 25 * s, c1)
	draw_circle(pos + Vector2(-3 * s + sway, -5 * s), 17 * s, c2)
	draw_circle(pos + Vector2(8 * s + sway, 0), 11 * s, c2)
	draw_circle(pos + Vector2(-8 * s + sway, -11 * s), 9 * s, c3)
	draw_circle(pos + Vector2(2 * s + sway, -14 * s), 5 * s, Color(1, 1, 0.8, 0.12))


func draw_bush(pos: Vector2):
	draw_oval(pos + Vector2(3, 8), Vector2(14, 5), Color(0, 0, 0, 0.22))
	draw_circle(pos + Vector2(-6, 2), 8, Color("#2f5a2c"))
	draw_circle(pos + Vector2(6, 2), 8, Color("#2f5a2c"))
	draw_circle(pos + Vector2(0, -3), 9, Color("#3e7236"))
	draw_circle(pos + Vector2(-3, -5), 4, Color("#5a9446"))


func draw_rock(pos: Vector2):
	draw_oval(pos + Vector2(3, 7), Vector2(15, 5), Color(0, 0, 0, 0.25))
	draw_oval(pos, Vector2(13, 9), Color("#6d6a66"))
	draw_oval(pos + Vector2(-3, -3), Vector2(8, 5), Color("#8d8a84"))
	draw_oval(pos + Vector2(-4, -4), Vector2(3, 2), Color(1, 1, 1, 0.2))


func draw_crate(pos: Vector2):
	draw_rect(Rect2(pos + Vector2(2, 3), Vector2(22, 22)), Color(0, 0, 0, 0.25))
	draw_rect(Rect2(pos, Vector2(22, 22)), Color("#8a6a40"))
	draw_rect(Rect2(pos, Vector2(22, 22)), Color("#4f3a22"), false, 2.0)
	draw_line(pos, pos + Vector2(22, 22), Color("#4f3a22"), 2.0)
	draw_line(pos + Vector2(22, 0), pos + Vector2(0, 22), Color("#4f3a22"), 2.0)


func draw_barrel(pos: Vector2):
	draw_oval(pos + Vector2(2, 12), Vector2(11, 4), Color(0, 0, 0, 0.25))
	draw_rect(Rect2(pos + Vector2(-9, -10), Vector2(18, 22)), Color("#7a5230"))
	draw_oval(pos + Vector2(0, -10), Vector2(9, 4), Color("#9a7242"))
	draw_oval(pos + Vector2(0, 12), Vector2(9, 3), Color("#5a3a20"))
	draw_line(pos + Vector2(-9, -3), pos + Vector2(9, -3), Color("#3a3a3e"), 2.0)
	draw_line(pos + Vector2(-9, 5), pos + Vector2(9, 5), Color("#3a3a3e"), 2.0)


func draw_well(pos: Vector2):
	draw_oval(pos + Vector2(4, 12), Vector2(18, 7), Color(0, 0, 0, 0.25))
	draw_circle(pos, 14, Color("#6a655d"))
	draw_circle(pos, 10, Color("#1c3a44"))
	draw_circle(pos + Vector2(-3, -3), 3, Color(1, 1, 1, 0.2))
	draw_line(pos + Vector2(-13, 0), pos + Vector2(-13, -22), Color("#4a3322"), 3.0)
	draw_line(pos + Vector2(13, 0), pos + Vector2(13, -22), Color("#4a3322"), 3.0)
	draw_colored_polygon(PackedVector2Array([pos + Vector2(-18, -22), pos + Vector2(0, -34), pos + Vector2(18, -22)]), Color("#7a4a38"))


func draw_lantern(pos: Vector2, t: float):
	var f = 0.8 + 0.2 * sin(t * 9.0 + pos.x)
	draw_oval(pos + Vector2(2, 6), Vector2(6, 3), Color(0, 0, 0, 0.3))
	draw_line(pos, pos + Vector2(0, -30), Color("#2a2622"), 3.0)
	draw_line(pos + Vector2(0, -30), pos + Vector2(8, -30), Color("#2a2622"), 2.0)
	draw_circle(pos + Vector2(8, -22), 30, Color(1, 0.75, 0.35, 0.05 * f))
	draw_circle(pos + Vector2(8, -22), 18, Color(1, 0.75, 0.35, 0.08 * f))
	draw_rect(Rect2(pos + Vector2(4, -28), Vector2(8, 10)), Color("#f3c46a"))
	draw_rect(Rect2(pos + Vector2(4, -28), Vector2(8, 10)), Color("#2a2622"), false, 1.5)


func draw_torch(pos: Vector2, t: float):
	var f = 0.75 + 0.25 * sin(t * 13.0 + pos.x)
	draw_circle(pos + Vector2(0, -8), 30, Color(1, 0.6, 0.2, 0.05 * f))
	draw_circle(pos + Vector2(0, -8), 18, Color(1, 0.6, 0.2, 0.09 * f))
	draw_line(pos, pos + Vector2(0, -8), Color("#3a2a1a"), 3.0)
	draw_colored_polygon(
		PackedVector2Array([
			pos + Vector2(-4, -8),
			pos + Vector2(0, -8 - 12 * f),
			pos + Vector2(4, -8)
		]),
		Color("#ff8a2a")
	)
	draw_colored_polygon(
		PackedVector2Array([
			pos + Vector2(-2, -8),
			pos + Vector2(0, -8 - 7 * f),
			pos + Vector2(2, -8)
		]),
		Color("#ffe27a")
	)


func draw_campfire(pos: Vector2, t: float):
	if not view_rect.has_point(pos):
		return
	var f = 0.75 + 0.25 * sin(t * 11.0)
	draw_circle(pos, 70, Color(1, 0.55, 0.2, 0.05 * f))
	draw_circle(pos, 45, Color(1, 0.55, 0.2, 0.08 * f))
	draw_oval(pos + Vector2(0, 4), Vector2(22, 10), Color(0, 0, 0, 0.3))
	for i in 9:
		var a = TAU * float(i) / 9.0
		draw_circle(pos + Vector2(cos(a) * 16, sin(a) * 8), 4, Color("#77736d"))
	draw_line(pos + Vector2(-12, 3), pos + Vector2(12, -3), Color("#4a3220"), 4.0)
	draw_line(pos + Vector2(-12, -3), pos + Vector2(12, 3), Color("#3a2618"), 4.0)
	draw_colored_polygon(
		PackedVector2Array([pos + Vector2(-9, 0), pos + Vector2(-2, -22 * f), pos + Vector2(0, -8), pos + Vector2(5, -26 * f), pos + Vector2(10, 0)]),
		Color("#ff7a20")
	)
	draw_colored_polygon(
		PackedVector2Array([pos + Vector2(-5, 0), pos + Vector2(0, -14 * f), pos + Vector2(6, 0)]),
		Color("#ffe07a")
	)
	for i in 4:
		var p = fmod(t * 0.8 + float(i) * 0.25, 1.0)
		draw_circle(pos + Vector2(sin(t * 3.0 + i) * 7, -14 - p * 42), 1.5, Color(1, 0.6, 0.2, 1.0 - p))


func draw_pond(center: Vector2, t: float):
	draw_oval(center + Vector2(3, 4), Vector2(126, 74), Color(0, 0, 0, 0.18))
	draw_oval(center, Vector2(122, 72), Color("#6b5a3d"))
	draw_oval(center, Vector2(112, 63), Color("#2f6b78"))
	draw_oval(center + Vector2(-6, -4), Vector2(95, 50), Color("#3f8795"))
	draw_oval(center + Vector2(-22, -14), Vector2(58, 22), Color(0.6, 0.85, 0.9, 0.25))
	for i in 3:
		var p = fmod(t * 0.35 + float(i) / 3.0, 1.0)
		draw_arc(center + Vector2(35, 12), 6 + p * 34, 0, TAU, 32, Color(1, 1, 1, 0.3 * (1.0 - p)), 1.5, true)
	for lp in [Vector2(-40, 10), Vector2(-20, 24), Vector2(10, -20), Vector2(-60, -12)]:
		var bob = sin(t * 1.2 + lp.x) * 0.8
		draw_circle(center + lp + Vector2(0, bob), 7, Color("#3d7a3a"))
		draw_circle(center + lp + Vector2(-1, bob - 1), 4, Color("#52994a"))
	draw_circle(center + Vector2(-20, 23), 2.5, Color("#f1a4c0"))
	for i in 7:
		var rp = center + Vector2(-100 + i * 6, 40 + abs(i - 3) * 2)
		var sw = sin(t * 1.5 + i) * 2.0
		draw_line(rp, rp + Vector2(sw, -22), Color("#5e7a3a"), 1.5)
		draw_line(rp + Vector2(3, 0), rp + Vector2(3 + sw, -16), Color("#4a6630"), 1.5)
		draw_circle(rp + Vector2(sw, -22), 2.0, Color("#6b4a2a"))


func draw_farmer(pos: Vector2, work_time: float, facing: float):
	var bend = maxf(0.0, sin(work_time * 1.8))
	var bob = bend * 1.8
	var skin = Color("#d5a77f")
	var shirt = Color("#6c8050")
	var trousers = Color("#554538")
	var hat = Color("#b58a45")
	var hand = pos + Vector2(5.0 * facing, -2.0 - bob)
	var hoe_tip = pos + Vector2(15.0 * facing, 7.0 + bend * 5.0)
	draw_oval(pos + Vector2(0, 11), Vector2(9, 3.5), Color(0, 0, 0, 0.32))
	draw_line(pos + Vector2(-3, 3), pos + Vector2(-4, 10), trousers, 3.0)
	draw_line(pos + Vector2(3, 3), pos + Vector2(4, 10), trousers, 3.0)
	draw_oval(pos + Vector2(-4, 10), Vector2(3.5, 2), Color("#30271f"))
	draw_oval(pos + Vector2(4, 10), Vector2(3.5, 2), Color("#30271f"))
	draw_rect(Rect2(pos + Vector2(-6, -9 + bob), Vector2(12, 14)), shirt)
	draw_rect(Rect2(pos + Vector2(-5, 1 + bob), Vector2(10, 4)), trousers)
	draw_circle(pos + Vector2(0, -14 + bob), 5.2, skin)
	draw_oval(pos + Vector2(0, -19 + bob), Vector2(8, 2.2), hat)
	draw_rect(Rect2(pos + Vector2(-4, -23 + bob), Vector2(8, 4)), hat.darkened(0.12))
	draw_line(hand, hoe_tip, Color("#76502e"), 2.4)
	draw_line(hoe_tip + Vector2(-3, 0), hoe_tip + Vector2(4, 0), Color("#8b9698"), 2.0)
	draw_line(pos + Vector2(-5, -5 + bob), pos + Vector2(-8, -1 + bob), shirt.darkened(0.1), 2.5)
	draw_circle(hand, 1.8, skin)


func draw_market_trader(pos: Vector2, col: Color, work_time: float):
	var work = sin(work_time * 2.2)
	var bob = absf(sin(work_time * 2.2)) * 0.8
	draw_oval(pos + Vector2(0, 11), Vector2(9, 3.5), Color(0, 0, 0, 0.32))
	draw_line(pos + Vector2(-3, 3), pos + Vector2(-4, 10), Color("#302820"), 3.0)
	draw_line(pos + Vector2(3, 3), pos + Vector2(4, 10), Color("#302820"), 3.0)
	draw_oval(pos + Vector2(-4, 10), Vector2(3.5, 2), Color("#292522"))
	draw_oval(pos + Vector2(4, 10), Vector2(3.5, 2), Color("#292522"))
	draw_rect(Rect2(pos + Vector2(-6, -9 - bob), Vector2(12, 14)), col)
	draw_rect(Rect2(pos + Vector2(-4, -2 - bob), Vector2(8, 8)), Color("#b58a55"))
	draw_line(pos + Vector2(-4, -3 - bob), pos + Vector2(4, -3 - bob), Color("#ead2a0"), 1.2)
	draw_circle(pos + Vector2(0, -14 - bob), 5.2, Color("#dfb58c"))
	draw_rect(Rect2(pos + Vector2(-6, -20 - bob), Vector2(12, 4)), col.darkened(0.35))
	draw_rect(Rect2(pos + Vector2(-5, -22 - bob), Vector2(10, 3)), Color("#554333"))
	draw_line(pos + Vector2(-5, -5 - bob), pos + Vector2(-9, -1 - work * 1.5 - bob), col.darkened(0.15), 3.0)
	draw_line(pos + Vector2(5, -5 - bob), pos + Vector2(9, -2 + work * 1.5 - bob), col.darkened(0.15), 3.0)
	draw_circle(pos + Vector2(-9, -1 - work * 1.5 - bob), 1.8, Color("#dfb58c"))
	draw_circle(pos + Vector2(9, -2 + work * 1.5 - bob), 1.8, Color("#dfb58c"))


func draw_villager(pos: Vector2, col: Color, t: float, ph: float):
	var bob = absf(sin(t * 6.0 + ph)) * 1.5
	draw_oval(pos + Vector2(0, 11), Vector2(8, 3), Color(0, 0, 0, 0.3))
	draw_line(pos + Vector2(-2, 4), pos + Vector2(-2, 10), Color("#2a2622"), 2.5)
	draw_line(pos + Vector2(2, 4), pos + Vector2(2, 10), Color("#2a2622"), 2.5)
	draw_rect(Rect2(pos + Vector2(-5, -8 - bob), Vector2(10, 14)), col)
	draw_circle(pos + Vector2(0, -13 - bob), 5, Color("#e0b98f"))
	draw_rect(Rect2(pos + Vector2(-6, -19 - bob), Vector2(12, 4)), col.darkened(0.4))


func draw_watch_tower(pos: Vector2, t: float):
	draw_oval(pos + Vector2(16, 2), Vector2(32, 8), Color(0, 0, 0, 0.25))
	var r = Rect2(pos.x - 20, pos.y - 62, 40, 62)
	draw_rect(r, Color("#77716b"))
	draw_rect(Rect2(pos.x + 6, pos.y - 62, 14, 62), Color(0, 0, 0, 0.14))
	for i in range(1, 7):
		draw_line(Vector2(r.position.x, r.position.y + i * 9.0), Vector2(r.end.x, r.position.y + i * 9.0), Color(0, 0, 0, 0.18), 1.0)
	for i in 4:
		draw_rect(Rect2(pos.x - 20 + i * 11, pos.y - 72, 7, 10), Color("#6f6a63"))
	draw_rect(Rect2(pos.x - 3, pos.y - 46, 6, 16), Color("#1b1814"))
	draw_line(Vector2(pos.x, pos.y - 72), Vector2(pos.x, pos.y - 96), Color("#2a2622"), 2.0)
	var wave = sin(t * 4.0 + pos.x) * 3.0
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(pos.x, pos.y - 96),
			Vector2(pos.x + 16 + wave, pos.y - 92),
			Vector2(pos.x + 12 + wave, pos.y - 87),
			Vector2(pos.x, pos.y - 84)
		]),
		Color("#b52a30")
	)


func draw_stall(pos: Vector2, awning: Color, goods: Color):
	draw_rect(Rect2(pos + Vector2(6, 48), Vector2(80, 8)), Color(0, 0, 0, 0.2))
	draw_line(pos + Vector2(2, 8), pos + Vector2(2, 50), Color("#4a3322"), 3.0)
	draw_line(pos + Vector2(72, 8), pos + Vector2(72, 50), Color("#4a3322"), 3.0)
	draw_rect(Rect2(pos + Vector2(2, 30), Vector2(70, 20)), Color("#8a6a45"))
	draw_rect(Rect2(pos + Vector2(2, 30), Vector2(70, 4)), Color("#a58558"))
	for i in 6:
		draw_circle(pos + Vector2(10 + i * 11, 27), 4.5, goods)
		draw_circle(pos + Vector2(9 + i * 11, 25.5), 1.5, Color(1, 1, 1, 0.3))
	for i in 6:
		var ax = pos.x - 4 + i * 13.0
		var c = awning if i % 2 == 0 else Color("#f0ead8")
		draw_colored_polygon(
			PackedVector2Array([
				Vector2(ax, pos.y + 6), Vector2(ax + 13, pos.y + 6),
				Vector2(ax + 15, pos.y + 20), Vector2(ax - 2, pos.y + 20)
			]),
			c
		)


func draw_vehicle(pos: Vector2, kind: String, col: Color, flip: bool, t: float):
	draw_set_transform(pos, 0.0, Vector2(-1.0 if flip else 1.0, 1.0))
	var glass = Color("#bfe3f0")
	if kind == "car":
		draw_oval(Vector2(0, 2), Vector2(26, 4), Color(0, 0, 0, 0.3))
		draw_rect(Rect2(-22, -13, 44, 11), col)
		draw_colored_polygon(PackedVector2Array([Vector2(-12, -13), Vector2(-7, -22), Vector2(9, -22), Vector2(15, -13)]), col.darkened(0.1))
		draw_colored_polygon(PackedVector2Array([Vector2(-9, -14), Vector2(-5, -20), Vector2(1, -20), Vector2(1, -14)]), glass)
		draw_colored_polygon(PackedVector2Array([Vector2(4, -14), Vector2(4, -20), Vector2(8, -20), Vector2(12, -14)]), glass)
		for wx in [-13, 13]:
			draw_circle(Vector2(wx, -2), 5, Color("#1a1a1e"))
			draw_circle(Vector2(wx, -2), 2, Color("#9aa0a6"))
		draw_circle(Vector2(21, -8), 2, Color("#ffe27a"))
		draw_circle(Vector2(-21, -8), 2, Color("#d9302a"))
	elif kind == "bus":
		draw_oval(Vector2(0, 2), Vector2(68, 4), Color(0, 0, 0, 0.3))
		draw_rect(Rect2(-65, -40, 130, 34), col)
		draw_rect(Rect2(-65, -20, 130, 4), Color(1, 1, 1, 0.55))
		draw_rect(Rect2(-65, -10, 130, 4), col.darkened(0.3))
		draw_rect(Rect2(-62, -43, 124, 3), col.darkened(0.25))
		for i in 8:
			draw_rect(Rect2(-58 + i * 13.5, -36, 10, 13), glass)
		draw_rect(Rect2(53, -37, 10, 18), glass)
		for wx in [-40, 38]:
			draw_circle(Vector2(wx, -4), 8, Color("#1a1a1e"))
			draw_circle(Vector2(wx, -4), 4, Color("#9aa0a6"))
		draw_circle(Vector2(63, -12), 2.5, Color("#ffe27a"))
		draw_circle(Vector2(-64, -12), 2.5, Color("#d9302a"))
	elif kind == "ambulance":
		draw_oval(Vector2(0, 2), Vector2(34, 4), Color(0, 0, 0, 0.3))
		draw_rect(Rect2(-30, -30, 50, 26), col)
		draw_rect(Rect2(20, -22, 12, 18), col)
		draw_colored_polygon(PackedVector2Array([Vector2(22, -21), Vector2(30, -21), Vector2(32, -13), Vector2(22, -13)]), glass)
		draw_rect(Rect2(-30, -12, 62, 4), Color("#c8262d"))
		draw_rect(Rect2(-12, -26, 5, 14), Color("#c8262d"))
		draw_rect(Rect2(-17, -21, 15, 5), Color("#c8262d"))
		var on = sin(t * 9.0) > 0.0
		var lc = Color("#e0262d") if on else Color("#2a6ae0")
		draw_circle(Vector2(0, -33), 9, Color(lc.r, lc.g, lc.b, 0.22))
		draw_rect(Rect2(-6, -34, 12, 4), lc)
		for wx in [-16, 20]:
			draw_circle(Vector2(wx, -3), 5, Color("#1a1a1e"))
			draw_circle(Vector2(wx, -3), 2, Color("#9aa0a6"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func draw_plaza(t: float):
	var c = PLAZA_CENTER
	draw_oval(c + Vector2(3, 4), Vector2(108, 70), Color(0, 0, 0, 0.2))
	draw_oval(c, Vector2(106, 68), Color("#8a8168"))
	draw_oval(c, Vector2(100, 64), Color("#b8ae95"))
	draw_oval_outline(c, Vector2(80, 50), Color(0, 0, 0, 0.12), 2.0)
	draw_oval_outline(c, Vector2(60, 37), Color(0, 0, 0, 0.12), 2.0)
	for i in 12:
		var a = TAU * float(i) / 12.0
		draw_line(c + Vector2(cos(a) * 42, sin(a) * 26), c + Vector2(cos(a) * 98, sin(a) * 62), Color(0, 0, 0, 0.10), 1.5)
	draw_oval(c + Vector2(4, 6), Vector2(40, 20), Color(0, 0, 0, 0.25))
	draw_oval(c, Vector2(36, 18), Color("#8d8a84"))
	draw_oval(c + Vector2(0, -2), Vector2(30, 14), Color("#3f8795"))
	draw_oval(c + Vector2(-8, -5), Vector2(14, 5), Color(1, 1, 1, 0.2))
	draw_rect(Rect2(c.x - 5, c.y - 28, 10, 28), Color("#9a968e"))
	draw_oval(c + Vector2(0, -28), Vector2(15, 6), Color("#a8a49c"))
	draw_oval(c + Vector2(0, -29), Vector2(11, 4), Color("#3f8795"))
	for i in 10:
		var p = fmod(t * 0.9 + float(i) * 0.1, 1.0)
		var a = TAU * float(i) / 10.0
		var jet = c + Vector2(cos(a) * p * 24.0, -32.0 - sin(p * PI) * 22.0 + p * p * 34.0)
		draw_circle(jet, 1.6, Color(0.85, 0.95, 1.0, 1.0 - p * 0.6))


# ------------------------------------------------------------------
# Farm
# ------------------------------------------------------------------
func draw_field(r: Rect2, kind: int):
	if not vis(r):
		return
	draw_rect(r.grow(4), Color("#4a3320"))
	draw_rect(r, Color("#6b4a2e"))
	var y = r.position.y + 8.0
	var row = 0
	while y < r.end.y - 4.0:
		var shade = 0.04 * float(row % 3)
		if kind == 0:
			draw_line(Vector2(r.position.x + 6, y), Vector2(r.end.x - 6, y), Color("#c9a93d").darkened(shade), 7.0)
			draw_line(Vector2(r.position.x + 6, y - 2), Vector2(r.end.x - 6, y - 2), Color(1, 0.95, 0.6, 0.25), 2.0)
		elif kind == 1:
			draw_line(Vector2(r.position.x + 6, y), Vector2(r.end.x - 6, y), Color("#4f8a37").darkened(shade), 9.0)
			draw_line(Vector2(r.position.x + 6, y - 3), Vector2(r.end.x - 6, y - 3), Color("#6fb04c"), 3.0)
		else:
			var x = r.position.x + 12.0
			while x < r.end.x - 8.0:
				if kind == 2:
					draw_circle(Vector2(x, y), 5.5, Color("#6aa84f"))
					draw_circle(Vector2(x - 1.5, y - 1.5), 2.5, Color("#8fcf6c"))
					x += 18.0
				else:
					draw_line(Vector2(x - 6, y + 2), Vector2(x + 12, y + 2), Color("#3f7a30"), 2.0)
					draw_circle(Vector2(x, y), 5.0, Color("#d9791f"))
					draw_circle(Vector2(x - 1.5, y - 1.5), 2.0, Color("#f0a04a"))
					x += 22.0
		y += 14.0
		row += 1


func draw_public_park(t: float):
	var park_rect = Rect2(1080, 650, 260, 170)
	if not vis(park_rect):
		return
	draw_rect(park_rect, Color("#79a95b"))
	draw_rect(park_rect, Color("#d2bd83"), false, 4.0)
	# Curving footpath, benches, flower beds and shade trees.
	draw_line(Vector2(1095, 760), Vector2(1325, 690), Color("#c7b18a"), 18.0)
	draw_line(Vector2(1105, 680), Vector2(1305, 790), Color("#c7b18a"), 12.0)
	for tree_pos in [Vector2(1105, 675), Vector2(1308, 675), Vector2(1110, 795), Vector2(1310, 795)]:
		draw_tree(tree_pos, 0.72, true)
	for flower_i in range(16):
		var fp = Vector2(1130 + float((flower_i * 29) % 190), 665 + float((flower_i * 17) % 140))
		draw_circle(fp, 2.5, [Color("#f3d46a"), Color("#e78b9a"), Color("#f5eee0")][flower_i % 3])
	for bench_pos in [Vector2(1170, 735), Vector2(1260, 755)]:
		draw_rect(Rect2(bench_pos, Vector2(34, 5)), Color("#79502f"))
		draw_line(bench_pos + Vector2(5, 5), bench_pos + Vector2(5, 12), Color("#513722"), 2.0)
		draw_line(bench_pos + Vector2(29, 5), bench_pos + Vector2(29, 12), Color("#513722"), 2.0)
	draw_sign(Vector2(1160, 642), Vector2(105, 20), "KINGSWELL PARK", Color("#42643a"), Color("#fff0bd"), 9)


func draw_poultry_bird(pos: Vector2, is_duck: bool, t: float):
	var bob = sin(t * 3.0) * 1.2
	var body_col = Color("#d5b36c") if is_duck else Color("#eee4cf")
	draw_oval(pos + Vector2(0, 3), Vector2(8, 5), body_col)
	draw_circle(pos + Vector2(6, -2 + bob), 3.5, body_col)
	draw_colored_polygon(PackedVector2Array([pos + Vector2(9, -2 + bob), pos + Vector2(14, 0 + bob), pos + Vector2(9, 1 + bob)]), Color("#d98a32"))
	draw_circle(pos + Vector2(7, -3 + bob), 0.8, Color("#171512"))
	if is_duck:
		draw_line(pos + Vector2(-2, 7), pos + Vector2(-2, 10), Color("#c17b28"), 1.5)
		draw_line(pos + Vector2(3, 7), pos + Vector2(3, 10), Color("#c17b28"), 1.5)


func draw_farm_ground():
	if not vis(Rect2(60, 560, 980, 940)):
		return
	draw_rect(Rect2(64, 564, 972, 932), Color("#6a8f4a"))
	draw_field(Rect2(100, 620, 320, 200), 0)
	draw_field(Rect2(460, 620, 300, 200), 1)
	draw_field(Rect2(100, 860, 320, 180), 2)
	draw_field(Rect2(460, 860, 300, 180), 3)
	draw_rect(Rect2(100, 1080, 660, 370), Color("#4a6a34"))
	draw_rect(Rect2(104, 1084, 652, 362), Color("#648a49"))

	draw_string(ThemeDB.fallback_font, Vector2(115, 614), "RICE (" + str(farm_sections["rice"]["stock"]) + ")", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#fff2b2"))
	draw_string(ThemeDB.fallback_font, Vector2(475, 614), "POULTRY (" + str(farm_sections["poultry"]["stock"]) + ")", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#fff2b2"))
	draw_string(ThemeDB.fallback_font, Vector2(115, 854), "VEGETABLE (" + str(farm_sections["vegetable"]["stock"]) + ")", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#c8f5b0"))
	draw_string(ThemeDB.fallback_font, Vector2(475, 854), "TOMATO (" + str(farm_sections["tomato"]["stock"]) + ")", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#ffd1a3"))
	draw_string(ThemeDB.fallback_font, Vector2(115, 1076), "COW (" + str(farm_sections["cow"]["stock"]) + ") / MILK (" + str(barn_milk) + ")", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#e8f4ff"))


func draw_fence(a: Vector2, b: Vector2):
	var dir = b - a
	var length = dir.length()
	var n = maxi(1, int(length / 24.0))
	draw_line(a + Vector2(2, 3), b + Vector2(2, 3), Color(0, 0, 0, 0.2), 3.0)
	draw_line(a + Vector2(0, -8), b + Vector2(0, -8), Color("#9a7a52"), 2.0)
	draw_line(a + Vector2(0, -15), b + Vector2(0, -15), Color("#9a7a52"), 2.0)
	for i in range(n + 1):
		var p = a + dir * (float(i) / float(n))
		draw_line(p, p + Vector2(0, -20), Color("#6d5236"), 3.0)


func draw_barn(r: Rect2):
	var cx = r.position.x + r.size.x * 0.5
	draw_box(r, Color("#8a2f26"))
	for i in range(1, 17):
		draw_line(Vector2(r.position.x + i * 10.0, r.position.y), Vector2(r.position.x + i * 10.0, r.end.y - 8), Color(0, 0, 0, 0.18), 1.0)
	draw_colored_polygon(
		PackedVector2Array([Vector2(r.position.x - 12, r.position.y + 2), Vector2(cx, r.position.y - 50), Vector2(r.end.x + 12, r.position.y + 2)]),
		Color("#4a3a38")
	)
	draw_colored_polygon(
		PackedVector2Array([Vector2(cx, r.position.y - 50), Vector2(r.end.x + 12, r.position.y + 2), Vector2(cx, r.position.y + 2)]),
		Color(0, 0, 0, 0.18)
	)
	for i in range(1, 5):
		var ry = r.position.y + 2.0 - i * 10.0
		var half = (r.size.x * 0.5 + 12.0) * (1.0 - float(i) * 10.0 / 52.0)
		draw_line(Vector2(cx - half, ry), Vector2(cx + half, ry), Color(0, 0, 0, 0.22), 1.5)
	draw_rect(Rect2(cx - 12, r.position.y - 26, 24, 18), Color("#2a1a16"))
	draw_rect(Rect2(cx - 12, r.position.y - 26, 24, 18), Color("#f0ead8"), false, 2.0)
	var door = Rect2(cx - 26, r.end.y - 62, 52, 54)
	draw_rect(door, Color("#6a2119"))
	draw_rect(door, Color("#f0ead8"), false, 3.0)
	draw_line(door.position, door.end, Color("#f0ead8"), 3.0)
	draw_line(door.position + Vector2(door.size.x, 0), door.position + Vector2(0, door.size.y), Color("#f0ead8"), 3.0)


func draw_silo(pos: Vector2):
	draw_oval(pos + Vector2(16, 4), Vector2(34, 10), Color(0, 0, 0, 0.25))
	draw_rect(Rect2(pos.x - 24, pos.y - 110, 48, 110), Color("#a9afb4"))
	draw_rect(Rect2(pos.x + 6, pos.y - 110, 18, 110), Color(0, 0, 0, 0.12))
	draw_rect(Rect2(pos.x - 18, pos.y - 110, 6, 110), Color(1, 1, 1, 0.18))
	for i in range(1, 6):
		draw_line(Vector2(pos.x - 24, pos.y - 110 + i * 20.0), Vector2(pos.x + 24, pos.y - 110 + i * 20.0), Color(0, 0, 0, 0.2), 2.0)
	draw_oval(Vector2(pos.x, pos.y - 110), Vector2(24, 12), Color("#8f979d"))
	draw_oval(Vector2(pos.x - 4, pos.y - 114), Vector2(16, 7), Color("#c6ccd0"))


func draw_hay(pos: Vector2):
	draw_oval(pos + Vector2(14, 20), Vector2(20, 5), Color(0, 0, 0, 0.25))
	draw_rect(Rect2(pos, Vector2(32, 22)), Color("#d9b24a"))
	draw_rect(Rect2(pos, Vector2(32, 22)), Color("#8a6f22"), false, 1.5)
	for i in range(1, 5):
		draw_line(pos + Vector2(0, i * 4.4), pos + Vector2(32, i * 4.4), Color("#a5842e"), 1.0)
	draw_line(pos + Vector2(8, 0), pos + Vector2(8, 22), Color("#6d5220"), 2.0)
	draw_line(pos + Vector2(24, 0), pos + Vector2(24, 22), Color("#6d5220"), 2.0)


func draw_cow(pos: Vector2, ph: float, t: float):
	var sway = sin(t * 1.4 + ph) * 1.5
	draw_oval(pos + Vector2(4, 14), Vector2(26, 8), Color(0, 0, 0, 0.28))
	draw_line(pos + Vector2(-12, 4), pos + Vector2(-14, 13), Color("#e8e4dc"), 4.0)
	draw_line(pos + Vector2(12, 4), pos + Vector2(14, 13), Color("#e8e4dc"), 4.0)
	draw_line(pos + Vector2(-8, 5), pos + Vector2(-9, 13), Color("#d2cec6"), 4.0)
	draw_line(pos + Vector2(8, 5), pos + Vector2(9, 13), Color("#d2cec6"), 4.0)
	draw_oval(pos + Vector2(0, -1 + sway * 0.3), Vector2(19, 11), Color("#f2efe9"))
	draw_oval(pos + Vector2(-5, -3 + sway * 0.3), Vector2(6, 5), Color("#3a3632"))
	draw_oval(pos + Vector2(5, 1 + sway * 0.3), Vector2(7, 4), Color("#3a3632"))
	draw_line(pos + Vector2(-18, -3), pos + Vector2(-24, 5 + sway), Color("#3a3632"), 2.0)
	var hp = pos + Vector2(19, -7 + sway * 0.5)
	draw_oval(hp, Vector2(9, 7), Color("#f2efe9"))
	draw_oval(hp + Vector2(2, 0), Vector2(4, 3), Color("#3a3632"))
	draw_oval(hp + Vector2(-2, -6), Vector2(4, 2.5), Color("#d2cec6"))
	draw_oval(hp + Vector2(4, -6), Vector2(4, 2.5), Color("#d2cec6"))
	draw_circle(hp + Vector2(4, -1), 1.5, Color("#1a1816"))


func draw_windmill(pos: Vector2, t: float):
	var g = pos + Vector2(22, 16)
	draw_oval(g + Vector2(12, 6), Vector2(48, 14), Color(0, 0, 0, 0.25))
	draw_colored_polygon(
		PackedVector2Array([g + Vector2(-28, 0), g + Vector2(28, 0), g + Vector2(16, -90), g + Vector2(-16, -90)]),
		Color("#e8dfd0")
	)
	draw_colored_polygon(
		PackedVector2Array([g + Vector2(0, 0), g + Vector2(28, 0), g + Vector2(16, -90), g + Vector2(0, -90)]),
		Color(0, 0, 0, 0.14)
	)
	for i in range(1, 5):
		var wy = g.y - i * 18.0
		var half = lerpf(26.0, 15.0, float(i) / 5.0)
		draw_line(Vector2(g.x - half, wy), Vector2(g.x + half, wy), Color(0, 0, 0, 0.16), 1.5)
	draw_rect(Rect2(g.x - 8, g.y - 26, 16, 26), Color("#5a3b24"))
	draw_rect(Rect2(g.x - 16, g.y - 68, 12, 12), Color("#9cc8e6"))
	draw_rect(Rect2(g.x - 16, g.y - 68, 12, 12), Color("#5a3b24"), false, 2.0)
	draw_colored_polygon(
		PackedVector2Array([Vector2(g.x - 20, g.y - 90), Vector2(g.x, g.y - 114), Vector2(g.x + 20, g.y - 90)]),
		Color("#7a4a38")
	)
	var hub = g + Vector2(0, -82)
	var rot = t * 1.1
	for b in 4:
		var a = rot + b * PI * 0.5
		var dir = Vector2(cos(a), sin(a))
		var perp = Vector2(-dir.y, dir.x)
		var tip = hub + dir * 68.0
		draw_line(hub, tip, Color("#5a3b24"), 4.0)
		draw_colored_polygon(
			PackedVector2Array([hub + dir * 18.0, tip, tip + perp * 11.0, hub + dir * 18.0 + perp * 11.0]),
			Color("#f0ead8")
		)
		draw_line(hub + dir * 18.0, tip, Color("#8a6a45"), 1.5)
		draw_line(tip + perp * 11.0, hub + dir * 18.0 + perp * 11.0, Color("#8a6a45"), 1.5)
	draw_circle(hub, 6, Color("#4a3322"))


func draw_farm_structures(t: float):
	if not vis(Rect2(50, 550, 1000, 960)):
		return
	for f in farm_fences:
		draw_fence(f[0], f[1])
	draw_barn(BARN)
	# Enclosed poultry yard with chickens and ducks, separate from crop rows.
	var poultry_rect = Rect2(790, 590, 220, 145)
	for edge in [[poultry_rect.position, Vector2(poultry_rect.end.x, poultry_rect.position.y)], [Vector2(poultry_rect.end.x, poultry_rect.position.y), poultry_rect.end], [poultry_rect.end, Vector2(poultry_rect.position.x, poultry_rect.end.y)], [Vector2(poultry_rect.position.x, poultry_rect.end.y), poultry_rect.position]]:
		draw_fence(edge[0], edge[1])
	draw_sign(Vector2(842, 578), Vector2(118, 18), "CHICKENS & DUCKS", Color("#6b3828"), Color("#f4e5bd"), 9)
	for bird_i in range(9):
		var bird_pos = Vector2(815 + float((bird_i * 37) % 175), 620 + float((bird_i * 23) % 92))
		draw_poultry_bird(bird_pos, bird_i % 3 == 0, t + float(bird_i))
	draw_sign(Vector2(BARN.position.x + 43, BARN.position.y - 68), Vector2(84, 20), "BARN", Color("#6b3828"), Color("#f4e5bd"), 12)
	draw_silo(Vector2(1000, 760))
	draw_hay(Vector2(786, 1090))
	draw_hay(Vector2(822, 1102))
	for c in cows:
		if view_rect.has_point(c[0]):
			draw_cow(c[0], c[1], t)
	draw_windmill(Vector2(878, 1330), t)
	draw_sign(Vector2(856, 1218), Vector2(92, 20), "RICE MILL", Color("#5a4a38"), Color("#f4e5bd"), 11)
	draw_string(ThemeDB.fallback_font, Vector2(854, 1252), "Paddy:" + str(raw_paddy) + " Rice:" + str(milled_rice), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#fff2b2"))


# ------------------------------------------------------------------
# Houses, interior and public buildings
# ------------------------------------------------------------------
func draw_house_number_plate(pos: Vector2, index: int):
	var cx = pos.x + 45.0
	var plate_pos = Vector2(cx - 20.0, pos.y + 42.0)
	var house_code = "K-%02d" % (index + 1)
	draw_rect(Rect2(plate_pos, Vector2(40, 14)), Color("#f3ead3"))
	draw_rect(Rect2(plate_pos, Vector2(40, 14)), Color("#4a3520"), false, 1.5)
	draw_string(ThemeDB.fallback_font, plate_pos + Vector2(0, 11), house_code, HORIZONTAL_ALIGNMENT_CENTER, 40, 9, Color("#2b1e12"))


func draw_house_interior(pos: Vector2):
	var room = Rect2(pos.x + 8, pos.y + 6, 74, 54)
	draw_rect(room.grow(4), Color("#3d2918"))
	draw_rect(room, Color("#c79b63"))
	for i in range(1, 6):
		var wy = room.position.y + float(i) * 9.0
		draw_line(Vector2(room.position.x + 2, wy), Vector2(room.end.x - 2, wy), Color("#9c7242"), 1.0)
	draw_rect(Rect2(room.position.x + 18, room.position.y + 18, 38, 22), Color("#7d2935"))
	draw_rect(Rect2(room.position.x + 18, room.position.y + 18, 38, 22), Color("#d8b068"), false, 1.5)
	draw_rect(Rect2(room.position.x + 6, room.position.y + 6, 18, 24), Color("#e8dec8"))
	draw_rect(Rect2(room.position.x + 6, room.position.y + 6, 18, 8), Color("#466996"))
	draw_rect(Rect2(room.position.x + 6, room.position.y + 6, 18, 24), Color("#593a22"), false, 1.5)
	draw_rect(Rect2(room.end.x - 20, room.position.y + 8, 14, 14), Color("#7d522b"))
	draw_rect(Rect2(room.end.x - 20, room.position.y + 8, 14, 14), Color("#472b14"), false, 1.5)
	draw_rect(Rect2(pos.x + 35, room.end.y - 3, 20, 6), Color("#8f6236"))


func draw_house(pos: Vector2, index: int = -1):
	var cx = pos.x + 45.0
	draw_box(Rect2(pos.x + 8, pos.y, 74, 62), Color("#e6dcc4"))
	var roof_colors = [Color("#8f4b32"), Color("#3e6482"), Color("#4b7346"), Color("#876334"), Color("#754258")]
	var rc = roof_colors[pos.x as int / 130 % roof_colors.size()]
	var roof_left = Vector2(pos.x - 2, pos.y + 4)
	var roof_peak = Vector2(cx, pos.y - 36)
	var roof_right = Vector2(pos.x + 92, pos.y + 4)
	draw_colored_polygon(PackedVector2Array([roof_left, roof_peak, roof_right]), rc)
	draw_colored_polygon(PackedVector2Array([roof_peak, roof_right, Vector2(cx, pos.y + 4)]), Color(0, 0, 0, 0.16))
	for i in range(1, 5):
		var ry = pos.y + 4.0 - i * 8.0
		var half = 47.0 * (1.0 - float(i) * 8.0 / 40.0)
		draw_line(Vector2(cx - half, ry), Vector2(cx + half, ry), Color(0, 0, 0, 0.2), 1.5)
	draw_rect(Rect2(pos.x + 62, pos.y - 34, 10, 22), Color("#8c5842"))
	draw_rect(Rect2(pos.x + 60, pos.y - 37, 14, 4), Color("#6a4232"))
	draw_glass(Rect2(pos.x + 16, pos.y + 16, 16, 16))
	draw_line(Vector2(pos.x + 24, pos.y + 16), Vector2(pos.x + 24, pos.y + 32), Color("#3b4a55"), 1.5)
	draw_line(Vector2(pos.x + 16, pos.y + 24), Vector2(pos.x + 32, pos.y + 24), Color("#3b4a55"), 1.5)
	draw_glass(Rect2(pos.x + 58, pos.y + 16, 16, 16))
	draw_line(Vector2(pos.x + 66, pos.y + 16), Vector2(pos.x + 66, pos.y + 32), Color("#3b4a55"), 1.5)
	draw_line(Vector2(pos.x + 58, pos.y + 24), Vector2(pos.x + 74, pos.y + 24), Color("#3b4a55"), 1.5)
	draw_rect(Rect2(cx - 11, pos.y + 26, 22, 36), Color("#4a301d"))
	var open_amt = house_door_open_amount if index == animated_door_house_index else 0.0
	var door_width = lerpf(18.0, 6.0, open_amt)
	draw_rect(Rect2(cx - 9, pos.y + 28, door_width, 34), Color("#7a4f2a"))
	draw_rect(Rect2(cx - 9, pos.y + 28, door_width, 34), Color("#3a2210"), false, 1.5)
	draw_circle(Vector2(cx - 9 + door_width - 3.5, pos.y + 46), 1.8, Color("#e8c860"))


func draw_window(pos: Vector2, t: float):
	draw_glass(Rect2(pos, Vector2(18, 18)))
	draw_line(pos + Vector2(9, 0), pos + Vector2(9, 18), Color("#3b4a55"), 1.5)
	draw_line(pos + Vector2(0, 9), pos + Vector2(18, 9), Color("#3b4a55"), 1.5)
	for s in [-1.0, 1.0]:
		var sw = sin(t * 2.0 + pos.x) * 1.5
		var base = pos + (Vector2(-2, 0) if s < 0 else Vector2(20, 0))
		draw_colored_polygon(
			PackedVector2Array([base, base + Vector2(s * 6, 2), base + Vector2(s * 5 + sw, 18), base + Vector2(sw, 18)]),
			Color("#3d6a4a")
		)


func draw_hospital(r: Rect2, t: float):
	var cx = r.position.x + r.size.x * 0.5
	draw_box(r, Color("#eef2f3"))
	draw_rect(Rect2(r.position.x - 4, r.position.y - 10, r.size.x + 8, 12), Color("#cfd6d8"))
	draw_rect(Rect2(r.position.x - 4, r.position.y - 10, r.size.x + 8, 12), Color("#8c9698"), false, 1.5)
	draw_sign(Vector2(cx - 58, r.position.y - 36), Vector2(116, 22), "HOSPITAL", Color("#d8e4e8"), Color("#b8252c"), 13)
	draw_rect(Rect2(cx - 16, r.position.y + 14, 32, 12), Color("#ffffff"))
	draw_rect(Rect2(cx - 4, r.position.y + 16, 8, 8), Color("#c8262d"))
	draw_rect(Rect2(cx - 8, r.position.y + 18, 16, 4), Color("#c8262d"))
	for i in 5:
		draw_window(Vector2(r.position.x + 18 + i * 44, r.position.y + 38), t)
		draw_window(Vector2(r.position.x + 18 + i * 44, r.position.y + 72), t)
	draw_rect(Rect2(cx - 20, r.end.y - 36, 40, 36), Color("#8fb8cc"))
	draw_rect(Rect2(cx - 20, r.end.y - 36, 40, 36), Color("#4a5a64"), false, 2.0)
	draw_line(Vector2(cx, r.end.y - 36), Vector2(cx, r.end.y), Color("#4a5a64"), 2.0)
	draw_rect(Rect2(1722, 318, 60, 28), Color("#9aa590"))
	draw_rect(Rect2(1722, 318, 60, 28), Color("#5a6254"), false, 2.0)


func draw_supermarket(r: Rect2, t: float):
	var cx = r.position.x + r.size.x * 0.5
	draw_box(r, Color("#e8dcc4"))
	draw_rect(Rect2(r.position.x - 4, r.position.y - 8, r.size.x + 8, 10), Color("#3b6e8c"))
	draw_sign(Vector2(cx - 68, r.position.y - 32), Vector2(136, 22), "SUPERMARKET", Color("#2b546e"), Color("#ffe8a0"), 12)
	for i in 8:
		var ax = r.position.x + 8 + i * 29.5
		var c = Color("#c8382c") if i % 2 == 0 else Color("#f0ead8")
		draw_colored_polygon(
			PackedVector2Array([Vector2(ax, r.position.y + 14), Vector2(ax + 29.5, r.position.y + 14), Vector2(ax + 32, r.position.y + 30), Vector2(ax - 2, r.position.y + 30)]),
			c
		)
	draw_glass(Rect2(r.position.x + 22, r.position.y + 44, 58, 34))
	draw_glass(Rect2(r.end.x - 80, r.position.y + 44, 58, 34))
	draw_rect(Rect2(cx - 24, r.end.y - 42, 48, 42), Color("#9cc8e6"))
	draw_rect(Rect2(cx - 24, r.end.y - 42, 48, 42), Color("#3b4a55"), false, 2.0)
	draw_line(Vector2(cx, r.end.y - 42), Vector2(cx, r.end.y), Color("#3b4a55"), 2.0)
	draw_rect(Rect2(1808, 358, 44, 22), Color("#8a8168"))
	draw_rect(Rect2(1908, 358, 44, 22), Color("#8a8168"))
	draw_string(ThemeDB.fallback_font, Vector2(1804, 345), "Veg:" + str(storehouse_stats["vegetable"]["supermarket"]) + " Rice:" + str(storehouse_stats["rice"]["supermarket"]) + " Meat:" + str(storehouse_stats["meat"]["supermarket"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#fff3b8"))


func draw_tavern(r: Rect2, t: float):
	var cx = r.position.x + r.size.x * 0.5
	draw_box(r, Color("#7a5230"))
	for i in range(1, 17):
		draw_line(Vector2(r.position.x + i * 10.0, r.position.y), Vector2(r.position.x + i * 10.0, r.end.y - 8), Color(0, 0, 0, 0.18), 1.0)
	draw_colored_polygon(
		PackedVector2Array([Vector2(r.position.x - 10, r.position.y + 4), Vector2(cx, r.position.y - 34), Vector2(r.end.x + 10, r.position.y + 4)]),
		Color("#4a3a32")
	)
	draw_rect(Rect2(r.position.x + 18, r.position.y - 32, 12, 24), Color("#7a4a38"))
	draw_sign(Vector2(cx - 44, r.position.y - 54), Vector2(88, 18), "TAVERN", Color("#5a3820"), Color("#ffd87a"), 11)
	draw_window(Vector2(r.position.x + 18, r.position.y + 24), t)
	draw_window(Vector2(r.end.x - 36, r.position.y + 24), t)
	draw_rect(Rect2(cx - 14, r.end.y - 38, 28, 38), Color("#4a2e18"))
	draw_rect(Rect2(cx - 14, r.end.y - 38, 28, 38), Color("#2a180a"), false, 2.0)
	draw_torch(Vector2(r.position.x - 8, r.position.y + 38), t)
	draw_torch(Vector2(r.end.x + 8, r.position.y + 38), t)


func draw_school(r: Rect2, t: float):
	var cx = r.position.x + r.size.x * 0.5
	draw_box(r, Color("#d89a52"))
	draw_colored_polygon(
		PackedVector2Array([Vector2(r.position.x - 8, r.position.y + 4), Vector2(cx, r.position.y - 28), Vector2(r.end.x + 8, r.position.y + 4)]),
		Color("#4a6a8a")
	)
	draw_sign(Vector2(cx - 46, r.position.y - 46), Vector2(92, 18), "SCHOOL", Color("#2d4f72"), Color("#fff0b0"), 11)
	for i in 4:
		draw_window(Vector2(r.position.x + 18 + i * 52, r.position.y + 26), t)
	draw_rect(Rect2(cx - 16, r.end.y - 34, 32, 34), Color("#6a4224"))
	draw_rect(Rect2(cx - 16, r.end.y - 34, 32, 34), Color("#3a2210"), false, 2.0)


func draw_church(r: Rect2, t: float):
	var cx = r.position.x + r.size.x * 0.5
	draw_box(r, Color("#e8e4dc"))
	draw_colored_polygon(
		PackedVector2Array([Vector2(r.position.x - 8, r.position.y + 4), Vector2(cx, r.position.y - 34), Vector2(r.end.x + 8, r.position.y + 4)]),
		Color("#5a6a78")
	)
	var tx = cx
	var ty = r.position.y - 34
	draw_rect(Rect2(tx - 18, ty - 56, 36, 56), Color("#e8e4dc"))
	draw_rect(Rect2(tx - 18, ty - 56, 36, 56), Color("#9a968e"), false, 1.5)
	draw_colored_polygon(
		PackedVector2Array([Vector2(tx - 22, ty - 56), Vector2(tx, ty - 96), Vector2(tx + 22, ty - 56)]),
		Color("#4a5a68")
	)
	draw_line(Vector2(tx, ty - 96), Vector2(tx, ty - 112), Color("#e8c860"), 2.5)
	draw_line(Vector2(tx - 6, ty - 106), Vector2(tx + 6, ty - 106), Color("#e8c860"), 2.5)
	draw_sign(Vector2(cx - 44, ty - 130), Vector2(88, 18), "MOSQUE", Color("#2f5a44"), Color("#f5e6b3"), 11)
	draw_glass(Rect2(tx - 8, ty - 42, 16, 24))
	draw_rect(Rect2(cx - 14, r.end.y - 36, 28, 36), Color("#6a4224"))
	draw_rect(Rect2(cx - 14, r.end.y - 36, 28, 36), Color("#3a2210"), false, 2.0)


func draw_bus_stop(r: Rect2, t: float):
	draw_rect(r, Color("#787266"))
	draw_rect(r, Color("#565046"), false, 2.0)
	draw_line(Vector2(r.position.x + 10, r.position.y + 75), Vector2(r.end.x - 10, r.position.y + 75), Color("#e6d89c"), 2.0)
	draw_box(Rect2(1339, 526, 122, 46), Color("#d8e4e8"))
	draw_colored_polygon(
		PackedVector2Array([Vector2(1333, 528), Vector2(1400, 504), Vector2(1467, 528)]),
		Color("#3b6e8c")
	)
	draw_sign(Vector2(1356, 486), Vector2(88, 18), "BUS LOT", Color("#2b546e"), Color("#ffe8a0"), 11)
	draw_glass(Rect2(1352, 540, 26, 16))
	draw_glass(Rect2(1422, 540, 26, 16))
	draw_rect(Rect2(1388, 542, 24, 30), Color("#5a7a8c"))
	draw_rect(Rect2(1500, 590, 130, 38), Color("#6a7278"))
	draw_rect(Rect2(1500, 590, 130, 38), Color("#3a4044"), false, 2.0)
	draw_colored_polygon(
		PackedVector2Array([Vector2(1494, 592), Vector2(1504, 574), Vector2(1626, 574), Vector2(1636, 592)]),
		Color("#8a9298")
	)
	for i in 4:
		draw_rect(Rect2(1512 + i * 28, 598, 20, 22), Color("#9cc8e6"))
	draw_line(Vector2(1470, 550), Vector2(1470, 524), Color("#3a3a3e"), 3.0)
	draw_rect(Rect2(1458, 512, 24, 14), Color("#2b7a4b"))
	draw_rect(Rect2(1458, 512, 24, 14), Color("#f0ead8"), false, 1.5)
	draw_string(ThemeDB.fallback_font, Vector2(1465, 523), "B", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#f0ead8"))


func draw_petrol(r: Rect2, t: float):
	draw_rect(r, Color("#787266"))
	draw_rect(r, Color("#565046"), false, 2.0)
	draw_line(Vector2(r.position.x + 10, r.position.y + 115), Vector2(r.end.x - 10, r.position.y + 115), Color("#e6d89c"), 2.0)
	draw_rect(Rect2(1760, 590, 195, 58), Color(0, 0, 0, 0.2))
	draw_rect(Rect2(1756, 586, 195, 58), Color("#8a9298"))
	draw_rect(Rect2(1756, 586, 195, 58), Color("#4a5054"), false, 2.0)
	for px in [1810.0, 1860.0, 1910.0]:
		draw_rect(Rect2(px - 8, 598, 16, 34), Color("#c8382c"))
		draw_rect(Rect2(px - 8, 598, 16, 34), Color("#f0ead8"), false, 1.5)
		draw_rect(Rect2(px - 5, 602, 10, 8), Color("#222628"))
	draw_colored_polygon(
		PackedVector2Array([Vector2(1744, 586), Vector2(1756, 556), Vector2(1960, 556), Vector2(1972, 586)]),
		Color("#2b6a9c")
	)
	draw_rect(Rect2(1744, 582, 228, 6), Color("#e6b830"))
	draw_sign(Vector2(1800, 536), Vector2(116, 20), "PETROL", Color("#c8382c"), Color("#f0ead8"), 12)
	draw_line(Vector2(1772, 612), Vector2(1772, 586), Color("#3a3a3e"), 2.5)
	draw_circle(Vector2(1772, 582), 5, Color("#e6b830"))
	draw_line(Vector2(1952, 612), Vector2(1952, 586), Color("#3a3a3e"), 2.5)
	draw_circle(Vector2(1952, 582), 5, Color("#e6b830"))
	draw_box(Rect2(1970, 572, 88, 92), Color("#e8e4dc"))
	draw_rect(Rect2(1966, 566, 96, 8), Color("#2b6a9c"))
	draw_glass(Rect2(1978, 584, 32, 26))
	draw_glass(Rect2(2018, 584, 32, 26))
	draw_rect(Rect2(1996, 624, 32, 40), Color("#6a4224"))
	draw_line(Vector2(1722, 642), Vector2(1722, 616), Color("#3a3a3e"), 2.5)
	draw_rect(Rect2(1712, 604, 20, 12), Color("#c8382c"))
	draw_rect(Rect2(1712, 604, 20, 12), Color("#f0ead8"), false, 1.5)
	draw_rect(Rect2(1813, 660, 44, 22), Color("#8a8168"))
	draw_rect(Rect2(1813, 660, 44, 22), Color("#5a5244"), false, 1.5)


# ------------------------------------------------------------------
# Castle
# ------------------------------------------------------------------
func draw_castle(t: float):
	var o = CASTLE_OFFSET
	draw_oval(Vector2(1000, 190), Vector2(230, 145), Color(0, 0, 0, 0.25))
	draw_rect(Rect2(850, 80, 300, 220), Color("#b8b2a6"))
	for i in range(1, 15):
		draw_line(Vector2(850, 80 + i * 15.0), Vector2(1150, 80 + i * 15.0), Color(0, 0, 0, 0.14), 1.0)
	for i in range(1, 20):
		draw_line(Vector2(850 + i * 15.0, 80), Vector2(850 + i * 15.0, 300), Color(0, 0, 0, 0.14), 1.0)
	draw_rect(Rect2(876, 106, 248, 168), Color("#8c867c"))
	draw_rect(Rect2(970, 244, 60, 56), Color("#6e685e"))
	draw_rect(Rect2(976, 274, 48, 26), Color("#262018"))
	for i in 5:
		var bx = 978 + i * 10
		draw_line(Vector2(bx, 274), Vector2(bx, 300), Color("#3a3228"), 2.0)
	draw_rect(Rect2(850, 80, 300, 26), Color("#9a9488"))
	for i in 18:
		draw_rect(Rect2(852 + i * 16.5, 70, 11, 10), Color("#8c867c"))
	draw_rect(Rect2(850, 80, 26, 220), Color("#9a9488"))
	draw_rect(Rect2(1124, 80, 26, 220), Color("#9a9488"))
	draw_rect(Rect2(850, 274, 126, 26), Color("#9a9488"))
	draw_rect(Rect2(1024, 274, 126, 26), Color("#9a9488"))
	draw_rect(Rect2(950, 45, 100, 90), Color("#a8a296"))
	draw_rect(Rect2(950, 45, 100, 90), Color("#5a544a"), false, 2.0)
	draw_colored_polygon(
		PackedVector2Array([Vector2(944, 45), Vector2(1000, 8), Vector2(1056, 45)]),
		Color("#7a3238")
	)
	draw_line(Vector2(1000, 8), Vector2(1000, -18), Color("#3a3228"), 2.5)
	var wave = sin(t * 4.5) * 4.0
	draw_colored_polygon(
		PackedVector2Array([Vector2(1000, -18), Vector2(1022 + wave, -13), Vector2(1018 + wave, -7), Vector2(1000, -4)]),
		Color("#c8262d")
	)
	draw_sign(Vector2(954, 48), Vector2(92, 18), "CASTLE", Color("#5a3224"), Color("#ffe8a0"), 11)
	draw_glass(Rect2(972, 74, 16, 22))
	draw_glass(Rect2(1012, 74, 16, 22))
	for c in [Vector2(850, 80), Vector2(1150, 80), Vector2(850, 300), Vector2(1150, 300)]:
		draw_circle(c, 26, Color("#9a9488"))
		draw_circle(c, 26, Color("#5a544a"), false, 2.0)
		draw_circle(c, 18, Color("#787266"))
		for i in 8:
			var a = TAU * float(i) / 8.0
			draw_circle(c + Vector2(cos(a) * 23, sin(a) * 23), 4, Color("#8c867c"))
	draw_rect(Rect2(826, 56, 348, 24), Color("#2f6b78"))
	draw_rect(Rect2(826, 56, 24, 262), Color("#2f6b78"))
	draw_rect(Rect2(1150, 56, 24, 262), Color("#2f6b78"))
	draw_rect(Rect2(826, 300, 150, 18), Color("#2f6b78"))
	draw_rect(Rect2(1024, 300, 150, 18), Color("#2f6b78"))
	draw_rect(Rect2(976, 300, 48, 18), Color("#7a5c38"))
	for i in 5:
		draw_line(Vector2(976, 303 + i * 3.5), Vector2(1024, 303 + i * 3.5), Color("#4a341c"), 1.5)
	draw_torch(Vector2(968, 308), t)
	draw_torch(Vector2(1032, 308), t)
	draw_oval(Vector2(918, 226), Vector2(14, 7), Color("#b58a45"))
	draw_rect(Rect2(1070, 225, 22, 22), Color("#8a6a40"))
	draw_rect(Rect2(1070, 225, 22, 22), Color("#4f3a22"), false, 2.0)
	draw_barrel(Vector2(1100, 240))
	draw_rect(Rect2(950, 310, 145, 78), Color("#e6dcc4"))
	draw_rect(Rect2(950, 310, 145, 78), Color("#4a3a28"), false, 2.0)
	draw_colored_polygon(
		PackedVector2Array([Vector2(944, 310), Vector2(1022, 286), Vector2(1101, 310)]),
		Color("#2b546e")
	)
	draw_sign(Vector2(966, 268), Vector2(112, 18), "CENTRAL BANK", Color("#1f3f54"), Color("#ffe8a0"), 10)
	draw_glass(Rect2(962, 334, 24, 20))
	draw_glass(Rect2(1059, 334, 24, 20))
	draw_rect(Rect2(1008, 348, 28, 40), Color("#5a3b24"))
	draw_rect(Rect2(1008, 348, 28, 40), Color("#2a180a"), false, 2.0)

	for sb in SUB_BRANCHES:
		var sr: Rect2 = sb["rect"]
		var scx = sr.position.x + sr.size.x * 0.5
		draw_box(sr, Color("#e8e0c8"))
		draw_rect(sr, Color("#4a3a28"), false, 1.5)
		draw_colored_polygon(
			PackedVector2Array([Vector2(sr.position.x - 4, sr.position.y), Vector2(scx, sr.position.y - 16), Vector2(sr.end.x + 4, sr.position.y)]),
			Color("#2b546e")
		)
		draw_sign(Vector2(scx - 44, sr.position.y - 31), Vector2(88, 15), str(sb["name"]), Color("#1f3f54"), Color("#ffe8a0"), 8)
		draw_glass(Rect2(sr.position.x + 10, sr.position.y + 18, 18, 14))
		draw_glass(Rect2(sr.end.x - 28, sr.position.y + 18, 18, 14))
		draw_rect(Rect2(scx - 9, sr.end.y - 26, 18, 26), Color("#5a3b24"))


# ------------------------------------------------------------------
# Road navigator signboards, traffic lights & castle ledger / assassin
# ------------------------------------------------------------------
func init_world_signage_and_ledger():
	navigator_signs = [
		{"pos": Vector2(1122, 406), "title": "PLAZA / MARKET", "arrow": "S", "bg": Color("#2d4c3b"), "fg": Color("#f3e7c2")},
		{"pos": Vector2(1264, 406), "title": "HOSPITAL / SHOP", "arrow": "NE", "bg": Color("#2b4963"), "fg": Color("#e8f4fc")},
		{"pos": Vector2(865, 406),  "title": "FARM / MILL", "arrow": "SW", "bg": Color("#5c4427"), "fg": Color("#ffe8ad")},
		{"pos": Vector2(1675, 406), "title": "FUEL / EAST", "arrow": "SE", "bg": Color("#59322b"), "fg": Color("#ffd8c2")},
		{"pos": Vector2(1122, 514), "title": "SOUTH VILLAGE", "arrow": "S", "bg": Color("#384a32"), "fg": Color("#e4f2d5")},
		{"pos": Vector2(1264, 1020),"title": "SCHOOL / MOSQUE", "arrow": "SE", "bg": Color("#2d445c"), "fg": Color("#dcebfa")}
	]

	traffic_lights = [
		{"pos": Vector2(1134, 386), "axis": "ns", "state": "green",  "timer": 6.0},
		{"pos": Vector2(1266, 386), "axis": "ew", "state": "red",    "timer": 6.0},
		{"pos": Vector2(1134, 512), "axis": "ns", "state": "green",  "timer": 5.5},
		{"pos": Vector2(1266, 512), "axis": "ew", "state": "red",    "timer": 5.5}
	]

	castle_ledger_pos = Vector2(1165, 293)
	confidential_economic_ledger = {
		"title": "CONFIDENTIAL ROYAL LEDGER",
		"stolen": false,
		"stolen_by": "",
		"stolen_at_day": 0,
		"snapshot_gold": 0,
		"snapshot_food": 0.0,
		"snapshot_wood": 0,
		"snapshot_wheat": 0,
		"snapshot_bread": 0,
		"snapshot_loyalty": 0.0,
		"snapshot_control": 0.0
	}

	ledger_assassin = {
		"active": true,
		"name": "Rival Shadow",
		"pos": Vector2(2140, 1030),
		"facing": Vector2.LEFT,
		"anim": 0.0,
		"state": "heading_to_castle",
		"target_pos": castle_ledger_pos,
		"escape_pos": Vector2(2320, 1030),
		"steal_timer": 0.0,
		"chatter_cd": 4.0
	}
	ledger_steal_progress = 0.0
	ledger_steal_cooldown = 0.0


func update_traffic_lights(delta: float):
	for tl in traffic_lights:
		tl["timer"] = float(tl.get("timer", 0.0)) - delta
		if float(tl.get("timer", 0.0)) <= 0.0:
			var st: String = str(tl.get("state", "green"))
			if st == "green":
				tl["state"] = "yellow"
				tl["timer"] = 2.0
			elif st == "yellow":
				tl["state"] = "red"
				tl["timer"] = 6.0
			else:
				tl["state"] = "green"
				tl["timer"] = 6.0


func can_steal_castle_ledger() -> bool:
	if bool(confidential_economic_ledger.get("stolen", false)):
		return false
	if ledger_steal_cooldown > 0.0:
		return false
	return player_position.distance_to(castle_ledger_pos) <= 54.0


func handle_ledger_steal_hold(delta: float):
	ledger_steal_progress = minf(1.0, ledger_steal_progress + delta * 0.65)
	if ledger_steal_progress >= 1.0:
		ledger_steal_progress = 0.0
		ledger_steal_cooldown = 10.0
		capture_confidential_ledger("Shadow Assassin (Player)")


func capture_confidential_ledger(thief_label: String):
	confidential_economic_ledger["stolen"] = true
	confidential_economic_ledger["stolen_by"] = thief_label
	confidential_economic_ledger["stolen_at_day"] = kingdom_day
	confidential_economic_ledger["snapshot_gold"] = kingdom_gold
	confidential_economic_ledger["snapshot_food"] = kingdom_food_supply
	confidential_economic_ledger["snapshot_wood"] = forest_wood
	confidential_economic_ledger["snapshot_wheat"] = farm_wheat
	confidential_economic_ledger["snapshot_bread"] = market_bread
	confidential_economic_ledger["snapshot_loyalty"] = royal_loyalty
	confidential_economic_ledger["snapshot_control"] = kingdom_control

	kingdom_control = maxf(0.0, kingdom_control - 6.0)
	royal_loyalty = maxf(0.0, royal_loyalty - 4.0)
	ledger_inspector_open = true
	economy_message = "Confidential Royal Ledger stolen by " + thief_label + "! Press L to read."
	economy_message_timer = 8.0
	register_rumor("Royal economic ledger stolen!", 0.9, true)
	spawn_chatter(castle_ledger_pos + Vector2(0, -24), "Royal Ledger Stolen!", Color("#ff7666"), 4.2)
	emit_sound_ripple(castle_ledger_pos, 220.0)
	alert_nearby_guards(castle_ledger_pos)


func update_assassin_ledger_theft(delta: float):
	if ledger_steal_cooldown > 0.0:
		ledger_steal_cooldown = maxf(0.0, ledger_steal_cooldown - delta)

	if ledger_assassin.is_empty() or not bool(ledger_assassin.get("active", false)):
		return

	ledger_assassin["anim"] = float(ledger_assassin.get("anim", 0.0)) + delta * 8.5
	ledger_assassin["chatter_cd"] = maxf(0.0, float(ledger_assassin.get("chatter_cd", 0.0)) - delta)

	var st: String = str(ledger_assassin.get("state", "heading_to_castle"))
	var apos: Vector2 = ledger_assassin["pos"]

	if st == "heading_to_castle":
		if bool(confidential_economic_ledger.get("stolen", false)):
			ledger_assassin["state"] = "fleeing"
			return
		var to_ledger = castle_ledger_pos - apos
		if to_ledger.length() <= 14.0:
			ledger_assassin["state"] = "stealing"
			ledger_assassin["steal_timer"] = 2.4
			if float(ledger_assassin.get("chatter_cd", 0.0)) <= 0.0:
				ledger_assassin["chatter_cd"] = 8.0
				spawn_chatter(apos + Vector2(0, -24), "Taking the royal ledger...", Color("#ff9c78"), 2.8)
		else:
			var step_dir = to_ledger.normalized()
			ledger_assassin["facing"] = step_dir
			var candidate = apos + step_dir * 54.0 * delta
			if is_blocked(candidate):
				candidate = step_around_obstacles(apos, step_dir, 54.0 * delta, ledger_assassin)
			ledger_assassin["pos"] = candidate

	elif st == "stealing":
		if bool(confidential_economic_ledger.get("stolen", false)):
			ledger_assassin["state"] = "fleeing"
			return
		var t_rem = float(ledger_assassin.get("steal_timer", 2.0)) - delta
		ledger_assassin["steal_timer"] = t_rem
		if t_rem <= 0.0:
			capture_confidential_ledger(str(ledger_assassin.get("name", "Rival Shadow")))
			ledger_assassin["state"] = "fleeing"

	elif st == "fleeing":
		var esc: Vector2 = ledger_assassin.get("escape_pos", Vector2(2320, 1030))
		var to_esc = esc - apos
		if to_esc.length() <= 12.0:
			ledger_assassin["active"] = false
		else:
			var step_dir = to_esc.normalized()
			ledger_assassin["facing"] = step_dir
			var candidate = apos + step_dir * 66.0 * delta
			if is_blocked(candidate):
				candidate = step_around_obstacles(apos, step_dir, 66.0 * delta, ledger_assassin)
			ledger_assassin["pos"] = candidate


func draw_road_signs_and_traffic_lights():
	for sign_item in navigator_signs:
		var sp: Vector2 = sign_item["pos"]
		if not view_rect.grow(120).has_point(sp):
			continue
		var label = str(sign_item["arrow"]) + " " + str(sign_item["title"])
		var w = maxf(76.0, float(label.length()) * 5.6 + 12.0)
		draw_line(sp, sp + Vector2(0, -18), Color("#3b352e"), 2.5)
		draw_rect(Rect2(sp + Vector2(-w * 0.5, -34), Vector2(w, 16)), sign_item["bg"])
		draw_rect(Rect2(sp + Vector2(-w * 0.5, -34), Vector2(w, 16)), Color("#e8dec3"), false, 1.2)
		draw_string(ThemeDB.fallback_font, sp + Vector2(-w * 0.5 + 5, -22), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, sign_item["fg"])

	for tl in traffic_lights:
		var tp: Vector2 = tl["pos"]
		if not view_rect.grow(90).has_point(tp):
			continue
		var st: String = str(tl.get("state", "green"))
		draw_line(tp, tp + Vector2(0, -24), Color("#26292e"), 3.0)
		draw_rect(Rect2(tp + Vector2(-5, -42), Vector2(10, 20)), Color("#181a1f"))
		draw_rect(Rect2(tp + Vector2(-5, -42), Vector2(10, 20)), Color("#7b828c"), false, 1.0)
		draw_circle(tp + Vector2(0, -37), 2.2, Color("#ff3b30") if st == "red" else Color("#4a1916"))
		draw_circle(tp + Vector2(0, -32), 2.2, Color("#ffcc00") if st == "yellow" else Color("#4d3e12"))
		draw_circle(tp + Vector2(0, -27), 2.2, Color("#34c759") if st == "green" else Color("#144220"))


func draw_castle_ledger_and_assassin(t: float):
	if not bool(confidential_economic_ledger.get("stolen", false)) and view_rect.grow(80).has_point(castle_ledger_pos):
		var pulse = 0.75 + 0.25 * sin(t * 5.0)
		draw_oval(castle_ledger_pos + Vector2(0, 4), Vector2(12, 5), Color(0, 0, 0, 0.35))
		draw_rect(Rect2(castle_ledger_pos + Vector2(-7, -5), Vector2(14, 10)), Color("#7d2229"))
		draw_rect(Rect2(castle_ledger_pos + Vector2(-7, -5), Vector2(14, 10)), Color(1.0, 0.82, 0.32, pulse), false, 1.5)
		draw_line(castle_ledger_pos + Vector2(0, -5), castle_ledger_pos + Vector2(0, 5), Color("#f2ca63"), 1.2)
		draw_string(ThemeDB.fallback_font, castle_ledger_pos + Vector2(-24, -10), "LEDGER", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#ffe48f"))

	if not ledger_assassin.is_empty() and bool(ledger_assassin.get("active", false)):
		var apos: Vector2 = ledger_assassin["pos"]
		if view_rect.grow(60).has_point(apos):
			draw_assassin(apos, ledger_assassin.get("facing", Vector2.LEFT), true, false, float(ledger_assassin.get("anim", 0.0)))
			draw_string(ThemeDB.fallback_font, apos + Vector2(-26, -26), "THIEF", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#ff8a75"))
