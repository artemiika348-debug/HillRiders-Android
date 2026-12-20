extends Node2D

const SAVE_PATH = "user://hillriders.save"
const VEHICLES = [
	{"name":"JEEP","price":0,"power":1.0,"grip":1.0,"fuel":1.0,"color":Color("#e9a23b")},
	{"name":"SPORT","price":500,"power":1.25,"grip":0.85,"fuel":0.9,"color":Color("#ed4b4b")},
	{"name":"MONSTER","price":900,"power":1.4,"grip":1.3,"fuel":1.1,"color":Color("#5abf68")},
	{"name":"BIKE","price":1300,"power":1.1,"grip":0.75,"fuel":1.2,"color":Color("#48a9dc")},
	{"name":"RACER","price":2000,"power":1.65,"grip":1.0,"fuel":0.85,"color":Color("#b28ae8")}
]
const MAPS = ["GREEN HILLS","DESERT RUN","SNOW PEAKS","MOON BASE","VOLCANO"]
const MAP_COLORS = [Color("#78bd58"),Color("#d9a34f"),Color("#d9efff"),Color("#747b9c"),Color("#d75a39")]

var mode = "menu"
var vehicle_index = 0
var map_index = 0
var coins = 0
var best_distance = 0.0
var upgrades = [0,0,0,0,0]
var unlocked = [true,false,false,false,false]
var distance = 0.0
var run_coins = 0
var fuel = 100.0
var speed = 0.0
var car_x = 180.0
var car_y = 300.0
var car_vy = 0.0
var car_angle = 0.0
var angular_velocity = 0.0
var driver_lean = 0.0
var driver_lean_velocity = 0.0
var camera_x = 0.0
var airborne = false
var crashed = false
var touch_accel = false
var touch_brake = false
var terrain_points: Array[Vector2] = []
var pickups: Array[Vector2] = []
var particles: Array[Vector2] = []
var rng = RandomNumberGenerator.new()
var message = ""

func _ready() -> void:
	rng.randomize()
	load_game()
	generate_world()
	set_process(true)
	set_physics_process(true)

func generate_world() -> void:
	terrain_points.clear()
	pickups.clear()
	for i in range(500):
		var x = float(i) * 90.0
		var h = 390.0 + sin(x * 0.006) * 55.0 + sin(x * 0.017) * 24.0 + sin(x * 0.002) * 40.0
		terrain_points.append(Vector2(x, h))
		if i > 2 and i % 5 == 0:
			pickups.append(Vector2(x + 25.0, h - 65.0 - rng.randf_range(0, 25)))
		if i > 3 and i % 47 == 0:
			pickups.append(Vector2(x + 25.0, h - 115.0))

func ground_y(x: float) -> float:
	var idx = clampi(int(x / 90.0), 0, terrain_points.size() - 2)
	var a = terrain_points[idx]
	var b = terrain_points[idx + 1]
	return lerpf(a.y, b.y, clampf((x - a.x) / 90.0, 0.0, 1.0))

func _physics_process(delta: float) -> void:
	if mode != "play" or crashed:
		return
	var accel = Input.is_action_pressed("accelerate") or touch_accel
	var brake = Input.is_action_pressed("brake") or touch_brake
	var vehicle = VEHICLES[vehicle_index]
	var power = float(vehicle.power) * (1.0 + upgrades[0] * 0.18)
	if accel and fuel > 0.0:
		speed += 270.0 * power * delta
		fuel -= (2.1 / float(vehicle.fuel)) * delta
	elif brake:
		speed -= 420.0 * delta
	else:
		speed = move_toward(speed, 80.0, 35.0 * delta)
	speed = clampf(speed, -70.0, 560.0 + upgrades[0] * 25.0)
	distance = maxf(distance, (car_x - 180.0) / 10.0)
	car_x += speed * delta
	var target_ground = ground_y(car_x + 12.0) - 30.0 - upgrades[1] * 2.0
	var old_y = car_y
	car_vy += 950.0 * delta
	car_y += car_vy * delta
	if car_y >= target_ground:
		if airborne and absf(car_angle) > 1.05 and speed > 120.0:
			crash()
			return
		car_y = target_ground
		car_vy = 0.0
		airborne = false
		var slope = atan2(ground_y(car_x + 45.0) - ground_y(car_x - 35.0), 80.0)
		car_angle = lerp_angle(car_angle, slope, delta * (4.0 + upgrades[1]))
		angular_velocity = 0.0
	else:
		airborne = true
		if accel:
			angular_velocity += 1.4 * delta
		if brake:
			angular_velocity -= 1.4 * delta
		car_angle += angular_velocity * delta
		car_angle = wrapf(car_angle, -PI, PI)
	# The driver reacts to chassis pitch, landing jolts and rough terrain.
	var lean_target = clampf(-car_angle * 0.58 - angular_velocity * 0.28 - car_vy * 0.00075, -0.62, 0.62)
	var lean_accel = (lean_target - driver_lean) * 24.0 - driver_lean_velocity * 7.5
	driver_lean_velocity += lean_accel * delta
	driver_lean += driver_lean_velocity * delta
	camera_x = lerpf(camera_x, car_x - 260.0, delta * 3.0)
	for i in range(pickups.size() - 1, -1, -1):
		if pickups[i].distance_to(Vector2(car_x, car_y)) < 48.0:
			run_coins += 10
			pickups.remove_at(i)
	if fuel <= 0.0:
		finish_run()
	if car_y > 650.0:
		crash()
	queue_redraw()

func crash() -> void:
	crashed = true
	message = "CRASH!"
	finish_run()

func finish_run() -> void:
	if mode != "play":
		return
	coins += run_coins
	best_distance = maxf(best_distance, distance)
	save_game()
	mode = "result"
	queue_redraw()

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var size = get_viewport_rect().size
	var sky = [Color("#8ed5fa"),Color("#f4c47d"),Color("#b9d8e9"),Color("#858ba9"),Color("#ff9a67")][map_index]
	draw_rect(Rect2(Vector2.ZERO, size), sky)
	var far_color = MAP_COLORS[map_index].darkened(0.25)
	for i in range(8):
		var px = fposmod(float(i) * 190.0 - camera_x * 0.25, size.x + 190.0) - 95.0
		draw_colored_polygon(PackedVector2Array([Vector2(px, 350),Vector2(px+95,180 + sin(float(i))*35),Vector2(px+210,350)]), far_color)
	var base = int(camera_x / 90.0)
	var pts = PackedVector2Array()
	pts.append(Vector2(-20, size.y + 100))
	for i in range(terrain_points.size()):
		var p = terrain_points[i]
		var sx = p.x - camera_x
		if sx > -30 and sx < size.x + 30:
			pts.append(Vector2(sx, p.y))
	pts.append(Vector2(size.x + 30, size.y + 100))
	draw_colored_polygon(pts, MAP_COLORS[map_index])
	for i in range(terrain_points.size()-1):
		var a = terrain_points[i]
		var b = terrain_points[i+1]
		if b.x-camera_x < -20 or a.x-camera_x > size.x+20: continue
		draw_line(Vector2(a.x-camera_x,a.y),Vector2(b.x-camera_x,b.y),Color("#584b38"),5)
	for p in pickups:
		var q = Vector2(p.x-camera_x,p.y)
		if q.x > -20 and q.x < size.x+20:
			draw_circle(q,11,Color("#ffdf43"))
			draw_circle(q,6,Color("#fff4a8"))
	draw_vehicle(Vector2(car_x-camera_x,car_y),car_angle)
	if mode == "menu":
		draw_menu(size)
	elif mode == "garage":
		draw_garage(size)
	elif mode == "play":
		draw_hud(size)
		draw_controls(size)
	elif mode == "result":
		draw_result(size)

func draw_vehicle(pos: Vector2, angle: float) -> void:
	var c = VEHICLES[vehicle_index].color
	var body = Transform2D(angle, pos)
	draw_set_transform(pos, angle)
	draw_rect(Rect2(-39,-22,78,27),c)
	draw_rect(Rect2(-19,-39,36,22),c.lightened(0.18))
	# A little helmeted driver sits in the cabin. His upper body lags behind
	# the car body, then swings back when the suspension hits a bump.
	draw_set_transform(Vector2(0.0, driver_lean * 13.0), driver_lean * 0.42)
	draw_colored_polygon(PackedVector2Array([Vector2(-9,-25),Vector2(-6,-34),Vector2(5,-34),Vector2(9,-24),Vector2(7,-14),Vector2(-7,-14)]), Color("#263b50"))
	draw_line(Vector2(-6,-22),Vector2(7,-25),Color("#e9b18a"),4.0)
	draw_circle(Vector2(-1,-35),8.0,Color("#f0bd91"))
	draw_arc(Vector2(-1,-36),8.0,PI,TAU,16,Color("#202b39"),5.0)
	draw_line(Vector2(-7,-40),Vector2(5,-40),Color("#f4d45e"),3.0)
	draw_set_transform(pos, angle)
	draw_rect(Rect2(-13,-36,23,14),Color("#bce8f5",0.58))
	draw_circle(Vector2(-25,7),14,Color("#252a32"))
	draw_circle(Vector2(25,7),14,Color("#252a32"))
	draw_circle(Vector2(-25,7),6,Color("#c6cbd0"))
	draw_circle(Vector2(25,7),6,Color("#c6cbd0"))
	draw_set_transform(Vector2.ZERO)
	
func panel(rect: Rect2, color := Color(0.05,0.08,0.12,0.82)) -> void:
	draw_rect(rect,color,true,16.0)

func draw_text_center(text: String, y: float, size: int, color := Color.WHITE) -> void:
	var font = ThemeDB.fallback_font
	var width = font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	draw_string(font,Vector2((get_viewport_rect().size.x-width)/2.0,y),text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func draw_menu(size: Vector2) -> void:
	panel(Rect2(150,65,size.x-300,size.y-130))
	draw_text_center("HILL RIDERS",145,54,Color("#ffe16b"))
	draw_text_center("OFF-ROAD ADVENTURE",180,20)
	draw_text_center("5 VEHICLES  •  5 WORLDS  •  UPGRADES",220,17)
	button_draw(Rect2(350,265,260,62),"START RIDE")
	button_draw(Rect2(350,340,260,55),"GARAGE")
	button_draw(Rect2(350,407,260,48),"MAP: "+MAPS[map_index])
	draw_string(ThemeDB.fallback_font,Vector2(35,42),"COINS: "+str(coins),HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("#ffe16b"))
	draw_string(ThemeDB.fallback_font,Vector2(35,72),"BEST: "+str(int(best_distance))+" m",HORIZONTAL_ALIGNMENT_LEFT,-1,18)

func draw_garage(size: Vector2) -> void:
	panel(Rect2(75,35,size.x-150,size.y-70))
	draw_text_center("GARAGE",85,38,Color("#ffe16b"))
	draw_text_center(VEHICLES[vehicle_index].name,160,30)
	draw_vehicle(Vector2(size.x/2,235),-0.08)
	draw_text_center("ENGINE  "+str(upgrades[0])+"/5     SUSPENSION  "+str(upgrades[1])+"/5",315,17)
	draw_text_center("WHEELS  "+str(upgrades[2])+"/5   FUEL TANK  "+str(upgrades[3])+"/5",342,17)
	draw_text_center("ARMOR  "+str(upgrades[4])+"/5",369,17)
	button_draw(Rect2(110,410,150,55),"< PREV")
	button_draw(Rect2(285,410,175,55),"BUY / SELECT")
	button_draw(Rect2(485,410,150,55),"UPGRADE")
	button_draw(Rect2(670,410,150,55),"NEXT >")
	button_draw(Rect2(350,475,260,45),"BACK")
	draw_string(ThemeDB.fallback_font,Vector2(100,115),"COINS: "+str(coins),HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("#ffe16b"))

func draw_hud(size: Vector2) -> void:
	panel(Rect2(18,15,250,92))
	draw_string(ThemeDB.fallback_font,Vector2(34,45),"DIST: "+str(int(distance))+" m",HORIZONTAL_ALIGNMENT_LEFT,-1,21)
	draw_string(ThemeDB.fallback_font,Vector2(34,75),"COINS: "+str(run_coins)+"   FUEL",HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("#ffe16b"))
	draw_rect(Rect2(150,60,95,13),Color("#543b36"))
	draw_rect(Rect2(150,60,95.0*maxf(0,fuel)/100.0,13),Color("#79df76"))
	draw_string(ThemeDB.fallback_font,Vector2(size.x-190,40),"SPEED "+str(int(speed/3.6))+" km/h",HORIZONTAL_ALIGNMENT_LEFT,-1,20)
	button_draw(Rect2(18, size.y-72,90,54),"MENU")
func draw_controls(size: Vector2) -> void:
	button_draw(Rect2(size.x-220,size.y-100,92,76),"BRAKE")
	button_draw(Rect2(size.x-112,size.y-100,92,76),"GAS")
func draw_result(size: Vector2) -> void:
	panel(Rect2(220,95,size.x-440,size.y-190))
	draw_text_center(message if message != "" else "RIDE COMPLETE",175,38,Color("#ffe16b"))
	draw_text_center("DISTANCE: "+str(int(distance))+" m",230,25)
	draw_text_center("COINS EARNED: "+str(run_coins),270,23)
	button_draw(Rect2(350,325,260,55),"TRY AGAIN")
	button_draw(Rect2(350,390,260,50),"MAIN MENU")
func button_draw(r: Rect2, label: String) -> void:
	draw_rect(r,Color("#263b50"),true,12)
	draw_rect(r,Color("#8fc7e8"),false,12,2)
	var fs=20
	var w=ThemeDB.fallback_font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
	draw_string(ThemeDB.fallback_font,Vector2(r.position.x+(r.size.x-w)/2,r.position.y+r.size.y/2+7),label,HORIZONTAL_ALIGNMENT_LEFT,-1,fs)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		handle_touch(event.position,event.pressed)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		handle_touch(event.position,event.pressed)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if mode == "play": finish_run()
		else: mode = "menu"

func handle_touch(p: Vector2, pressed: bool) -> void:
	if mode == "play":
		var w=get_viewport_rect().size.x
		if p.x > w-230 and p.y > 390:
			touch_brake = pressed and p.x < w-115
			touch_accel = pressed and p.x >= w-115
			return
		if pressed and p.x < 115 and p.y > 390: finish_run()
		return
	if not pressed: return
	if mode == "menu":
		if Rect2(330,250,300,80).has_point(p):
			start_run()
		elif Rect2(330,330,300,65).has_point(p):
			mode="garage"
		elif Rect2(330,400,300,65).has_point(p):
			map_index=(map_index+1)%MAPS.size()
	elif mode == "garage":
		if Rect2(90,395,180,80).has_point(p): vehicle_index=(vehicle_index+VEHICLES.size()-1)%VEHICLES.size()
		elif Rect2(650,395,180,80).has_point(p): vehicle_index=(vehicle_index+1)%VEHICLES.size()
		elif Rect2(270,395,200,80).has_point(p):
			var price=int(VEHICLES[vehicle_index].price)
			if not unlocked[vehicle_index] and coins>=price:
				coins-=price
				unlocked[vehicle_index]=true
			if unlocked[vehicle_index]: save_game()
		elif Rect2(470,395,180,80).has_point(p):
			for i in range(5):
				if upgrades[i]<5 and coins>=100*(upgrades[i]+1):
					coins-=100*(upgrades[i]+1)
					upgrades[i]+=1
					save_game()
					break
		elif p.y>465: mode="menu"
	elif mode == "result":
		if p.y>310 and p.y<385: start_run()
		elif p.y>=385: mode="menu"
	queue_redraw()

func start_run() -> void:
	mode="play"
	distance=0
	run_coins=0
	fuel=100.0+upgrades[3]*18
	speed=0
	car_x=180
	car_y=ground_y(car_x)-30
	car_vy=0
	car_angle=0
	angular_velocity=0
	driver_lean=0.0
	driver_lean_velocity=0.0
	airborne=false
	crashed=false
	message=""
	generate_world()

func save_game() -> void:
	var f=FileAccess.open(SAVE_PATH,FileAccess.WRITE)
	if f:
		f.store_var({"coins":coins,"best":best_distance,"upgrades":upgrades,"unlocked":unlocked,"vehicle":vehicle_index,"map":map_index})

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var data = file.get_var()
	if typeof(data) != TYPE_DICTIONARY:
		return
	coins = maxi(0, int(data.get("coins", 0)))
	best_distance = maxf(0.0, float(data.get("best", 0.0)))
	var saved_upgrades = data.get("upgrades", upgrades)
	if saved_upgrades is Array and saved_upgrades.size() == upgrades.size():
		for i in range(upgrades.size()):
			upgrades[i] = clampi(int(saved_upgrades[i]), 0, 5)
	var saved_unlocked = data.get("unlocked", unlocked)
	if saved_unlocked is Array and saved_unlocked.size() == unlocked.size():
		for i in range(unlocked.size()):
			unlocked[i] = bool(saved_unlocked[i])
	unlocked[0] = true
	vehicle_index = clampi(int(data.get("vehicle", 0)), 0, VEHICLES.size() - 1)
	map_index = clampi(int(data.get("map", 0)), 0, MAPS.size() - 1)
	if not unlocked[vehicle_index]:
		vehicle_index = 0
