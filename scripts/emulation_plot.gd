extends Control
signal neuron_selected(index: int)
## Small bounded plots. All values come from the selected enemy's diagnostics.
var values: Array = []
var rows: Array = []
var minimum := 0.0
var maximum := 1.0
var kind := "bars"
var selected_index := 0
const INK := Color("65f5cb")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size.y = 82

func update_plot(next_kind: String, data: Array, low: float, high: float) -> void:
	kind = next_kind
	values = data
	minimum = low
	maximum = maxf(low + .001, high)
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if kind == "bars" and not values.is_empty() and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		selected_index = clampi(int((event.position.x - 30) / maxf(size.x - 36, 1) * values.size()), 0, values.size() - 1)
		neuron_selected.emit(selected_index)
		queue_redraw()

func _draw() -> void:
	var area := Rect2(30, 4, maxf(size.x - 36, 1), maxf(size.y - 20, 1))
	draw_rect(area, Color("0a141c"))
	var font := ThemeDB.fallback_font
	if kind == "raster":
		draw_string(font, Vector2(0, 13), "N1", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, INK)
		draw_string(font, Vector2(0, area.end.y), "N24", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, INK)
		for x in range(rows.size()):
			var spikes: Array = rows[x]
			for y in range(mini(spikes.size(), 24)):
				var count := float(spikes[y])
				if is_finite(count) and count > 0:
					var cell := Rect2(area.position + Vector2(x * area.size.x / 96, y * area.size.y / 24), Vector2(maxf(1, area.size.x / 96 - 1), maxf(1, area.size.y / 24)))
					draw_rect(cell, Color(INK, clampf(count / 10.0, .15, 1)))
	else:
		draw_string(font, Vector2(0, 13), "%.2f" % maximum, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, INK)
		draw_string(font, Vector2(0, area.end.y), "%.2f" % minimum, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, INK)
		var points := PackedVector2Array()
		for i in range(values.size()):
			var value := float(values[i])
			if not is_finite(value):
				continue
			var fraction := clampf((value - minimum) / (maximum - minimum), 0, 1)
			var x: float = area.position.x + (i + .5) * area.size.x / maxf(1, values.size())
			var y: float = area.end.y - fraction * area.size.y
			if kind == "bars":
				draw_rect(Rect2(x - area.size.x / values.size() * .35, y, area.size.x / values.size() * .7, maxf(1, area.end.y - y)), INK)
				if i == selected_index:
					draw_circle(Vector2(x, area.end.y + 5), 2, Color.WHITE)
			else:
				points.append(Vector2(x, y))
		if points.size() > 1:
			if kind == "steps":
				for i in range(1, points.size()):
					draw_line(points[i - 1], Vector2(points[i].x, points[i - 1].y), INK, 1.5)
					draw_line(Vector2(points[i].x, points[i - 1].y), points[i], INK, 1.5)
			else:
				draw_polyline(points, INK, 1.5, true)
		elif points.size() == 1:
			draw_circle(points[0], 2, INK)
	if values.is_empty() and (kind != "raster" or rows.is_empty()):
		draw_string(font, area.position + Vector2(12, 30), "Waiting for measurements", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("a1afb8"))
