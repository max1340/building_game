class_name GameHUD
extends CanvasLayer

signal building_selected(building_id: String)
signal assembler_recipe_selected(pos: Vector2i, recipe_id: String)
signal machine_interact_requested(pos: Vector2i)
signal new_run_requested()

var _sim: FactorySim
var _assets: ProceduralAssets

var _suit_bar: ProgressBar
var _suit_label: Label
var _power_bar: ProgressBar
var _power_label: Label
var _timer_label: Label
var _obj_a_label: Label
var _obj_b_label: Label
var _obj_v_label: Label
var _toast_label: Label
var _toast_timer: float = 0.0

var _item_labels: Dictionary = {}
var _slot_buttons: Dictionary = {}
var _hands_button: Button
var _selected_building: String = ""

var _inspector_panel: PanelContainer
var _inspector_title: Label
var _inspector_body: Label
var _inspector_recipes_box: VBoxContainer
var _inspector_pos: Vector2i = Vector2i(-1, -1)

var _victory_panel: PanelContainer
var _victory_time_label: Label
var _victory_dismissed: bool = false


func setup(p_sim: FactorySim, p_assets: ProceduralAssets) -> void:
	_sim = p_sim
	_assets = p_assets
	_victory_dismissed = false
	_build_ui()
	update_hud(100.0, 0.0, 0.0, true, false)


func _make_panel_style(bg: Color, border: Color, border_w: int = 1, radius: int = 4) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_right = border_w
	sb.border_width_top = border_w
	sb.border_width_bottom = border_w
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _make_bar_style(col: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = col
	sb.corner_radius_top_left = 2
	sb.corner_radius_top_right = 2
	sb.corner_radius_bottom_left = 2
	sb.corner_radius_bottom_right = 2
	return sb


func _clear_ui() -> void:
	for ch: Node in get_children():
		ch.queue_free()
	_item_labels.clear()
	_slot_buttons.clear()


func _build_ui() -> void:
	_clear_ui()

	# Root margin
	var root_ctrl: Control = Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_ctrl)

	# 1. Top-Left Status Panel
	var tl_panel: PanelContainer = PanelContainer.new()
	tl_panel.position = Vector2(12, 12)
	tl_panel.custom_minimum_size = Vector2(290, 0)
	tl_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#1A1E22", 0.90), Color("#3A4149")))
	root_ctrl.add_child(tl_panel)

	var tl_vbox: VBoxContainer = VBoxContainer.new()
	tl_vbox.add_theme_constant_override("separation", 5)
	tl_panel.add_child(tl_vbox)

	# Header + timer
	var hdr: HBoxContainer = HBoxContainer.new()
	tl_vbox.add_child(hdr)
	var title_lbl: Label = Label.new()
	title_lbl.text = "КОСТЮМ И СЕТЬ"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.add_theme_color_override("font_color", Color("#9EA7B0"))
	hdr.add_child(title_lbl)

	_timer_label = Label.new()
	_timer_label.text = "00:00"
	_timer_label.add_theme_font_size_override("font_size", 12)
	_timer_label.add_theme_color_override("font_color", Color("#FFCF87"))
	hdr.add_child(_timer_label)

	# Suit bar
	_suit_label = Label.new()
	_suit_label.add_theme_font_size_override("font_size", 12)
	_suit_label.add_theme_color_override("font_color", Color("#E4E8EC"))
	tl_vbox.add_child(_suit_label)

	_suit_bar = ProgressBar.new()
	_suit_bar.max_value = 100.0
	_suit_bar.show_percentage = false
	_suit_bar.custom_minimum_size = Vector2(0, 10)
	_suit_bar.add_theme_stylebox_override("background", _make_bar_style(Color("#111417")))
	_suit_bar.add_theme_stylebox_override("fill", _make_bar_style(Color("#D49B3B")))
	tl_vbox.add_child(_suit_bar)

	# Power bar
	_power_label = Label.new()
	_power_label.add_theme_font_size_override("font_size", 12)
	_power_label.add_theme_color_override("font_color", Color("#E4E8EC"))
	tl_vbox.add_child(_power_label)

	_power_bar = ProgressBar.new()
	_power_bar.max_value = 100.0
	_power_bar.show_percentage = false
	_power_bar.custom_minimum_size = Vector2(0, 8)
	_power_bar.add_theme_stylebox_override("background", _make_bar_style(Color("#111417")))
	_power_bar.add_theme_stylebox_override("fill", _make_bar_style(Color("#74B87A")))
	tl_vbox.add_child(_power_bar)

	var sep: HSeparator = HSeparator.new()
	tl_vbox.add_child(sep)

	var obj_hdr: Label = Label.new()
	obj_hdr.text = "ЦЕЛИ КОМПЛЕКСА"
	obj_hdr.add_theme_font_size_override("font_size", 11)
	obj_hdr.add_theme_color_override("font_color", Color("#8F98A2"))
	tl_vbox.add_child(obj_hdr)

	_obj_a_label = Label.new()
	_obj_a_label.add_theme_font_size_override("font_size", 11)
	tl_vbox.add_child(_obj_a_label)

	_obj_b_label = Label.new()
	_obj_b_label.add_theme_font_size_override("font_size", 11)
	tl_vbox.add_child(_obj_b_label)

	_obj_v_label = Label.new()
	_obj_v_label.add_theme_font_size_override("font_size", 11)
	tl_vbox.add_child(_obj_v_label)

	# 2. Top-Right Toast Banner
	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_toast_label.offset_left = -430
	_toast_label.offset_right = -14
	_toast_label.offset_top = 14
	_toast_label.offset_bottom = 44
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_toast_label.add_theme_font_size_override("font_size", 13)
	_toast_label.add_theme_color_override("font_color", Color("#FFCF87"))
	_toast_label.visible = false
	root_ctrl.add_child(_toast_label)

	# 3. Bottom Dock: Backpack strip + Building hotbar
	var bottom_anchor: VBoxContainer = VBoxContainer.new()
	bottom_anchor.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_anchor.offset_top = -114
	bottom_anchor.offset_bottom = -8
	bottom_anchor.offset_left = 12
	bottom_anchor.offset_right = -12
	bottom_anchor.alignment = BoxContainer.ALIGNMENT_END
	bottom_anchor.add_theme_constant_override("separation", 6)
	bottom_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(bottom_anchor)

	# Backpack inventory strip
	var inv_center: HBoxContainer = HBoxContainer.new()
	inv_center.alignment = BoxContainer.ALIGNMENT_CENTER
	inv_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_anchor.add_child(inv_center)

	var inv_panel: PanelContainer = PanelContainer.new()
	inv_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#1A1E22", 0.90), Color("#343B42"), 1, 4))
	inv_center.add_child(inv_panel)

	var inv_row: HBoxContainer = HBoxContainer.new()
	inv_row.add_theme_constant_override("separation", 10)
	inv_panel.add_child(inv_row)

	for item_id: String in Recipes.ITEM_ORDER:
		var cell: HBoxContainer = HBoxContainer.new()
		cell.add_theme_constant_override("separation", 3)
		cell.tooltip_text = Recipes.get_item_name(item_id)
		inv_row.add_child(cell)

		var icon_rect: TextureRect = TextureRect.new()
		var tex_var: Variant = _assets.item_textures.get(item_id, null)
		if tex_var is Texture2D:
			icon_rect.texture = tex_var
		icon_rect.custom_minimum_size = Vector2(16, 16)
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		cell.add_child(icon_rect)

		var cnt_lbl: Label = Label.new()
		cnt_lbl.text = "%s:0" % Recipes.get_item_short(item_id)
		cnt_lbl.add_theme_font_size_override("font_size", 11)
		cnt_lbl.add_theme_color_override("font_color", Color("#D2D7DC"))
		cell.add_child(cnt_lbl)
		_item_labels[item_id] = cnt_lbl

	# Building hotbar row
	var bar_center: HBoxContainer = HBoxContainer.new()
	bar_center.alignment = BoxContainer.ALIGNMENT_CENTER
	bar_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_anchor.add_child(bar_center)

	var hotbar_panel: PanelContainer = PanelContainer.new()
	hotbar_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#1A1E22", 0.94), Color("#3E464F"), 1, 4))
	bar_center.add_child(hotbar_panel)

	var hotbar_row: HBoxContainer = HBoxContainer.new()
	hotbar_row.add_theme_constant_override("separation", 5)
	hotbar_panel.add_child(hotbar_row)

	_hands_button = Button.new()
	_hands_button.text = "[Q]\nРуки"
	_hands_button.custom_minimum_size = Vector2(64, 54)
	_hands_button.add_theme_font_size_override("font_size", 11)
	_hands_button.pressed.connect(func() -> void:
		select_building("")
	)
	hotbar_row.add_child(_hands_button)

	for bid: String in Recipes.BUILDING_ORDER:
		var bdef: Dictionary = Recipes.get_building_def(bid)
		var slot: int = int(bdef.get("slot", 0))
		var bname: String = String(bdef.get("name", bid))
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(92, 54)
		btn.add_theme_font_size_override("font_size", 10)
		var btex_var: Variant = _assets.building_icons.get(bid, null)
		if btex_var is Texture2D:
			btn.icon = btex_var
			btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "[%d] %s" % [slot, bname]
		btn.pressed.connect(func() -> void:
			select_building(bid)
		)
		hotbar_row.add_child(btn)
		_slot_buttons[bid] = btn

	# 4. Machine Inspector Panel (Right side, hidden until opened)
	_inspector_panel = PanelContainer.new()
	_inspector_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_inspector_panel.offset_left = -290
	_inspector_panel.offset_right = -14
	_inspector_panel.offset_top = -120
	_inspector_panel.offset_bottom = 120
	_inspector_panel.visible = false
	_inspector_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#1A1E22", 0.96), Color("#FFCF87", 0.7), 1, 5))
	root_ctrl.add_child(_inspector_panel)

	var insp_vbox: VBoxContainer = VBoxContainer.new()
	insp_vbox.add_theme_constant_override("separation", 6)
	_inspector_panel.add_child(insp_vbox)

	var insp_hdr: HBoxContainer = HBoxContainer.new()
	insp_vbox.add_child(insp_hdr)
	_inspector_title = Label.new()
	_inspector_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_title.add_theme_font_size_override("font_size", 13)
	_inspector_title.add_theme_color_override("font_color", Color("#FFCF87"))
	insp_hdr.add_child(_inspector_title)

	var close_btn: Button = Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(26, 24)
	close_btn.pressed.connect(close_inspector)
	insp_hdr.add_child(close_btn)

	_inspector_body = Label.new()
	_inspector_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_body.add_theme_font_size_override("font_size", 11)
	_inspector_body.add_theme_color_override("font_color", Color("#DCE1E6"))
	insp_vbox.add_child(_inspector_body)

	_inspector_recipes_box = VBoxContainer.new()
	_inspector_recipes_box.add_theme_constant_override("separation", 4)
	insp_vbox.add_child(_inspector_recipes_box)

	var act_btn: Button = Button.new()
	act_btn.text = "Загрузить / Забрать [E]"
	act_btn.add_theme_font_size_override("font_size", 11)
	act_btn.pressed.connect(func() -> void:
		if _inspector_pos.x >= 0:
			machine_interact_requested.emit(_inspector_pos)
	)
	insp_vbox.add_child(act_btn)

	# 5. Victory Modal
	_victory_panel = PanelContainer.new()
	_victory_panel.set_anchors_preset(Control.PRESET_CENTER)
	_victory_panel.offset_left = -210
	_victory_panel.offset_right = 210
	_victory_panel.offset_top = -110
	_victory_panel.offset_bottom = 110
	_victory_panel.visible = false
	_victory_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#171B1F", 0.97), Color("#FFCF87"), 2, 6))
	root_ctrl.add_child(_victory_panel)

	var v_box: VBoxContainer = VBoxContainer.new()
	v_box.alignment = BoxContainer.ALIGNMENT_CENTER
	v_box.add_theme_constant_override("separation", 10)
	_victory_panel.add_child(v_box)

	var v_title: Label = Label.new()
	v_title.text = "КОНТРАКТ ВЫПОЛНЕН"
	v_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v_title.add_theme_font_size_override("font_size", 18)
	v_title.add_theme_color_override("font_color", Color("#FFCF87"))
	v_box.add_child(v_title)

	_victory_time_label = Label.new()
	_victory_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_time_label.add_theme_font_size_override("font_size", 13)
	_victory_time_label.add_theme_color_override("font_color", Color("#DCE2E8"))
	v_box.add_child(_victory_time_label)

	var v_btns: HBoxContainer = HBoxContainer.new()
	v_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	v_btns.add_theme_constant_override("separation", 12)
	v_box.add_child(v_btns)

	var new_btn: Button = Button.new()
	new_btn.text = "Новый забег"
	new_btn.pressed.connect(func() -> void:
		new_run_requested.emit()
	)
	v_btns.add_child(new_btn)

	var cont_btn: Button = Button.new()
	cont_btn.text = "Продолжить"
	cont_btn.pressed.connect(func() -> void:
		_victory_dismissed = true
		_victory_panel.visible = false
	)
	v_btns.add_child(cont_btn)

	_refresh_hotbar_styles()


func select_building(bid: String) -> void:
	_selected_building = bid
	_refresh_hotbar_styles()
	building_selected.emit(bid)


func _refresh_hotbar_styles() -> void:
	var norm: StyleBoxFlat = _make_panel_style(Color("#252B31"), Color("#3D454F"), 1, 3)
	var active: StyleBoxFlat = _make_panel_style(Color("#343C44"), Color("#FFCF87"), 2, 3)
	if _hands_button != null:
		_hands_button.add_theme_stylebox_override("normal", active if _selected_building == "" else norm)
	for bid: String in Recipes.BUILDING_ORDER:
		if _slot_buttons.has(bid):
			var btn: Button = _slot_buttons[bid]
			btn.add_theme_stylebox_override("normal", active if _selected_building == bid else norm)


func show_toast(msg: String) -> void:
	if msg == "" or _toast_label == null:
		return
	_toast_label.text = msg
	_toast_label.visible = true
	_toast_timer = 3.2


func open_inspector(pos: Vector2i) -> void:
	_inspector_pos = pos
	_inspector_panel.visible = true
	_refresh_inspector()


func close_inspector() -> void:
	_inspector_pos = Vector2i(-1, -1)
	if _inspector_panel != null:
		_inspector_panel.visible = false


func _refresh_inspector() -> void:
	if _inspector_panel == null or not _inspector_panel.visible or _sim == null:
		return
	if not _sim.buildings.has(_inspector_pos):
		close_inspector()
		return
	var b: Dictionary = _sim.buildings[_inspector_pos]
	var bid: String = String(b.get("id", ""))
	_inspector_title.text = Recipes.get_building_name(bid)

	for ch: Node in _inspector_recipes_box.get_children():
		ch.queue_free()

	match bid:
		"assembler":
			var rec_id: String = String(b.get("recipe_id", "reinforced_hull"))
			var rec: Dictionary = Recipes.get_assembler_recipe(rec_id)
			var buf: Dictionary = b["inputs"]
			var lines: PackedStringArray = PackedStringArray()
			lines.append("Рецепт: %s" % String(rec.get("name", rec_id)))
			if not rec.is_empty():
				var req: Dictionary = rec["inputs"]
				for k_var: Variant in req.keys():
					var rk: String = String(k_var)
					lines.append("  %s: %d / %d" % [Recipes.get_item_name(rk), int(buf.get(rk, 0)), int(req[k_var])])
			lines.append("Выход: %d шт." % int(b.get("output_count", 0)))
			_inspector_body.text = "\n".join(lines)

			for rid: String in Recipes.ASSEMBLER_RECIPES_ORDER:
				var rdata: Dictionary = Recipes.get_assembler_recipe(rid)
				var rbtn: Button = Button.new()
				var mark: String = "● " if rid == rec_id else "○ "
				rbtn.text = mark + String(rdata.get("name", rid))
				rbtn.add_theme_font_size_override("font_size", 11)
				rbtn.pressed.connect(func() -> void:
					assembler_recipe_selected.emit(_inspector_pos, rid)
					_refresh_inspector()
				)
				_inspector_recipes_box.add_child(rbtn)

		"smelter":
			var in_item: String = String(b.get("input_item", ""))
			var in_cnt: int = int(b.get("input_count", 0))
			var act: String = String(b.get("active_input", ""))
			var out_s: String = String(b.get("output_item", ""))
			_inspector_body.text = "Вход: %s (%d)\nВ печи: %s\nВыход: %s" % [
				Recipes.get_item_name(in_item) if in_item != "" else "-",
				in_cnt,
				Recipes.get_item_name(act) if act != "" else "-",
				Recipes.get_item_name(out_s) if out_s != "" else "-",
			]

		"generator":
			_inspector_body.text = "Выработка: +80 Вт\nУголь в буфере: %d / %d\nГорение: %d тик." % [
				int(b.get("coal", 0)),
				FactorySim.GENERATOR_COAL_MAX,
				int(b.get("fuel_ticks", 0)),
			]

		"storage":
			var items: Dictionary = b["items"]
			var lines_st: PackedStringArray = PackedStringArray()
			lines_st.append("Занято: %d / %d" % [_sim.get_storage_total(b), FactorySim.STORAGE_CAPACITY])
			for k_var: Variant in items.keys():
				lines_st.append("  %s: %d" % [Recipes.get_item_name(String(k_var)), int(items[k_var])])
			_inspector_body.text = "\n".join(lines_st)

		_:
			_inspector_body.text = "Статус: работает"


func update_hud(
	suit_charge: float,
	evac_timer: float,
	run_seconds: float,
	in_safe_light: bool,
	in_mag_zone: bool,
	delta: float = 0.0
) -> void:
	if _sim == null:
		return

	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0 and _toast_label != null:
			_toast_label.visible = false

	var mins: int = floori(run_seconds) / 60
	var secs: int = floori(run_seconds) % 60
	_timer_label.text = "%02d:%02d" % [mins, secs]

	_suit_bar.value = suit_charge
	if evac_timer > 0.0:
		_suit_label.text = "ЭВАКУАЦИЯ: %.0f с" % ceilf(evac_timer)
		_suit_bar.add_theme_stylebox_override("fill", _make_bar_style(Color("#D65A48")))
	elif in_safe_light:
		_suit_label.text = "Костюм: %d%% (зарядка)" % roundi(suit_charge)
		_suit_bar.add_theme_stylebox_override("fill", _make_bar_style(Color("#74B87A")))
	elif in_mag_zone:
		_suit_label.text = "Костюм: %d%% (МАГ. ПОЛЕ!)" % roundi(suit_charge)
		_suit_bar.add_theme_stylebox_override("fill", _make_bar_style(Color("#D65A48")))
	else:
		_suit_label.text = "Костюм: %d%% (разряд)" % roundi(suit_charge)
		_suit_bar.add_theme_stylebox_override("fill", _make_bar_style(Color("#D49B3B")))

	var p_info: Dictionary = _sim.power_info
	var gen_w: int = int(p_info.get("generation_w", 0))
	var use_w: int = int(p_info.get("consumption_w", 0))
	var p_state: int = int(p_info.get("state", PowerGrid.State.BLACKOUT))
	var state_text: String = "НОРМА"
	var p_col: Color = Color("#74B87A")
	if p_state == PowerGrid.State.BROWNOUT:
		state_text = "ПЕРЕГРУЗКА"
		p_col = Color("#D99B38")
	elif p_state == PowerGrid.State.BLACKOUT:
		state_text = "БЛЭКАУТ"
		p_col = Color("#D65A48")
	_power_label.text = "Сеть: %d / %d Вт (%s)" % [use_w, gen_w, state_text]
	_power_bar.max_value = maxf(1.0, float(maxi(gen_w, use_w)))
	_power_bar.value = float(use_w)
	_power_bar.add_theme_stylebox_override("fill", _make_bar_style(p_col))

	if _sim.sector_a_stabilized:
		_obj_a_label.text = "✓ Сектор А (Пар): стабилизирован"
		_obj_a_label.add_theme_color_override("font_color", Color("#79C77E"))
	else:
		_obj_a_label.text = "○ Сектор А: 2× Усиленный корпус (%d/2)" % _sim.sector_a_panel_items
		_obj_a_label.add_theme_color_override("font_color", Color("#D2D7DC"))

	if _sim.sector_b_stabilized:
		_obj_b_label.text = "✓ Сектор Б (Магн.): стабилизирован"
		_obj_b_label.add_theme_color_override("font_color", Color("#79C77E"))
	else:
		_obj_b_label.text = "○ Сектор Б: 2× Медный стабилизатор (%d/2)" % _sim.sector_b_panel_items
		_obj_b_label.add_theme_color_override("font_color", Color("#D2D7DC"))

	var el_ok: bool = bool(p_info.get("elevator_powered", false)) and p_state == PowerGrid.State.NORMAL and gen_w >= FactorySim.REQUIRED_ELEVATOR_WATTS
	if _sim.contract_completed:
		_obj_v_label.text = "✓ Сектор В: Подъёмник запущен!"
		_obj_v_label.add_theme_color_override("font_color", Color("#FFCF87"))
	else:
		var p_mark: String = "⚡" if el_ok else "×"
		_obj_v_label.text = "○ Сектор В: %s >=120Вт, 2× Ядро (%d/2)" % [p_mark, _sim.elevator_cores]
		_obj_v_label.add_theme_color_override("font_color", Color("#D2D7DC"))

	# Backpack counts
	for item_id: String in Recipes.ITEM_ORDER:
		if _item_labels.has(item_id):
			var lbl: Label = _item_labels[item_id]
			lbl.text = "%s:%d" % [Recipes.get_item_short(item_id), _sim.get_backpack_count(item_id)]

	# Hotbar slot labels (ready count or craft cost)
	for bid: String in Recipes.BUILDING_ORDER:
		if _slot_buttons.has(bid):
			var btn: Button = _slot_buttons[bid]
			var bdef: Dictionary = Recipes.get_building_def(bid)
			var slot: int = int(bdef.get("slot", 0))
			var bname: String = String(bdef.get("name", bid))
			var ready_cnt: int = _sim.get_backpack_count(bid)
			var w_use: int = int(bdef.get("watts_use", 0))
			var w_gen: int = int(bdef.get("watts_gen", 0))
			var w_str: String = "+%dВт" % w_gen if w_gen > 0 else ("%dВт" % w_use if w_use > 0 else "0Вт")
			var cost_str: String = "в сумке:%d" % ready_cnt if ready_cnt > 0 else _format_cost(bdef["cost"])
			btn.text = "[%d] %s\n%s · %s" % [slot, bname, cost_str, w_str]
			btn.modulate = Color.WHITE if _sim.can_afford_building(bid) else Color(0.65, 0.65, 0.68, 0.9)

	_refresh_inspector()

	if _sim.contract_completed and not _victory_dismissed:
		_victory_panel.visible = true
		_victory_time_label.text = "Время прохождения: %02d:%02d (seed %d)" % [mins, secs, _sim.seed_val]


func _format_cost(cost: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for k_var: Variant in cost.keys():
		var ik: String = String(k_var)
		parts.append("%d%s" % [int(cost[k_var]), Recipes.get_item_short(ik)])
	return "+".join(parts)
