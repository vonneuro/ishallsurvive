extends Node2D
## Wall-mounted exhibits, lab benches and an open rear loading bay.
var city_width := 5600.0
var poster_mounts: Array[Vector2] = []
var exit_x := 4920.0

func align_exit(at: float) -> void:
	exit_x = at
	queue_redraw()
const PERIODS := [
	"H . . . . . . . . . . . . . . . . He",
	"Li Be . . . . . . . . . . B C N O F Ne",
	"Na Mg . . . . . . . . . . Al Si P S Cl Ar",
	"K Ca Sc Ti V Cr Mn Fe Co Ni Cu Zn Ga Ge As Se Br Kr",
	"Rb Sr Y Zr Nb Mo Tc Ru Rh Pd Ag Cd In Sn Sb Te I Xe",
	"Cs Ba * Hf Ta W Re Os Ir Pt Au Hg Tl Pb Bi Po At Rn",
	"Fr Ra ** Rf Db Sg Bh Hs Mt Ds Rg Cn Nh Fl Mc Lv Ts Og",
	". . La Ce Pr Nd Pm Sm Eu Gd Tb Dy Ho Er Tm Yb Lu .",
	". . Ac Th Pa U Np Pu Am Cm Bk Cf Es Fm Md No Lr ."]

func configure(width: float, _level: int, _colors: Dictionary, _moon: Vector2, _hints: Array, _surfaces: Array) -> void:
	city_width = width
	z_index = -20

func _draw() -> void:
	draw_rect(Rect2(-100, -300, city_width + 200, 1000), Color("15272e"))
	draw_rect(Rect2(0, 100, 4650, 450), Color("53635f"))
	draw_rect(Rect2(0, 382, 4650, 168), Color("354c4d"))
	for x in range(0, 4650, 80):
		for y in range(100, 550, 56):
			draw_rect(Rect2(x + 1, y + 1, 78, 54), Color("81918a") if (x / 80 + y / 56) % 11 == 0 else Color("5b6e68"), false, 1)
	for x in range(0, 4650, 420):
		draw_rect(Rect2(x, 116, 14, 434), Color("293f43"))
		draw_rect(Rect2(x + 4, 118, 3, 431), Color("758680"))
		draw_rect(Rect2(x + 80, 132, 230, 14), Color("25373c"))
		draw_rect(Rect2(x + 90, 135, 210, 6), Color("cfdfbc"))
		draw_colored_polygon(PackedVector2Array([Vector2(x + 85, 148), Vector2(x + 320, 148), Vector2(x + 380, 530), Vector2(x + 30, 530)]), Color(.78, .91, .79, .045))
	draw_rect(Rect2(0, 100, 4650, 18), Color("182c33"))
	for y in [176, 190]:
		draw_line(Vector2(0, y), Vector2(4650, y), Color("263e43"), 9)
		draw_line(Vector2(0, y - 2), Vector2(4650, y - 2), Color("8b9b91"), 2)
	for room in range(4):
		var x := room * 1270.0
		draw_poster_frame(Vector2(x + 440, 315))
		if room < 3:
			draw_table(Vector2(x + 670, 230))
		draw_bench(Vector2(x + 555, 482), room)
		draw_cabinet(Vector2(x + 90, 268))
		draw_string(ThemeDB.fallback_font, Vector2(x + 225, 226), ["MATERIALS LAB", "NEURAL SYSTEMS", "ANALOG COMPUTING", "ACCOUNTS / STORES"][room], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("d4dfcd"))
	# The fourth bay ends at the exterior wall, before the parked vehicle.
	draw_rect(Rect2(4650, 100, 950, 450), Color("1b2e37"))
	for x in range(4660, 5600, 120):
		draw_rect(Rect2(x, 170, 80, 270), Color("233942"))
		draw_rect(Rect2(x + 8, 187, 64, 32), Color("365057"))
	draw_rect(Rect2(4650, 100, 950, 80), Color("121f27"))
	draw_rect(Rect2(4645, 170, 28, 380), Color("80908b"))
	draw_rect(Rect2(4655, 180, 8, 370), Color("344d52"))
	draw_rect(Rect2(4673, 180, 927, 9), Color("5d787b"))
	draw_string(ThemeDB.fallback_font, Vector2(4965, 233), "REAR EXIT / LOADING BAY", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("b9d4cf"))
	for x in range(4770, 5500, 90):
		draw_line(Vector2(x, 547), Vector2(x + 35, 535), Color("9a9868"), 3)
	# The loading-bay gate sits in a structural service-door surround.
	draw_rect(Rect2(exit_x - 28, 374, 126, 176), Color("101f27"))
	draw_rect(Rect2(exit_x - 28, 374, 14, 176), Color("80908b"))
	draw_rect(Rect2(exit_x + 84, 374, 14, 176), Color("536d71"))
	draw_rect(Rect2(exit_x - 28, 374, 126, 12), Color("9aaba7"))
	draw_rect(Rect2(0, 535, 4650, 15), Color("1a3038"))

func draw_poster_frame(center: Vector2) -> void:
	draw_rect(Rect2(center - Vector2(73, 106), Vector2(146, 212)), Color("132a30"))
	draw_rect(Rect2(center - Vector2(71, 104), Vector2(142, 208)), Color("9ba495"), false, 2)

func draw_table(at: Vector2) -> void:
	draw_rect(Rect2(at - Vector2(8, 28), Vector2(385, 205)), Color("213d41"))
	draw_rect(Rect2(at - Vector2(8, 28), Vector2(385, 205)), Color("9eafa0"), false, 2)
	draw_string(ThemeDB.fallback_font, at + Vector2(4, -8), "PERIODIC TABLE OF THE ELEMENTS", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("e1e6c7"))
	for row in range(PERIODS.size()):
		var symbols: PackedStringArray = PERIODS[row].split(" ")
		for column in range(symbols.size()):
			var symbol: String = symbols[column]
			if symbol == ".":
				continue
			var pos := at + Vector2(column * 20.5, row * 18.5)
			var color := Color("497f86") if column < 2 else (Color("9c8861") if column < 12 else Color("668968"))
			if row > 6:
				color = Color("8b7183")
			draw_rect(Rect2(pos, Vector2(19, 17)), color)
			draw_string(ThemeDB.fallback_font, pos + Vector2(2, 12), symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("f1ecd6"))

func draw_bench(at: Vector2, variant: int) -> void:
	draw_rect(Rect2(at, Vector2(430, 68)), Color("263f45"))
	draw_rect(Rect2(at, Vector2(430, 8)), Color("b5bab0"))
	for x in range(10, 410, 100):
		draw_rect(Rect2(at + Vector2(x, 16), Vector2(90, 46)), Color("576d6b"))
		draw_line(at + Vector2(x + 35, 24), at + Vector2(x + 58, 24), Color("c7cbbb"), 3)
	draw_rect(Rect2(at + Vector2(140, -55), Vector2(97, 51)), Color("142c34"))
	draw_rect(Rect2(at + Vector2(147, -49), Vector2(83, 38)), Color("30585a"))
	for index in range(9):
		var point := at + Vector2(154 + index * 8, -29 + sin(index * 1.4 + variant) * 12)
		draw_circle(point, 1.5, Color("7ce0b8"))
	for x in [30, 75, 280, 325, 370]:
		var p := at + Vector2(x, -1)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-12, -3), p + Vector2(-12, -17), p + Vector2(-4, -30), p + Vector2(-4, -38), p + Vector2(4, -38), p + Vector2(4, -30), p + Vector2(12, -17), p + Vector2(12, -3)]), Color(.56, .8, .76, .32))
		draw_rect(Rect2(p + Vector2(-9, -15), Vector2(18, 11)), Color("5da895") if variant % 2 == 0 else Color("ac9567"))
		draw_line(p + Vector2(-4, -37), p + Vector2(4, -37), Color("b0d5c9"), 2)

func draw_cabinet(at: Vector2) -> void:
	draw_rect(Rect2(at, Vector2(114, 270)), Color("2f494e"))
	draw_rect(Rect2(at + Vector2(7, 8), Vector2(100, 168)), Color("66837d"))
	for row in range(4):
		for column in range(4):
			draw_rect(Rect2(at + Vector2(16 + column * 23, 29 + row * 37), Vector2(10, 24)), Color("bdc7b1"))
			draw_rect(Rect2(at + Vector2(16 + column * 23, 26 + row * 37), Vector2(10, 4)), Color("39645e"))
		draw_line(at + Vector2(9, 54 + row * 37), at + Vector2(104, 54 + row * 37), Color("2b474b"), 3)
	draw_rect(Rect2(at + Vector2(10, 190), Vector2(94, 70)), Color("71837a"))
	draw_line(at + Vector2(47, 202), at + Vector2(69, 202), Color("c4c9b7"), 3)
