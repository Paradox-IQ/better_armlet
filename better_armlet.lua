-- Better Armlet v2.0.1 | standalone Armlet & Sabatons controller with built-in auto-updater. No external slider writes.
-- Forecast, recovery tracker and HUD adapted from the user's 1.2.5 (280209692B73).
-- New decision kernel, readiness adapter and confirmed command sequence.
local serialOwner={}
local function ownsBetterArmlet()
    return type(_G)~="table" or _G.__better_armlet_owner==serialOwner
end
local qLocalization = (function()
	local lib = {}

	local a = function(...)
		return ...
	end

	local state = {
		lang = Menu.Find("SettingsHidden", "", "", "", "Main", "Language"),
		instances = {},
	}

	local setters = {
		ToolTip = "tooltip",
	}

	local helpers
	do
		helpers = {
			resolve = a(function(root, path)
				for key in path:gmatch("[^.]+") do
					if type(root) ~= "table" then
						return
					end

					root = root[key]
				end

				return root
			end),

			is_object = a(function(value)
				return type(value) == "table" or type(value) == "userdata"
			end),

			has_method = a(function(object, name)
				if not helpers.is_object(object) then return false end
				local ok,member=pcall(function() return object[name] end)
				return ok and type(member)=="function"
			end),

			is_menu_object = a(function(value)
				return helpers.has_method(value, "Name") and helpers.has_method(value, "Type")
			end),

			is_list = a(function(value)
				if type(value) ~= "table" or #value == 0 then
					return false
				end

				for i = 1, #value do
					if type(value[i]) ~= "string" then
						return false
					end
				end

				return true
			end),

			is_indexed_list = a(function(object)
				return helpers.has_method(object, "List") and not helpers.has_method(object, "ListEnabled")
			end),
		}
	end

	function lib.new(translations)
		local languages = {}

		for i, name in ipairs(state.lang and state.lang:List() or {}) do
			local code = name:match("%a+")

			if code and translations[code] then
				languages[i - 1] = code
			end
		end

		local localization = {
			translations = translations,
			languages = languages,
			objects = {},
		}

		local methods
		do
			methods = {
				get_language = a(function(language_index)
					if language_index == nil and state.lang then
						language_index = state.lang:Get()
					end

					return localization.languages[language_index] or "en"
				end),

				localize = a(function(path, language_index)
					if type(path) ~= "string" then
						return path
					end

					local language = methods.get_language(language_index)

					return helpers.resolve(localization.translations[language], path)
						or helpers.resolve(localization.translations.en, path)
						or path
				end),

				has = a(function(path)
					if type(path) ~= "string" then
						return false
					end

					return helpers.resolve(localization.translations.en, path) ~= nil
						or helpers.resolve(localization.translations[methods.get_language()], path) ~= nil
				end),

				localize_items = a(function(items, language_index)
					local result, localized = {}, false

					for i = 1, #items do
						local value = items[i]

						if methods.has(value) then
							result[i] = methods.localize(value, language_index)
							localized = true
						else
							result[i] = value
						end
					end

					return result, localized
				end),

				apply = a(function(object, kind, path, language_index)
					if kind == "label" then
						object:ForceLocalization(methods.localize(path, language_index))
					elseif kind == "tooltip" then
						object:ToolTip(methods.localize(path, language_index))
					elseif kind == "items" then
						local value = object:Get()

						object:Update((methods.localize_items(path, language_index)))
						object:Set(value)
					end
				end),

				track = a(function(object, kind, path, apply_now)
					local record = localization.objects[object]

					if record == nil then
						record = {}
						localization.objects[object] = record
					end

					record[kind] = path

					if apply_now then
						methods.apply(object, kind, path)
					end
				end),

				register = a(function(object, path)
					if not methods.has(path) or not helpers.has_method(object, "ForceLocalization") then
						return
					end

					methods.track(object, "label", path, true)
				end),

				update = a(function(language_index)
					for object, record in pairs(localization.objects) do
						for kind, path in pairs(record) do
							-- An unsupported tooltip must not break all later labels.
							pcall(methods.apply,object, kind, path, language_index)
						end
					end
				end),

				wrap = a(function(target, bind_self)
					if not helpers.is_object(target) then
						return target
					end

					local proxy

					proxy = setmetatable({}, {
						__index = function(_, key)
							local member = target[key]

							if type(member) ~= "function" then
								return member
							end

							return function(...)
								local args = table.pack(...)

								if bind_self and args[1] == proxy then
									table.remove(args, 1)
									args.n = args.n - 1
								end

								if key == "Switch" and args.n < 2 then
									args[2] = false
									args.n = 2
								end

								local name_path, item_paths

								if setters[key] then
									if methods.has(args[1]) then
										methods.track(target, setters[key], args[1], false)

										args[1] = methods.localize(args[1])
									end
								else
									local name_index = bind_self and 1 or args.n

									if methods.has(args[name_index]) then
										name_path = args[name_index]
									end

									local items_index

									if key == "Combo" then
										items_index = 2
									elseif key == "Update" and helpers.is_indexed_list(target) then
										items_index = 1
									end

									if items_index ~= nil and helpers.is_list(args[items_index]) then
										local items, localized = methods.localize_items(args[items_index])

										if localized then
											item_paths = args[items_index]
											args[items_index] = items
										end
									end
								end

								local results

								if bind_self then
									results = table.pack(member(target, table.unpack(args, 1, args.n)))
								else
									results = table.pack(member(table.unpack(args, 1, args.n)))
								end

								for i = 1, results.n do
									local result = results[i]

									if helpers.is_menu_object(result) then
										if name_path then
											methods.register(result, name_path)
										end

										if item_paths then
											methods.track(result, "items", item_paths, false)
											item_paths = nil
										end

										results[i] = methods.wrap(result, true)
									end
								end

								if item_paths then
									methods.track(target, "items", item_paths, false)
								end

								return table.unpack(results, 1, results.n)
							end
						end,

						__newindex = function(_, key, value)
							target[key] = value
						end,
					})

					return proxy
				end),
			}
		end

		state.instances[methods] = true

		return {
			GetLanguage = methods.get_language,

			Get = methods.localize,
			Localize = methods.localize,

			Update = methods.update,
			Register = methods.register,

			Wrap = methods.wrap,

			WrapLibrary = function(library)
				return methods.wrap(library, false)
			end,
		}
	end

	if state.lang then
		state.lang:SetCallback(function(this)
			local language_index = this:Get()

			for methods in pairs(state.instances) do
				methods.update(language_index)
			end
		end, true)
	else
		if Log and Log.Write then pcall(Log.Write,"[qLocalization] Language widget not found, using English fallback") end
	end

	return lib
end)()
local BUILD = "2.0.1"
local localization = qLocalization.new({
    en = {
        at_layout = "Layout",
        at_row = "Horizontal",
        at_column = "Vertical",
        at_duo = "Grid · 2 columns",
        at_trio = "Grid · 3 columns",
        at_layout_tip = "Mini HUD applies to the horizontal layout. Drag to move. The gear controls spacing and details.",
        at_cells = "Layout and content",
        at_space = "Cell padding",
        at_dividers = "Dividers",
        at_lock = "Lock position",
        at_expand = "Expand on hover",
        at_state = "Item effect and control",
        at_timer = "Countdown to lowering",
        at_sources = "Maximum sources",
        at_meter = "Damage bar",
        at_meter_tip = "Damage relative to the selected threshold.\nRed means incoming damage reaches the threshold.",
        at_theme = "Theme",
        at_classic = "Umbrella",
        at_aurora = "Aurora",
        at_ember = "Ember",
        at_frost = "Glacier",
        at_custom = "Custom",
        at_palette = "Colors and shape",
        at_accent1 = "First accent",
        at_accent2 = "Second accent",
        at_backdrop = "Background",
        at_alpha = "Background opacity",
        at_corners = "Corner radius",
        at_theme_tip = "Pick Custom to adjust both accents and background. Light backgrounds are darkened for legibility.",
        at_fx = "Accent effect",
        at_still = "Static",
        at_wave = "Flowing gradient",
        at_pulse = "Soft pulse",
        at_rainbow = "Spectrum",
        at_motion = "Animation",
        at_speed = "Cycle duration",
        at_fx_tip = "Subtle color movement without flashing. The effect pauses with the game. Warning colors stay fixed.",
        at_limits = "Mode",
        ba_split = "Separate first activation",
        ba_split_tip = "Off links first activation to reset limits. On unlocks a separate first activation range. Re-enabling after a reset is always part of that reset.",
        ba_on_min = "First activation min",
        ba_on_max = "First activation max",
        ba_live = "Auto · adapts in game",
        ba_live_tip = "Effective reserve, hero search radius and delay before lowering.\nOpen the Mode gear to view saved base values.",
        at_auto_range = "Auto",
        at_old_auto_range = "Auto · 200-500 HP",
        at_my_range = "Custom limits",
        at_min_hp = "Reset minimum",
        at_max_hp = "Reset maximum",
        at_limits_tip = "Auto adapts to timing, item and incoming damage. Normal reset range 200-500 HP. The first activation can start earlier.\nCustom keeps your limits. A confirmed lethal hit can trigger either mode above its normal threshold.",
        at_bound_tip = "10 HP steps. Reversed bounds pause the affected action.",
        ba_group = "Survival",
        at_group_pill = "Status pill",
        at_enable = "Abuse and auto threshold",
        at_enable_tip = "Leave Better Armlet on. In Umbrella, turn off Enable under Miscellaneous -> In Game -> Armlet Abuse -> Main.\nUnload the old 1.x script. Only one controller should toggle the item.",
        at_gear_calc = "Calculation",
        at_dot = "Periodic damage",
        at_onhit = "Bonus damage on attacks",
        at_onhit_tip = "Include attack modifiers in each matching attack. Estimates depend on available data.",
        at_history = "Last 2 s before death",
        at_history_tip = "Log the last 2 seconds. Debug mode also keeps a local summary\nof up to 8 deaths. Damage events depend on the client.",
        at_dot_tip = "Estimates active enemy burns, poisons and other recurring damage inside the forecast window. A warning replaces the rating while the effect is active.",
        at_radius = "Base search radius",
        at_radius_tip = "Base search radius. Auto can widen it when the connection is slow. Incoming projectiles are tracked separately.",
        at_margin = "Base HP reserve",
        ba_show_base = "Show base values in Auto",
        ba_show_base_tip = "Show your saved reserve, search radius and lowering delay. Auto adapts from these values. Hiding them does not reset them.",
        at_margin_tip = "Base reserve before rounding. Auto can add a small allowance for delay during real attacks. Zero stays zero. Custom uses your exact reserve.",
        at_hold = "Lower after",
        at_hold_tip = "Base time before lowering. Auto can release an old peak sooner after combat. Increases are immediate.",

        at_example = "HUD preview in menu",
        at_example_tip = "Preview the pill when the menu is open without a live item.",
        at_stable_lower = "Remember recent peaks",
        at_stable_tip = "Keep peaks while lowering. In Auto, two verified hits can trigger\nan earlier reset if the next contact is unknown.",
        at_sabatons = "Use Sabatons",
        at_sabatons_tip = "Apply the same forecast after upgrading Armlet. Off stops all orders for Sabatons.",
        at_debug = "Debug log",
        at_debug_tip = "Log plans, issued orders, observed state changes and HP recovery separately.",
        at_pill = "Status pill",
        at_pill_tip = "Hover for details or drag to move. Turn off the original Armlet Abuse.",
        at_gear_pill = "Appearance",
        at_pill_scale = "Size",
        at_pill_mini = "Mini HUD",
        at_pill_mini_tip = "Shows the threshold and a short warning. A deficit is estimated before recovery.",
        at_pill_blur = "Background blur",
        at_pill_cause = "Show damage sources",
        at_pill_cause_tip = "Top contributors to the current estimate",
        at_pill_compact = "Compact view",
        at_pill_compact_tip = "Short labels. Hover for item details.",
        at_pill_score = "Classic rating (%)",
        at_pill_score_tip = "This rating compares pressure against the threshold.\nIt cannot predict survival.",
        at_pill_damage = "Incoming damage",
        at_pill_damage_tip = "Total damage expected in the current window. Turn off compact view to show the window duration.",
        at_chance = "Threshold minus damage",
        at_chance_tip = "Display only. At a 310 HP threshold and 243 damage,\nthis shows +67 HP. The reserve setting is separate.",
        at_timeline = "Threat timeline",
        at_timeline_tip = "Shows HP before impact and damage per tick.\nThe next group is shown when its time is known.",
        at_notify = "Threshold change notice",
        at_notify_tip = "Show the direction of a threshold change. Item transitions are logged separately.",
        at_gear_notify = "Notice",
        at_notify_time = "Show for",
        at_txt_thr = "Threshold",
        at_txt_chance = "Headroom",
        at_txt_changed = "Threshold changed",
        ba_rescue = "Instant healing",
        ba_rescue_tip = "Use Faerie Fire, Stick or Wand only to prevent a predicted death.\nRequires charges and known healing modifiers.",
        ba_hint = "Disable Armlet Abuse in Umbrella",
        ba_hint_legacy = "Disable the old Armlet fix",
        ba_hint_legacy_tip = "Turn off the legacy Armlet fix. Keep only Better Armlet enabled.",
        ba_version = "Better Armlet · v"..BUILD.." · PAIR-03c",
        ba_pair = "Send OFF and ON together",
        ba_pair_tip = "Send both commands together during a reset. First activation is a single command.\nWait for OFF when a heal is planned or timing is missing. A failed pair also restores that check until respawn or an item change.",
        ba_bind = "Toggle abuse",
        ba_bind_tip = "Optional. Use a separate key for automatic control.\nDuring a reset waits for the item to return.",
        ba_badge = "Abuse On / Off on item",
        ba_badge_tip = "Click the label at the bottom left of the item to toggle automation.\nThe rest of the icon controls the item itself.",
        ba_group_update = "Auto Update",
        ba_upd_mode = "Mode",
        ba_upd_mode_tip = "Ask shows a release card. Auto installs in the lobby when safe replacement is available. Off allows manual checks only. Differing copies stay on disk.",
        ba_upd_m_ask = "Ask me",
        ba_upd_m_auto = "Auto",
        ba_upd_m_off = "Off",
        ba_upd_status_lbl = "v" .. BUILD,
        ba_upd_check = "Check / Update",
        ba_upd_check_tip = "Check GitHub for a newer version and open the update card if available.",
        ba_upd_changelog = "What's New",
        ba_upd_changelog_tip = "Open a compact summary of changes for the current or available version.",
        ba_upd_reload = "Reload Scripts",
        ba_upd_reload_tip = "Reload Umbrella scripts to apply the verified update. In a match, waits for any active toggle reset to finish first.",
        ba_upd_st_idle = "%s (latest)",
        ba_upd_st_checking = "%s (checking...)",
        ba_upd_st_downloading = "Downloading %s...",
        ba_upd_st_avail = "Available: %s",
        ba_upd_st_ready = "Installed %s (reload)",
        ba_upd_st_err = "%s (no response)",
        ba_upd_st_off = "%s (auto off)",
        ba_upd_st_dup = "%s (duplicates: %d)",
        ba_upd_st_conflict = "%s (choose a copy)",
        ba_upd_st_staged = "Manual install from .tmp",
        ba_upd_st_deferred = "Retry in main menu",
        ba_upd_st_failed = "Install failed. See log",
        ba_upd_card_title = "Better Armlet",
        ba_upd_card_sub_avail = "Update available",
        ba_upd_card_sub_done = "Updated",
        ba_upd_card_sub_cur = "What's new",
        ba_upd_card_dl = "Downloading update...",
        ba_upd_card_ready = "Update installed. Reload scripts to apply.",
        ba_upd_card_fallback = "Stability fixes and small improvements.",
        ba_upd_btn_update = "Update",
        ba_upd_btn_later = "Later",
        ba_upd_btn_skip = "Skip",
        ba_upd_btn_reload = "Reload now",
        ba_upd_btn_ok = "Got it",
        ba_upd_toast_ready = "[Better Armlet] Updated to %s! Reloading...",
        ba_upd_toast_ready_manual = "[Better Armlet] Updated to %s! Click Reload to apply.",
        ba_upd_toast_avail = "[Better Armlet] New version %s is available",
        ba_upd_toast_latest = "[Better Armlet] Already on the latest version (%s)",
        ba_upd_toast_dedup = "[Better Armlet] Removed %d duplicate script copy(ies), kept better_armlet.lua.",
        ba_upd_toast_dedup_lock = "[Better Armlet] Found %d different copies. Choose one in scripts before updating. See the log.",
        ba_upd_hint_staged = "Rename the verified .tmp copy manually after closing the game.",
        ba_upd_hint_deferred = "Retry after the active toggle finishes or in the main menu.",
        ba_upd_hint_failed = "Could not verify or install the update. Check the log.",
        ba_upd_hint_reload = "Could not reload. Reload scripts manually in the main menu.",

    },
    ru = {
        at_layout = "Компоновка",
        at_row = "Горизонтально",
        at_column = "Вертикально",
        at_duo = "Сетка · 2 колонки",
        at_trio = "Сетка · 3 колонки",
        at_layout_tip = "Мини-плашка работает в горизонтальном режиме. Перетаскивай мышью. В шестерёнке доступны отступы и детали.",
        at_cells = "Сетка и содержимое",
        at_space = "Отступы",
        at_dividers = "Разделители",
        at_lock = "Закрепить позицию",
        at_expand = "Раскрывать при наведении",
        at_state = "Эффект предмета и управление",
        at_timer = "Таймер снижения",
        at_sources = "Сколько источников",
        at_meter = "Полоса урона",
        at_meter_tip = "Урон относительно текущего порога.\nКрасная полоса означает, что урон достиг порога.",
        at_theme = "Тема",
        at_classic = "Umbrella",
        at_aurora = "Сияние",
        at_ember = "Янтарь",
        at_frost = "Ледник",
        at_custom = "Свои цвета",
        at_palette = "Цвета и форма",
        at_accent1 = "Первый акцент",
        at_accent2 = "Второй акцент",
        at_backdrop = "Фон",
        at_alpha = "Плотность фона",
        at_corners = "Скругление",
        at_theme_tip = "Выбери \"Свои цвета\", чтобы изменить оба акцента и фон. Светлый фон затемняется для читаемости.",
        at_fx = "Эффект акцента",
        at_still = "Без движения",
        at_wave = "Перелив",
        at_pulse = "Мягкое свечение",
        at_rainbow = "Спектр",
        at_motion = "Анимация",
        at_speed = "Длительность цикла",
        at_fx_tip = "Плавная смена цвета без вспышек. На паузе движение останавливается. Цвета предупреждений сохраняются.",
        at_limits = "Режим",
        ba_split = "Первое включение отдельно",
        ba_split_tip = "По умолчанию обе границы общие. Включите для отдельного диапазона первого включения. Возврат предмета после сброса от него не зависит.",
        ba_on_min = "Минимум включения",
        ba_on_max = "Максимум включения",
        ba_live = "Авто · подстройка в игре",
        ba_live_tip = "Текущий запас HP, радиус поиска и время до снижения порога.\nБазовые значения доступны в шестерёнке режима.",
        at_auto_range = "Авто",
        at_old_auto_range = "Авто · 200-500 HP",
        at_my_range = "Свои границы",
        at_min_hp = "Минимум сброса",
        at_max_hp = "Максимум сброса",
        at_limits_tip = "Авто учитывает задержку, предмет и входящий урон. Обычный сброс в диапазоне 200-500 HP. Первое включение возможно раньше.\nСвои границы сохраняют ваш диапазон. При подтверждённом смертельном уроне оба режима могут сработать выше порога.",
        at_bound_tip = "Шаг 10 HP. Перепутанные границы приостанавливают действие.",
        ba_group = "Выживание",
        at_group_pill = "Плашка",
        at_enable = "Абуз и автопорог",
        at_enable_tip = "Оставь Better Armlet включённым. В самой Umbrella открой\nПрочее -> В игре -> Абуз Армлета -> Основной и отключи \"Включить\".\nВыгрузи старый скрипт версии 1.x. Предметом должен управлять один скрипт.",
        at_gear_calc = "Расчёт",
        at_dot = "Периодический урон",
        at_onhit = "Доп. урон от атак",
        at_onhit_tip = "Учитывать прибавки в составе каждого подходящего удара. Точность зависит от доступных данных.",
        at_history = "2 секунды до смерти",
        at_history_tip = "Последние 2 секунды боя в журнале. С отладкой сохраняется\nлокальная сводка до 8 смертей. Данные об уроне зависят от клиента.",
        at_dot_tip = "Учитывать горение, яды и другие действующие эффекты врага за время прогноза. Пока действует эффект, вместо процента видно предупреждение.",
        at_radius = "Базовый радиус",
        at_radius_tip = "Базовый радиус. При высокой задержке Авто может расширить поиск. Летящие в вас снаряды учитываются отдельно.",
        at_margin = "Базовый запас",
        ba_show_base = "Показать базу в Авто",
        ba_show_base_tip = "Показывает запас HP, радиус и задержку снижения. Авто использует их как основу. Скрытие сохраняет значения.",
        at_margin_tip = "Запас перед округлением. При реальных атаках Авто может увеличить его с учётом задержки. Ноль остаётся нулём. В ручном режиме запас фиксирован.",
        at_hold = "Снижать через",
        at_hold_tip = "Время до снижения порога. В Авто после боя порог может снизиться раньше. Рост без задержки.",

        at_example = "Пример плашки в меню",
        at_example_tip = "Пример появляется в открытом меню, когда игровой плашки нет.",
        at_stable_lower = "Учитывать недавние пики",
        at_stable_tip = "Удерживает пики при снижении порога. В авто после двух подтверждённых\nпопаданий возможен ранний сброс, если время следующего удара неизвестно.",
        at_sabatons = "Использовать Sabatons",
        at_sabatons_tip = "После улучшения использовать тот же прогноз. Если отключить, скрипт не трогает Sabatons.",
        at_debug = "Отладка в лог",
        at_debug_tip = "Писать в лог решение, команду, смену состояния и восстановление HP отдельно.",
        at_pill = "Плашка статуса",
        at_pill_tip = "Наведи мышь для подробностей, перетащи для перемещения. Штатный Абуз Армлета должен быть выключен.",
        at_gear_pill = "Оформление",
        at_pill_scale = "Размер",
        at_pill_mini = "Мини-плашка",
        at_pill_mini_tip = "Показывает порог и ближайший риск. Нехватка HP рассчитана до восстановления.",
        at_pill_blur = "Размытие фона",
        at_pill_cause = "Показывать урон врагов",
        at_pill_cause_tip = "Основные источники урона в текущей оценке",
        at_pill_compact = "Компактный вид",
        at_pill_compact_tip = "Короткие подписи. Наведи для подробностей о предмете.",
        at_pill_score = "Оценка в процентах",
        at_pill_score_tip = "Балл сравнивает урон с порогом и учитывает задержку.\nВероятность выживания неизвестна.",
        at_pill_damage = "Входящий урон",
        at_pill_damage_tip = "Суммарный ожидаемый урон. В полном виде рядом указано время прогноза.",
        at_chance = "Порог минус урон",
        at_chance_tip = "Только отображение. При пороге 310 и уроне 243\nпокажет +67 HP. Запас задаётся в расчёте.",
        at_timeline = "Время до попаданий",
        at_timeline_tip = "HP к моменту удара и урон за тик.\nДля следующей группы нужно знать время попадания.",
        at_notify = "Уведомление о смене",
        at_notify_tip = "Показывать направление смены порога. Смена состояния предмета пишется отдельно.",
        at_gear_notify = "Уведомление",
        at_notify_time = "Показывать",
        at_txt_thr = "Порог",
        at_txt_chance = "Запас",
        at_txt_changed = "Изменение порога",
        ba_rescue = "Мгновенное лечение",
        ba_rescue_tip = "Потратить Faerie Fire, Stick или Wand при угрозе смерти,\nесли лечение спасает в прогнозе. Нужны заряды\nи известная поправка на лечение.",
        ba_hint = "Отключи абуз Umbrella",
        ba_hint_legacy = "Выключи старый фикс Армлета",
        ba_hint_legacy_tip = "Отключи \"Включить фикс для абуза армлета\". Оставь включённым только Better Armlet.",
        ba_version = "Better Armlet · v"..BUILD.." · PAIR-03c",
        ba_pair = "Две команды за один тик",
        ba_pair_tip = "При сбросе обе команды уходят подряд. Первое включение одиночное.\nПри лечении или нехватке данных ждём выключения. После сбоя пары ждём его и при следующих сбросах до возрождения или смены предмета.",
        ba_bind = "Клавиша абуза",
        ba_bind_tip = "По желанию. Выбери свободную клавишу отдельно от предмета.\nПри сбросе выключение дождётся возврата предмета.",
        ba_badge = "Abuse On / Off на предмете",
        ba_badge_tip = "Нажми на надпись слева внизу иконки, чтобы включить или выключить автоматику.\nОстальная часть иконки управляет самим предметом."
        ,
        ba_group_update = "Автообновление",
        ba_upd_mode = "Режим",
        ba_upd_mode_tip = "В режиме \"Спрашивать\" появится карточка. \"Авто\" устанавливает обновление в лобби, если доступна безопасная замена. \"Выкл\" оставляет ручную проверку. Отличающиеся копии сохраняются.",
        ba_upd_m_ask = "Спрашивать",
        ba_upd_m_auto = "Авто",
        ba_upd_m_off = "Выкл",
        ba_upd_status_lbl = "v" .. BUILD,
        ba_upd_check = "Проверить / Обновить",
        ba_upd_check_tip = "Проверить новую версию на GitHub и открыть карточку обновления.",
        ba_upd_changelog = "Что нового",
        ba_upd_changelog_tip = "Открыть краткий список изменений текущей или новой версии.",
        ba_upd_reload = "Перезагрузить скрипты",
        ba_upd_reload_tip = "Перезагрузить скрипты Umbrella для применения проверенного обновления. В матче сначала дожидается завершения текущего сброса.",
        ba_upd_st_idle = "%s (последняя)",
        ba_upd_st_checking = "%s (проверка...)",
        ba_upd_st_downloading = "Скачивание %s...",
        ba_upd_st_avail = "Доступна %s",
        ba_upd_st_ready = "Готова %s (релоад)",
        ba_upd_st_err = "%s (нет ответа)",
        ba_upd_st_off = "%s (авто выкл)",
        ba_upd_st_dup = "%s (дубликаты: %d)",
        ba_upd_st_conflict = "%s (выберите копию)",
        ba_upd_st_staged = "Установка вручную из .tmp",
        ba_upd_st_deferred = "Повторите в главном меню",
        ba_upd_st_failed = "Сбой установки. См. журнал",
        ba_upd_card_title = "Better Armlet",
        ba_upd_card_sub_avail = "Доступно обновление",
        ba_upd_card_sub_done = "Установлено",
        ba_upd_card_sub_cur = "Что нового",
        ba_upd_card_dl = "Скачиваем обновление...",
        ba_upd_card_ready = "Обновление готово. Перезагрузите скрипты.",
        ba_upd_card_fallback = "Улучшения стабильности и мелкие исправления.",
        ba_upd_btn_update = "Обновить",
        ba_upd_btn_later = "Позже",
        ba_upd_btn_skip = "Пропустить",
        ba_upd_btn_reload = "Перезагрузить",
        ba_upd_btn_ok = "Понятно",
        ba_upd_toast_ready = "[Better Armlet] Обновлен до %s! Перезагрузка...",
        ba_upd_toast_ready_manual = "[Better Armlet] Обновлен до %s! Нажмите Перезагрузить.",
        ba_upd_toast_avail = "[Better Armlet] Доступна новая версия %s",
        ba_upd_toast_latest = "[Better Armlet] У вас уже последняя версия (%s)",
        ba_upd_toast_dedup = "[Better Armlet] Удалены дубликаты скрипта (%d шт.), оставлен better_armlet.lua.",
        ba_upd_toast_dedup_lock = "[Better Armlet] Обнаружено разных копий %d. Выберите одну в scripts до обновления. Имена в журнале.",
        ba_upd_hint_staged = "После выхода из игры замените Lua вручную проверенной копией .tmp.",
        ba_upd_hint_deferred = "Повторите после завершения переключения или в главном меню.",
        ba_upd_hint_failed = "Сбой проверки или установки обновления. Подробности в журнале.",
        ba_upd_hint_reload = "Сбой перезагрузки. Перезагрузите скрипты вручную в главном меню.",

    },
})
local UI = localization.WrapLibrary(Menu)
local translate = localization.Get
local function isRU() return localization.GetLanguage() == "ru" end

local function legacy_value(method, group, key, value)
    local legacy = Config
    if not legacy then return end
    local fn = legacy[method]
    if type(fn) == "function" then return fn(group, key, value) end
end

local settings = {
    TICK = 0.1,
    THR_MIN = 200,
    THR_MAX = 500,
    UNIT_RADIUS = 1000,
    RANGE_PAD = 100,
    PROJ_GRACE = 0.1,
    -- Maximum ownership of a proven OFF while the hero cannot give orders.
    CONTROL_RETURN_MAX = 3,
    ABUSE_RECOVER = 0.6,
    HOLD_TIME = 1.5,
    CAUSE_MAX = 5,
    NUKE_SKIP = {
        skywrath_mage_mystic_flare = true,
        hoodwink_sharpshooter = true,
        batrider_flaming_lasso = true,
        keeper_of_the_light_illuminate = true,
        gyrocopter_call_down = true,
        techies_land_mines = true,
    },
    STEP = 10,
    WIDTH_TIME = 0.15,
    ILLUSION_DEFAULT = 0.33,
    ILLUSIONS = {
        item_manta = {
            melee = "images_do_damage_percent_melee",
            ranged = "images_do_damage_percent_ranged",
        },
        ringmaster_funhouse_mirror = {
            melee = "images_do_damage_percent_melee",
            ranged = "images_do_damage_percent_ranged",
        },
        item_illusionsts_cape = { key = "outgoing_damage" },
        naga_siren_mirror_image = { key = "outgoing_damage" },
        chaos_knight_phantasm = { key = "outgoing_damage" },
        antimage_counterspell_ally = { key = "outgoing_damage" },
        terrorblade_conjure_image = { key = "illusion_outgoing_damage" },
        terrorblade_reflection = { key = "illusion_outgoing_damage" },
        shadow_demon_disruption = { key = "illusion_outgoing_damage" },
        shadow_demon_soul_catcher = { key = "illusion_outgoing_damage" },
        shadow_demon_shadow_servant = { key = "illusion_outgoing_damage" },
        spectre_haunt = { key = "illusion_damage_outgoing" },
        phantom_lancer_juxtapose = { key = "illusion_damage_out_pct" },
        phantom_lancer_spirit_lance = { key = "illusion_damage_out_pct" },
        phantom_lancer_doppelwalk = { key = "illusion_2_damage_out_pct" },
        morphling_hybrid = { key = "illusion_damage_out_pct" },
        dark_seer_wall_of_replica = { key = "replica_damage_outgoing" },
        grimstroke_dark_portrait = { key = "images_do_damage_percent", abs = true },
        hoodwink_decoy = { key = "images_do_damage_percent", abs = true },
    },
    ABILITY_DMG = {
        abyssal_underlord_pit_of_malice = "pit_damage",
        alchemist_unstable_concoction = "max_damage",
        bane_brain_sap = "brain_sap_damage",
        bane_fiends_grip = "fiend_grip_damage",
        batrider_flamebreak = "damage_impact",
        beastmaster_wild_axes = "axe_damage",
        bounty_hunter_shuriken_toss = "bonus_damage",
        bristleback_quill_spray = "quill_base_damage",
        broodmother_silken_bola = "impact_damage",
        clinkz_tar_bomb = "impact_damage",
        centaur_double_edge = "edge_damage",
        centaur_hoof_stomp = "stomp_damage",
        centaur_stampede = "base_damage",
        chaos_knight_chaos_bolt = "damage_max",
        crystal_maiden_crystal_nova = "nova_damage",
        dark_willow_terrorize = "impact_damage",
        dawnbreaker_celestial_hammer = "hammer_damage",
        dawnbreaker_fire_wreath = "swipe_damage",
        dawnbreaker_solar_guardian = "base_damage",
        disruptor_glimpse = "max_damage",
        disruptor_thunder_strike = "strike_damage",
        earth_spirit_boulder_smash = "rock_damage",
        earth_spirit_geomagnetic_grip = "rock_damage",
        earthshaker_echo_slam = "echo_slam_echo_damage",
        earthshaker_fissure = "fissure_damage",
        elder_titan_ancestral_spirit = "pass_damage",
        elder_titan_echo_stomp = "stomp_damage",
        furion_sprout = "sprout_damage",
        grimstroke_ink_creature = "pop_damage",
        grimstroke_spirit_walk = "max_damage",
        gyrocopter_homing_missile = "hit_damage",
        hoodwink_acorn_shot = "acorn_shot_damage",
        hoodwink_bushwhack = "total_damage",
        hoodwink_sharpshooter = "max_damage",
        invoker_cold_snap = "freeze_damage",
        invoker_tornado = "base_damage",
        keeper_of_the_light_illuminate = "total_damage",
        kez_echo_slash = "katana_echo_damage",
        kez_raptor_dance = "base_damage",
        kunkka_torrent = "torrent_damage",
        largo_song_fight_song = "burst_damage",
        lina_dragon_slave = "dragon_slave_damage",
        lina_light_strike_array = "light_strike_array_damage",
        luna_lucent_beam = "beam_damage",
        magnataur_reverse_polarity = "polarity_damage",
        magnataur_shockwave = "shock_damage",
        magnataur_skewer = "skewer_damage",
        marci_companion_run = "impact_damage",
        marci_grapple = "impact_damage",
        marci_unleash = "pulse_damage",
        mars_arena_of_blood = "spear_damage",
        medusa_mystic_snake = "snake_damage",
        meepo_megameepo_fling = "fling_damage",
        meepo_poof = "poof_damage",
        mirana_arrow = "arrow_bonus_damage",
        monkey_king_primal_spring = "impact_damage",
        morphling_adaptive_strike_agi = "damage_base",
        nevermore_shadowraze1 = "shadowraze_damage",
        nevermore_shadowraze2 = "shadowraze_damage",
        nevermore_shadowraze3 = "shadowraze_damage",
        nyx_assassin_impale = "impale_damage",
        obsidian_destroyer_sanity_eclipse = "base_damage",
        ogre_magi_fireblast = "fireblast_damage",
        ogre_magi_unrefined_fireblast = "base_damage",
        omniknight_hammer_of_purity = "base_damage",
        phantom_assassin_stifling_dagger = "base_damage",
        phantom_lancer_spirit_lance = "lance_damage",
        primal_beast_onslaught = "knockback_damage",
        primal_beast_rock_throw = "base_damage",
        puck_dream_coil = "coil_initial_damage",
        pudge_dismember = "dismember_damage",
        pugna_nether_blast = "blast_damage",
        queenofpain_shadow_strike = "strike_damage",
        razor_plasma_field = "damage_max",
        ringmaster_impalement = "damage_impact",
        ringmaster_tame_the_beasts = "damage_max",
        ringmaster_wheel = "explosion_damage",
        sandking_epicenter = "epicenter_damage",
        sandking_scorpion_strike = "attack_damage",
        shadow_demon_demonic_purge = "purge_damage",
        shadow_demon_shadow_poison = "hit_damage",
        shredder_chakram = "pass_damage",
        shredder_whirling_death = "whirling_damage",
        skywrath_mage_arcane_bolt = "bolt_damage",
        slardar_slithereen_crush = "crush_damage",
        slark_dark_pact = "total_damage",
        slark_pounce = "pounce_damage",
        snapfire_firesnap_cookie = "impact_damage",
        storm_spirit_static_remnant = "static_remnant_damage",
        tidehunter_anchor_smash = "attack_damage",
        tidehunter_gush = "gush_damage",
        tinker_laser = "laser_damage",
        tiny_avalanche = "avalanche_damage",
        tiny_toss = "toss_damage",
        troll_warlord_whirling_axes_ranged = "axe_damage",
        tusk_snowball = "snowball_damage",
        undying_decay = "decay_damage",
        vengefulspirit_magic_missile = "magic_missile_damage",
        venomancer_noxious_plague = "impact_damage",
        venomancer_snakebite = "base_damage",
        venomancer_venomous_gale = "strike_damage",
        visage_soul_assumption = "soul_base_damage",
        visage_summon_familiars_stone_form = "stun_damage",
        void_spirit_aether_remnant = "impact_damage",
        void_spirit_astral_step = "pop_damage",
        windrunner_powershot = "powershot_damage",
        wisp_spirits = "hero_damage",
        witch_doctor_paralyzing_cask = "base_damage",
        zuus_arc_lightning = "arc_damage",
    },
    CRIT_ABILITIES = {
        phantom_assassin_coup_de_grace = "crit_bonus",
        skeleton_king_mortal_strike = "crit_mult",
        chaos_knight_chaos_strike = "crit_max",
        juggernaut_blade_dance = "blade_dance_crit_mult",
        brewmaster_drunken_brawler = "crit_multiplier",
        giant_wolf_critical_strike = "crit_mult",
        alpha_wolf_critical_strike = "crit_mult",
        special_bonus_20_crit_2 = "crit_multiplier",
        special_bonus_24_crit_2 = "crit_multiplier",
        special_bonus_30_crit_2 = "crit_multiplier",
        special_bonus_20_crit_15 = "crit_multiplier",
        special_bonus_50_crit_40 = "crit_multiplier",
    },
    CRIT_ITEMS = {
        item_greater_crit = "crit_multiplier",
        item_lesser_crit = "crit_multiplier",
        item_giant_maul = "crit_multiplier",
        item_imp_claw = "crit_multiplier",
    },
    ATTACK_NUKES = {
        tusk_walrus_punch = { crit = "crit_multiplier", flat = "bonus_damage" },
        mars_gods_rebuke = { crit = "crit_mult" },
        monkey_king_boundless_strike = { crit = "strike_crit_mult", flat = "strike_flat_damage" },
    },
    DAGONS = { "item_dagon", "item_dagon_2", "item_dagon_3", "item_dagon_4", "item_dagon_5" },
}
local updGuard = {}
do
    local key = "__better_armlet_inst"
    local function generation()
        if type(_G) ~= "table" then return nil end
        local manager = _G["CallbacksManager"]
        return type(manager) == "table" and tonumber(manager.load_count) or nil
    end
    local gen = generation()
    local prev = type(_G) == "table" and _G[key] or nil
    if type(prev) == "table" and prev.initialized and prev.gen == gen
        and (gen ~= nil or not prev.loaded) then
        if Log and type(Log.Write) == "function" then
            pcall(Log.Write, "[Better Armlet " .. BUILD .. "] Duplicate skipped. Active version " .. tostring(prev.ver))
        end
        return {}
    end
    local mine = { gen = gen, loaded = false, ver = "v" .. BUILD }
    function updGuard.claim()
        mine.initialized = true
        if type(_G) == "table" then _G[key] = mine end
    end
    function updGuard.owner()
        if not mine.initialized or not ownsBetterArmlet() then return false end
        if type(_G) == "table" and _G[key] ~= mine then return false end
        return gen == nil or gen == generation()
    end
    function updGuard.loaded()
        mine.loaded = true
    end
end

local widgets = {}
local ui_upd = {}
local shortcut,conflictHint,legacyHint
local menuInfo={}

do
    local section=UI.Create("Scripts","Scripts","Better Armlet")
    section:Icon("")
    local settingsPage=section:Create("Settings")

    local mainGroup = settingsPage:Create("ba_group", Enum.GroupSide.Left)

    local displayGroup = settingsPage:Create("at_group_pill", Enum.GroupSide.Right)

    mainGroup:Label("ba_version", "\u{f05a}")

    widgets.enable = mainGroup:Switch("at_enable", true, "")
    pcall(function() widgets.enable:ToolTip("at_enable_tip") end)
    do
        -- Read index 2 before a two-entry widget could clamp it to Custom (1).
        -- The temporary alias is removed synchronously, before the first draw.
        local choices={"at_auto_range","at_my_range"}
        choices[3]="at_old_auto_range"
        widgets.limits = mainGroup:Combo("at_limits", choices, 0)
        local saved=widgets.limits:Get()==1 and 1 or 0
        choices[3]=nil
        widgets.limits:Update(choices)
        if widgets.limits:Get()~=saved then widgets.limits:Set(saved) end
    end
    widgets.limits:ToolTip("at_limits_tip")
    local limits = widgets.limits:Gear("at_my_range")
    widgets.min_hp = limits:Slider("at_min_hp",200,500,200,"%d HP")
    widgets.max_hp = limits:Slider("at_max_hp",200,500,500,"%d HP")
    widgets.min_hp:ToolTip("at_bound_tip")
    widgets.max_hp:ToolTip("at_bound_tip")
    widgets.show_base=limits:Switch("ba_show_base",false)
    widgets.show_base:ToolTip("ba_show_base_tip")
    widgets.split_on=limits:Switch("ba_split",false)
    widgets.split_on:ToolTip("ba_split_tip")
    widgets.on_min=limits:Slider("ba_on_min",200,1200,200,"%d HP")
    widgets.on_max=limits:Slider("ba_on_max",200,1200,500,"%d HP")
    widgets.on_min:ToolTip("at_bound_tip")
    widgets.on_max:ToolTip("at_bound_tip")
    -- The status row is cosmetic and must not interrupt menu registration.
    pcall(function()
        local w=mainGroup:Label("ba_live")
        if w and w.Visible and w.ForceLocalization then menuInfo.live=w end
        if w and w.ToolTip then w:ToolTip("ba_live_tip") end
    end)
    widgets.rescue=mainGroup:Switch("ba_rescue",false)
    widgets.rescue:ToolTip("ba_rescue_tip")
    local calculationOptions = widgets.enable:Gear("at_gear_calc")
    widgets.hold = calculationOptions:Slider("at_hold", 0.5, 10.0, 3.0, "%.1f s")
    widgets.hold:Icon("")
    widgets.hold:ToolTip("at_hold_tip")
    widgets.debug = calculationOptions:Switch("at_debug", false, "")
    widgets.debug:ToolTip("at_debug_tip")
    widgets.history = calculationOptions:Switch("at_history",true)
    widgets.history:ToolTip("at_history_tip")

    widgets.stable = calculationOptions:Switch("at_stable_lower", true)
    widgets.stable:ToolTip("at_stable_tip")
    widgets.boots = calculationOptions:Switch("at_sabatons", true)
    widgets.boots:ToolTip("at_sabatons_tip")
    widgets.pair = calculationOptions:Switch("ba_pair",true)
    widgets.pair:ToolTip("ba_pair_tip")
    widgets.margin = mainGroup:Slider("at_margin", 0, 300, 60, "%d HP")
    widgets.margin:Icon("")
    widgets.margin:ToolTip("at_margin_tip")
    widgets.radius = mainGroup:Slider("at_radius", 600, 2000, 1200, "%d")
    widgets.radius:Icon("")
    widgets.radius:ToolTip("at_radius_tip")
    widgets.dot = mainGroup:Switch("at_dot",true)
    widgets.dot:ToolTip("at_dot_tip")
    widgets.onhit = mainGroup:Switch("at_onhit",true)
    widgets.onhit:ToolTip("at_onhit_tip")
    widgets.pill = displayGroup:Switch("at_pill", true, "")
    widgets.pill:ToolTip("at_pill_tip")
    widgets.badge=displayGroup:Switch("ba_badge",true)
    widgets.badge:ToolTip("ba_badge_tip")
    widgets.example=displayGroup:Switch("at_example",false)
    widgets.example:ToolTip("at_example_tip")
    local pillOptions = widgets.pill:Gear("at_gear_pill")
    widgets.mini = pillOptions:Switch("at_pill_mini", true)
    widgets.mini:ToolTip("at_pill_mini_tip")
    widgets.pill_scale = pillOptions:Slider("at_pill_scale", 65, 180, 90, "%d%%")
    widgets.pill_scale:Icon("")
    widgets.score = pillOptions:Switch("at_pill_score", false)
    widgets.score:ToolTip("at_pill_score_tip")
    widgets.damage = pillOptions:Switch("at_pill_damage", true)
    widgets.damage:ToolTip("at_pill_damage_tip")
    widgets.pill_cause = pillOptions:Switch("at_pill_cause", true, "")
    widgets.pill_cause:ToolTip("at_pill_cause_tip")
    widgets.pill_compact = pillOptions:Switch("at_pill_compact", true, "")
    widgets.pill_compact:ToolTip("at_pill_compact_tip")
    widgets.pill_blur = pillOptions:Switch("at_pill_blur", true, "")
    widgets.timeline = pillOptions:Switch("at_timeline", false)
    widgets.timeline:ToolTip("at_timeline_tip")
    widgets.layout=displayGroup:Combo("at_layout",{"at_row","at_column","at_duo","at_trio"},0)
    widgets.layout:ToolTip("at_layout_tip")
    local cells=widgets.layout:Gear("at_cells")
    widgets.space=cells:Slider("at_space",4,18,10,"%d px")
    widgets.dividers=cells:Switch("at_dividers",true)
    widgets.lock=cells:Switch("at_lock",false)
    widgets.expand=cells:Switch("at_expand",true)
    widgets.show_item_state=cells:Switch("at_state",true)
    widgets.timer=cells:Switch("at_timer",true)
    widgets.sources=cells:Slider("at_sources",1,settings.CAUSE_MAX,settings.CAUSE_MAX,"%d")
    widgets.theme=displayGroup:Combo("at_theme",{"at_classic","at_aurora","at_ember","at_frost","at_custom"},0)
    widgets.theme:ToolTip("at_theme_tip")
    local palette=widgets.theme:Gear("at_palette")
    widgets.accent1=palette:ColorPicker("at_accent1",Color(255,104,181,255))
    widgets.accent2=palette:ColorPicker("at_accent2",Color(125,149,255,255))
    widgets.backdrop=palette:ColorPicker("at_backdrop",Color(24,18,41,255))
    widgets.alpha=palette:Slider("at_alpha",30,100,72,"%d%%")
    widgets.corners=palette:Slider("at_corners",0,16,6,"%d px")
    widgets.fx=displayGroup:Combo("at_fx",{"at_still","at_wave","at_pulse","at_rainbow"},0)
    widgets.fx:ToolTip("at_fx_tip")
    widgets.speed=widgets.fx:Gear("at_motion"):Slider("at_speed",2,20,7,"%d s")
    widgets.meter=displayGroup:Switch("at_meter",false)
    widgets.meter:ToolTip("at_meter_tip")
    widgets.chance = displayGroup:Switch("at_chance", true, "")
    widgets.chance:ToolTip("at_chance_tip")
    widgets.notify = displayGroup:Switch("at_notify", true, "")
    widgets.notify:ToolTip("at_notify_tip")
    local notificationOptions = widgets.notify:Gear("at_gear_notify")
    widgets.notify_time = notificationOptions:Slider("at_notify_time", 1.0, 5.0, 2.5, "%.1f s")
    widgets.notify_time:Icon("")

    local updateGroup = settingsPage:Create("ba_group_update", Enum.GroupSide.Left)
    ui_upd.mode = updateGroup:Combo("ba_upd_mode", { "ba_upd_m_ask", "ba_upd_m_auto", "ba_upd_m_off" }, 0)
    ui_upd.mode:Icon("\u{f021}")
    ui_upd.mode:ToolTip("ba_upd_mode_tip")
    ui_upd.status = updateGroup:Label("ba_upd_status_lbl", "\u{f05a}")
    ui_upd.check = updateGroup:Button("ba_upd_check", function() end)
    ui_upd.check:Icon("\u{f019}")
    ui_upd.check:ToolTip("ba_upd_check_tip")
    ui_upd.changelog = updateGroup:Button("ba_upd_changelog", function() end)
    ui_upd.changelog:Icon("\u{f15c}")
    ui_upd.changelog:ToolTip("ba_upd_changelog_tip")
    ui_upd.reload = updateGroup:Button("ba_upd_reload", function() end)
    ui_upd.reload:Icon("\u{f2f1}")
    ui_upd.reload:ToolTip("ba_upd_reload_tip")
    ui_upd.reload:Visible(false)

    -- Older clients may throw even on a member lookup. The entire inventory
    -- of saved options must exist before any optional UI extension is tried.
    local function optional(name,build)
        local ok,value=pcall(build)
        menuInfo[name]=ok and (value and "ok" or "missing") or "error"
        if not ok and Log and Log.Write then
            pcall(Log.Write,"[Better Armlet "..BUILD.."] event=UI_OPTIONAL part="..name.." detail="..tostring(value))
        end
        if ok then return value end
    end
    shortcut=optional("bind",function()
        if not mainGroup.Bind then return end
        local w=mainGroup:Bind("ba_bind",Enum.ButtonCode.KEY_NONE or 0,"\u{f11c}")
        if w and w.IsDown then return w end
    end)
    if shortcut then
        optional("bind_tip",function() shortcut:ToolTip("ba_bind_tip") return true end)
    end
    conflictHint=optional("hint",function()
        local w=mainGroup:Label("ba_hint","\u{f071}")
        if w and w.ToolTip then pcall(function() w:ToolTip("at_enable_tip") end) end
        if w and w.Visible then w:Visible(false) return w end
    end)
    legacyHint=optional("legacy_hint",function()
        local w=mainGroup:Label("ba_hint_legacy","\u{f071}")
        if w and w.ToolTip then pcall(function() w:ToolTip("ba_hint_legacy_tip") end) end
        if w and w.Visible then w:Visible(false) return w end
    end)
end

local function finite(v)
    return type(v) == "number" and v == v and math.abs(v) < math.huge
end

local function clamp(v,lo,hi) return math.max(lo,math.min(hi,v)) end
local function number(v,fallback) if finite(v) then return v end return fallback end
local function valid(e) return e ~= nil and Entity.IsEntity(e) end
local function index(e)
    if not valid(e) then return nil end
    return number(Entity.GetIndex(e),nil)
end
local function origin(e)
    if not valid(e) then return nil end
    local pos=Entity.GetAbsOrigin(e)
    if pos and finite(pos.x) and finite(pos.y) then return pos end
end
local function distance(u,v)
    local p,q=origin(u),origin(v)
    if not p or not q then return math.huge end
    return math.sqrt((p.x-q.x)^2+(p.y-q.y)^2)
end
local function special(a,k)
    if not k or not valid(a) or not Entity.IsAbility(a) then return 0 end
    return number(Ability.GetLevelSpecialValueFor(a,k,-1),0)
end
local flags = {}
local function has(u,name)
    local flag=flags[name]
    if flag==nil then
        flag=Enum.ModifierState["MODIFIER_STATE_"..name] or false
        flags[name]=flag
    end
    return flag~=false and NPC.HasState(u,flag) or false
end
local function itemEnabled(item)
    return valid(item) and Entity.IsAbility(item) and Item.IsItemEnabled(item)
end
local function readyHero(u)
    return valid(u) and Entity.IsHero(u) and Entity.IsAlive(u)
end
local function tickInterval()
    local dt=GlobalVars.GetIntervalPerTick()
    if finite(dt) and dt>0 and dt<=0.2 then return dt,true end
    return 1/30,false
end
local function tickAt(t,dt)
    if GlobalVars.GetServerTick then
        local ok,k=pcall(GlobalVars.GetServerTick)
        if ok and finite(k) and k>0 and k==math.floor(k) then return k end
    end
    return math.floor(t/dt+math.min(.04,.0001+math.abs(t/dt)*1.3e-7))
end

local controls,combat,events,hud,script,periodic = {},{},{},{},{},{}
local bonus,history,planner,cadence={},{},{},{}
local view={version=0,life=0,visible=false,now=0,status="waiting",notifyUntil=0,holdLeft=0}
local function savedNumber(group,key,default)
    if db then
        local ok,value=pcall(function() return db[group.."."..key] end)
        if ok and finite(value) then return value end
    end
    local ok,value=pcall(legacy_value,"ReadFloat",group,key,default)
    if ok and finite(value) then return value end
    return default
end
function hud.saveNumber(group,key,value)
    if db then
        local ok,saved=pcall(function()
            local field=group.."."..key
            db[field]=value
            return db[field]
        end)
        if ok and finite(saved) and math.abs(saved-value)<0.00001 then return true end
    end
    local ok=pcall(legacy_value,"WriteFloat",group,key,value)
    return ok and math.abs(savedNumber(group,key,-1)-value)<0.00001
end
local state={
    clock=0,life=0,epoch=0,debug=false,view=view,seq=0,
    pos={x=clamp(savedNumber("better_armlet","pill_x",savedNumber("armlet_threshold","pill_x",0.5)),0,1),
         y=clamp(savedNumber("better_armlet","pill_y",savedNumber("armlet_threshold","pill_y",0.09)),0,1)}
}
local function readOption(self) return self.value end
-- These checks take a single enum flag. Some clients expose behavior
-- fields as floats. A malformed field must not abort the entire hero scan.
function state.behaviorFlag(bits,flag)
    return finite(bits) and bits>=0 and bits%1==0 and finite(flag) and flag>0
        and flag%1==0 and math.floor(bits/flag)%2==1
end
for name,item in pairs(widgets) do
    controls[name]={value=item:Get(),Get=readOption}
end
local function trace(fmt,...)
    if state.debug and Log and Log.Write then
        pcall(Log.Write,"[Better Armlet "..BUILD.."] "..string.format(fmt,...))
    end
end
local errors={}
local function report(where,err)
    local last=errors[where]
    if last and state.clock-last<5 then return end
    errors[where]=state.clock
    if Log and Log.Write then pcall(Log.Write,"[Better Armlet "..BUILD.."] "..where.." "..tostring(err)) end
end
local function guard(where,fn,...)
    local ok,res=pcall(fn,...)
    if not ok then report(where,res) end
    return ok,res
end

-- Adaptive values live in memory. Saved controls remain the user's baseline.
function state.margin() return state.autoMargin or controls.margin:Get() end
function state.radius() return state.autoRadius or controls.radius:Get() end
function state.hold() return state.autoHold or controls.hold:Get() end
function state.clearAuto()
    state.autoMargin,state.autoRadius,state.autoHold=nil,nil,nil
    state.autoLink,state.autoKeep,state.autoBusy,state.autoAt=nil,nil,nil,nil
    menuInfo.nextUpdate=nil
end
function state.splitStart()
    return controls.limits:Get()==1 and controls.split_on:Get()
end
function state.firstRange()
    local step=settings.STEP
    return math.ceil(controls.on_min:Get()/step)*step,math.floor(controls.on_max:Get()/step)*step
end
function state.firstThreshold(c)
    local low,high=state.firstRange()
    if low>high then return nil end
    local need=c and c.life==state.life and c.epoch==state.epoch and c.pressure
    if not finite(need) or need<=0 then return low end
    local step=settings.STEP
    return clamp(math.ceil((need+state.margin())/step)*step,low,high)
end
local function threshold(need,hasHits)
    if need<=0 and not hasHits then return settings.THR_MIN end
    return clamp(math.ceil((need+state.margin())/settings.STEP)*settings.STEP,
        settings.THR_MIN,settings.THR_MAX)
end
local function interruptLower()
    state.lowerSince,state.bandStart,state.bandLast,state.bandEnd=nil,nil,nil,nil
    state.lowerNext=nil
    view.holdLeft=0
end
local function invalidate()
    state.clearAuto()
    state.receipt=nil
    state.episode,state.receipt=nil,nil
    periodic.reset()
    bonus.reset()
    cadence.reset()
    combat.resetCasts()
    state.lastPing=nil
    state.launchAt=nil
    state.emergencyAt=nil
    state.lastHP=nil
    state.due=nil
    state.quickTick,state.dotQuickTick,state.shotDirty,state.shotExtraTick=nil,nil,nil,nil
    state.wake=nil
    state.fullTime=nil
    state.damageHold=nil
    state.samples=nil
    state.cycle=nil
    state.recoveryDirty,state.contactDirty,state.recheckAt=nil,nil,nil
    state.split,state.compareAt,state.noThreatAt=nil,nil,nil
    state.requests,state.prevented,state.atMaxQuiet=0,0,0
    state.dirty=false
    view.ctx,view.target,view.before=nil,nil,nil
    view.notifyUntil=0
    interruptLower()
end

local ARM,BOOTS="item_armlet","item_berserkers_sabatons"
local function menuField(name)
    return Menu.Find("Miscellaneous","In Game","Armlet Abuse","Main","Armlet Abuse",name)
end

local function readForm(me)
    local a,b=NPC.GetItem(me,ARM,true),NPC.GetItem(me,BOOTS,true)
    if a and b then return nil,"ambiguous" end
    local item=a or b
    if not item then return nil,"absent" end
    local key=a and ARM or BOOTS
    if not valid(item) or not Entity.IsAbility(item) or Ability.GetName(item)~=key then
        return nil,"waiting"
    end
    local id=index(item)
    if not id then return nil,"waiting" end
    return item,key,id,number(Item.GetAssembledTime(item),nil)
end
function state.sameStamp(a,b)
    return a==b or (finite(a) and finite(b) and math.abs(a-b)<0.01)
end
local function sameForm(me)
    local item,key,id,stamp=readForm(me)
    return item and item==state.itemRef and itemEnabled(item) and key==state.form and id==state.formId and state.sameStamp(stamp,state.formStamp)
        and (not state.purchase or (Item.GetPurchaseTime and state.sameStamp(Item.GetPurchaseTime(item),state.purchase)))
end

function state.range()
    local mode=controls.limits:Get()
    local low,high=settings.THR_MIN,settings.THR_MAX
    if mode==1 then
        low=math.ceil(controls.min_hp:Get()/settings.STEP)*settings.STEP
        high=math.floor(controls.max_hp:Get()/settings.STEP)*settings.STEP
    end
    if low>high then return nil,nil,"invalid" end

    return low,high
end
-- The external script is never a transport. Its switch is read only to avoid
-- sending competing orders. A missing child of a visible module is ambiguous.
local drive={owner=ownsBetterArmlet}
local function nativeState()
    local old=menuField("Включить фикс для абуза армлета")
    if old and old:Get()==true then return "legacy" end
    local w=menuField("Enable")
    if w==nil then
        local parent=Menu.Find("Miscellaneous","In Game","Armlet Abuse")
        if parent~=nil then return "unknown" end
        return "absent"
    end
    if w:Type()~=Enum.WidgetType.MenuSwitch then return "unknown" end
    local on=w:Get()
    if on==true then return "conflict" end
    if on~=false then return "unknown" end
    return "ok"
end
function drive.checkLink()
    if not drive.owner() then return "duplicate" end
    local ok,link=pcall(nativeState)
    if not ok then return "unknown" end
    if link=="absent" then
        if drive.sawNative then return "unknown" end
        drive.absentSince=drive.absentSince or view.now
        if view.now<drive.absentSince then drive.absentSince=view.now end
        return view.now-drive.absentSince>=1 and "ok" or "waiting"
    end
    drive.absentSince=nil
    if link=="conflict" or link=="ok" or link=="legacy" then drive.sawNative=true end
    return link
end
local function permissions(me)
    if not view.resetT then return "waiting" end
    if view.boots and not controls.boots:Get() then return "preview" end
    if view.block and view.block~="ok" then return view.block end
    if state.invalidWindow then return "missing" end
    if drive.pauseUntil and view.now<drive.pauseUntil then return "manual" end
    if drive.holdOff and view.itemOn==false then return "retry" end
    if has(me,"MUTED") then return "muted" end
    local _,_,issue=state.range()
    if issue then return issue end
    if view.itemOn==false and state.splitStart() and not drive.pending then
        local low,high=state.firstRange()
        if low>high then return "invalid" end
    end
    return "ok"
end
local function commit(ctx,desired,reason)
    if state.epoch~=ctx.epoch or state.life~=ctx.life or state.seq~=ctx.seq or not finite(desired) then return end
    local before=view.resetT
    if desired==before then return end
    view.resetT=desired
    trace("event=THRESHOLD seq=%d reason=%s old=%s reset_T=%s",ctx.seq,reason,tostring(before),tostring(desired))
end
-- Separate clocks for a source's physical contacts and its individual spells.
-- They time an existing estimate. They never add damage or confirm a missile.
do
    local max,min,abs=math.max,math.min,math.abs
    local hits,count={},0
    local deferred
    local inside,scratch,pollTick,pending,reason={},{}
    local function visible(u,hero)
        return valid(u) and Entity.IsNPC(u) and Entity.IsAlive(u)
            and not Entity.IsDormant(u) and not Entity.IsSameTeam(u,hero) and NPC.IsVisible(u)
    end
    function cadence.reset()
        hits,count={},0
        cadence.clearSwings()
        deferred=nil
        inside,scratch,pollTick,pending,reason={},{},nil,nil,nil
        cadence.rivals,cadence.inferredAt=0,nil
    end
    -- A duplicate, a pause in the series or a material speed change invalidates
    -- the previous phase. Keep only the three most recent complete intervals.
    function cadence.sample(row,delta,expected,tolerance)
        if not finite(delta) or not finite(expected) or expected<=0 or delta<=0
           or abs(delta-expected)>tolerance+.00001 then
            row.n,row.d1,row.d2,row.mid,row.error=0,nil,nil,nil,nil
            return
        end
        local a,b,c=delta,row.d1,row.d2
        row.d1,row.d2=a,b
        row.n=min(3,(row.n or 0)+1)
        if not b then row.mid=a
        elseif not c then row.mid=(a+b)*.5
        else row.mid=a+b+c-min(a,b,c)-max(a,b,c) end
        row.error=max(abs(expected-a),b and abs(expected-b) or 0,c and abs(expected-c) or 0)
    end
    local function dropSamples(id)
        if hits[id] then hits[id]=nil count=count-1 end
    end
    local function forget(id)
        if deferred then deferred[id]=nil end
        dropSamples(id)
    end
    function cadence.clearIntent()
        deferred=nil
    end
    function cadence.retarget(d)
        if not (count>0 or deferred) or not d.source or not d.target or GameRules.IsPaused() then return end
        local id=index(d.source)
        if not id or not hits[id] and not (deferred and deferred[id]) then return end
        local hero=Heroes.GetLocal()
        if not hero or d.target==hero or not valid(d.target) or index(d.target)==index(hero) then return end
        -- A new target invalidates a predicted swing. Previously launched
        -- projectiles still have independent records in events.collect.
        forget(id)
        state.dirty,state.contactDirty=true,true
    end
    -- Melee units produce no projectile on a target change. Forget ONLY
    -- a tracked attacker's timing, never a projectile already in flight.
    function cadence.otherHit(d)
        if count==0 and not cadence.hasSwings() then return end
        if not d.source or not d.target or d.ability
           or not finite(d.damage) or d.damage<=0
           or (type(d)=="table" and d.isAttack==false) then return end
        local id=index(d.source)
        cadence.cancelSwing(id)
        local r=id and hits[id]
        if r and r.melee and r.u==d.source then
            cadence.retarget(d)
            if not hits[id] then state.due=nil end
        end
    end
    local function fringe(period,dt)
        return min(period*.22,max(dt*3,period*.16))
    end
    local function trim(now)
        local oldest,when
        for id,r in pairs(hits) do
            if now<r.at then forget(id)
            elseif now>r.retire then dropSamples(id)
            elseif not when or r.at<when then oldest,when=id,r.at end
        end
        if count>=48 and oldest then dropSamples(oldest) end
    end
    local function changed(id,why)
        pending,reason=id,why
        state.dirty,state.due=true,nil
    end
    function cadence.arrival(u,hero,why)
        if not state.enabledItem or not view.drive or not readyHero(hero) or not visible(u,hero) or not Entity.IsHero(u) then return end
        local id=index(u)
        if id and inside[id]~=u and distance(u,hero)<=state.radius() then changed(id,why) end
    end
    -- Poll only hero identities between full scans. A direct shot, hit or
    -- animation can also wake a second update in the same server tick.
    function cadence.poll(hero,tick,full)
        if pollTick==tick and not full and not pending then return end
        pollTick=tick
        local list=Entity.GetHeroesInRadius(hero,state.radius(),Enum.TeamType.TEAM_ENEMY,false,true)
        if not list then
            cadence.rivals=0
            return nil,true,nil,"unavailable"
        end
        for id in pairs(scratch) do scratch[id]=nil end
        local n=0
        for _,u in ipairs(list) do
            if visible(u,hero) then
                local id=index(u)
                if id and not scratch[id] then
                    n=n+1
                    scratch[id]=u
                    if inside[id]~=u then
                        if inside[id] then forget(id) end
                        if not pending then pending,reason=id,"enter" end
                    end
                end
            end
        end
        local different=pending~=nil
        for id in pairs(inside) do
            if not scratch[id] then
                forget(id)
                different=true
                if not reason then reason="leave" end
            end
        end
        inside,scratch=scratch,inside
        local id,why=pending,reason
        pending,reason=nil,nil
        cadence.rivals=n
        if different then
            state.recheckAt=nil
            drive.result=nil
        end
        return list,different,id,why
    end
    -- A hit can arrive just outside the previous short forecast. The set
    -- used for a quick pass otherwise contains only enemies with damage rows.
    -- Revalidate contacts already visible in this tick's hero list.
    function cadence.revisit(c,consider)
        if count==0 then return end
        for id,u in pairs(inside) do
            local r=hits[id]
            if not c.scanned[id] and r and r.u==u and r.target==c.hero
                and r.melee and c.now>=r.at and c.now<=r.untilAt then
                consider(c,u,"hero")
            end
        end
    end
    -- A client may supply animation and HP updates but no OnEntityHurt.
    -- Do not manufacture a damage callback, proc count or confirmed target.
    -- Only move an existing melee estimate when both observations agree.
    local swings,liveSwings={},0
    local function clearSwing(id)
        if swings[id] then swings[id]=nil liveSwings=liveSwings-1 end
    end
    function cadence.hasSwings() return liveSwings>0 end
    cadence.cancelSwing=clearSwing
    function cadence.clearSwings()
        if liveSwings>0 then swings,liveSwings={},0 end
    end
    local function within(u,hero,dt)
        if not visible(u,hero) or not Entity.IsHero(u) or NPC.IsRanged(u)~=false or NPC.IsIllusion(u)
           or not NPC.GetTimeToFace then return false end
        local reach=number(NPC.GetAttackRange(u),0)+number(NPC.GetAttackRangeBonus(u),0)
            +number(NPC.GetHullRadius(u),0)+number(NPC.GetHullRadius(hero),0)
        if reach<=0 or distance(u,hero)>reach then return false end
        local face=NPC.GetTimeToFace(u,hero)
        return finite(face) and face>=0 and face<=dt
    end
    function cadence.windup(data,hero)
        local act=Enum.GameActivity
        if not act or not data or not finite(data.activity)
           or (data.activity~=act.ACT_DOTA_ATTACK and data.activity~=act.ACT_DOTA_ATTACK2) then return false end
        -- Ordinary animations are not ability releases. Avoid the ability scan.
        local u=data.unit
        if not state.enabledItem or not view.drive or not readyHero(hero) or GameRules.IsPaused()
           or not within(u,hero,tickInterval()) then return true end
        local id,t=index(u),GameRules.GetGameTime()
        if not id or not finite(t) then return true end
        local dt=tickInterval()
        local wind=NPC.GetAttackAnimPoint(u)
        local period=NPC.GetSecondsPerAttack and NPC.GetSecondsPerAttack(u,false)
        clearSwing(id)
        if not finite(period) or period<4*dt or period>4 or not finite(wind)
           or wind<dt or wind>=period or wind>1 then return true end
        if liveSwings>=16 then
            for key,r in pairs(swings) do if r.at+2*dt<t or r.born>t then clearSwing(key) end end
            if liveSwings>=16 then return true end
        end
        local previous=hits[id]
        if previous and previous.aligned and previous.u==u and previous.target==hero
           and controls.limits:Get()==0 and t+wind<previous.at+previous.period-dt-.001 then
            -- A new, early attack contradicted the old phase. Wake even
            -- between regular scans. A cancelled animation cannot restore
            -- the tighter interval and cannot close any other actor's shot.
            previous.aligned=nil
            if t+wind<previous.at+previous.period-fringe(previous.period,dt)-.001 then
                forget(id)
            end
            state.dirty,state.contactDirty,state.due=true,true,nil
        end
        swings[id]={u=u,hero=hero,born=t,at=t+wind,p=period,life=state.life,epoch=state.epoch}
        liveSwings=liveSwings+1
        return true
    end
    function cadence.windupEnd(data)
        if liveSwings==0 then return end
        local id=index(data.unit)
        local r=id and swings[id]
        if r and (data.snap or GameRules.GetGameTime()<r.at-tickInterval()) then clearSwing(id) end
    end
    function cadence.estimate(hero,t,dt,loss)
        if liveSwings==0 or loss<20 or events.hasShots() or not finite(loss)
           or not state.cycle or state.cycle.ramp or state.cycle.profileUnknown
           or state.cycle.badFrame or state.cycle.on~=true or drive.pending
           or (drive.pauseUntil and drive.pauseUntil>t) or GameRules.IsPaused() then return end
        local found,id,ambiguous
        for key,r in pairs(swings) do
            if r.hero~=hero or r.epoch~=state.epoch or r.life~=state.life or t<r.born or t>r.at+dt*1.5+.001 then
                clearSwing(key)
            elseif t>=r.at-dt-.001 then
                clearSwing(key)
                if found then ambiguous=true else found,id=r,key end
            end
        end
        if not found or ambiguous or count>=48 then return end
        local u=found.u
        if not within(u,hero,dt) or index(u)~=id or not NPC.IsAttacking or not NPC.IsAttacking(u) then return end
        local old=hits[id]
        if old and not old.inferred and t<=old.retire then return end
        local period=NPC.GetSecondsPerAttack(u,false)
        local raw=NPC.GetTrueMaximumDamage(u)
        local phys=NPC.GetArmorDamageMultiplier(hero)
        if not finite(period) or abs(period-found.p)>dt or not finite(raw) or not finite(phys)
           or phys<=0 or raw<=0 or abs(loss-raw*phys)>max(6,raw*phys*.16) then return end
        local prior=view.ctx
        if prior and (prior.castRisk or prior.castTail or prior.contactUncertain or prior.impact
           or prior.incomplete or prior.dotUnknown or prior.lateShot) then return end
        if old then
            if t-old.at<period-max(dt,period*.10) then forget(id) return end
            forget(id)
        end
        local at=min(t,found.at)
        hits[id]={u=u,target=hero,name=NPC.GetUnitName(u),n=0,at=at,period=period,melee=true,
           damage=loss,inferred=true,untilAt=at+period,retire=at+period, error=dt*2}
        count=count+1
        if deferred then deferred[id]=nil end
        state.dirty,state.contactDirty,state.due=true,true,nil
        cadence.inferredAt=t
        trace("event=BA_CONTACT_ESTIMATE t=%.4f source=%d loss=%.1f offset_ms=%d",t,id,loss,math.floor((t-found.at)*1000+.5))
    end
    function cadence.contact(d)
        if not state.enabledItem or not view.drive or not d or not finite(d.damage) or d.damage<=0
           or not readyHero(d.target) or GameRules.IsPaused() or not visible(d.source,d.target) then return end
        local u=d.source
        local swing=liveSwings>0 and swings[index(u)]
        if liveSwings>0 then clearSwing(index(u)) end
        cadence.arrival(u,d.target,"contact")
        if d.ability or (type(d)=="table" and d.isAttack==false) then return end
        local id=index(u)
        local now=GameRules.GetGameTime()
        if not id or not finite(now) then return end
        local period=NPC.GetSecondsPerAttack and NPC.GetSecondsPerAttack(u,false)
        if not finite(period) or period<=0 then
            local aps=NPC.GetAttacksPerSecond(u)
            period=finite(aps) and aps>0 and 1/aps or nil
        end
        if not finite(period) or period<=.055 or period>4 then forget(id) return end
        local dt=tickInterval()
        local slack=min(period*.24,max(dt*1.6,period*.10))
        local r=hits[id]
        if r and (r.inferred or r.u~=u or r.target~=d.target or r.name~=NPC.GetUnitName(u)
           or now<r.at or now>r.retire+.00001 or abs(period-r.period)>slack) then forget(id) r=nil end
        if not r then
            if count>=48 then trim(now) end
            r={u=u,target=d.target,name=NPC.GetUnitName(u),n=0}
            hits[id],count=r,count+1
        else
            local delta=now-r.at
            if delta<dt*.5 then return end
            -- Extra strikes can land before a normal swing recovers. Do not
            -- infer a free interval from such a strike or its next sample.
            if delta<period-slack then r.irregular=now+period+slack end
            -- Two mildly jittered intervals can disqualify an elective OFF.
            -- Never use them as a confirmed launch or to count extra damage.
            local pad=fringe(period,dt)
            if abs(delta-period)<=pad+.00001 then
                r.recent,r.older=delta,r.recent
            else
                r.recent,r.older=nil,nil
            end
            if now>r.untilAt then
                r.n,r.d1,r.d2,r.mid,r.error=0,nil,nil,nil,nil
            else
                cadence.sample(r,delta,period,slack)
            end
        end
        r.at,r.period,r.untilAt,r.damage=now,period,now+period+slack,d.damage
        r.retire=now+period+max(slack,fringe(period,dt))
        -- OnEntityHurt does not normally expose isAttack. Require the
        -- existing ability-free hostile contact AND a melee unit in reach.
        -- Do not infer this interval for missiles, reflected ranged hits,
        -- invisible heroes or a replacement unit with the same entity id.
        r.melee=false
        if Entity.IsHero(u) and NPC.IsRanged(u)==false and not NPC.IsIllusion(u)
           and not (r.irregular and now<r.irregular) then
            local reach=number(NPC.GetAttackRange(u),0)+number(NPC.GetAttackRangeBonus(u),0)
                +number(NPC.GetHullRadius(u),0)+number(NPC.GetHullRadius(d.target),0)
            r.melee=reach>0 and distance(u,d.target)<=reach+settings.RANGE_PAD
            -- A previous scan may have put this attack beyond its horizon.
            -- Refresh all nearby sources on contact, including a new rival.
            if r.melee then state.due=nil end
        end
        -- A single contact has a large timing allowance. Narrow only the
        -- next estimate after seeing this actor's wind-up and actual damage
        -- within one tick of the predicted contact, at the same attack speed.
        r.aligned=nil
        if r.melee and controls.limits:Get()==0 and swing and swing.u==u and swing.hero==d.target and swing.epoch==state.epoch
           and swing.life==state.life and abs(swing.at-now)<=dt+.001 and abs(swing.p-period)<=dt*.5
           and NPC.IsAttacking then
            local ok,active=pcall(NPC.IsAttacking,u)
            if ok and active==true then
                r.aligned=abs(swing.at-now)+abs(swing.p-period)
            end
        end
        if deferred then deferred[id]=nil end
        state.contactDirty,state.dirty=true,true
    end
    -- One absolute prediction per source. Only carry an imminent attack
    -- across a discontinuity; never carry an instruction to switch the item.
    local function remember(c,id,lo,hi,name)
        if not deferred then deferred={} end
        local q=deferred[id]
        if not q then q={} deferred[id]=q end
        q.lo,q.hi,q.name=c.now+lo,c.now+hi,name
        q.last,q.crossed,q.estimate,q.proven=c.now,nil,nil,nil
        return q
    end
    -- Never start an elective reset into an unfinished nearby wind-up.
    -- The fallback clock for one source does not clear a second source.
    local function approaching(c,x,plan)
        if liveSwings==0 or not finite(plan.slowFirst) or plan.slowFirst<=0 then return end
        for id,r in pairs(swings) do
            local left=r.at-c.now
            if left < -1.5*c.tick-.001 or r.born>c.now or r.epoch~=c.epoch or r.hero~=c.hero then
                clearSwing(id)
            elseif left<=plan.slowFirst+2*c.tick and within(r.u,c.hero,c.tick)
               and index(r.u)==id and NPC.IsAttacking and NPC.IsAttacking(r.u) then
                return id,max(0,left-c.tick),max(0,left+c.tick)
            end
        end
    end
    function cadence.review(c,x,plan)
        if not x.active or x.bonus<=0 or x.hp>x.bonus or x.hp<=1 then deferred=nil return end
        local wait=plan.reason=="defer" and plan.planned=="reset"
        local optional=plan.action=="reset" and not plan.useHeal and not x.burst
            and ((plan.reason=="pressure" and (plan.hold>0 or
                (controls.limits:Get()==0 and c.lateShot))) or plan.reason=="last_window")
        if not (optional or wait) then deferred=nil return end
        local now,dt=c.now,c.tick
        local edge=plan.slowFirst+dt
        local reason,actor,lo,hi
        if optional then
            local id,a,b=approaching(c,x,plan)
            if id then reason,actor,lo,hi="windup",id,a,b end
            if c.unpricedUntil and c.unpricedUntil>now then
                reason,actor,lo,hi="unpriced",nil,0,c.unpricedUntil-now
            end
        end
        if optional and c.lateShot and c.lateUntil>now then
            reason,actor,lo,hi="elapsed",c.lateShot,0,c.lateUntil-now
        end
        for i=1,#x.events do
            local e=x.events[i]
            local o=e.origin
            local id=o and o.sourceID
            if id and o.src=="attack" and e.eta and e.damage>0 then
                local a,b=max(0,e.eta-e.spread),e.eta+e.spread
                local q=deferred and deferred[id]
                if wait then
                    if a<=min(edge,plan.delay+dt) and (not q or q.seen~=c.seq or q.lo>now+a) then
                        q=remember(c,id,a,b,o.name)
                        q.seen=c.seq
                    end
                elseif e.confirmed or o.clock=="swing" then
                    if q then q.proven=c.seq end
                elseif o.canFollow~=false or c.lateShot==id then
                    local near=o.edgeLo and o.edgeLo<=edge and o.edgeHi>=0
                    if q and (now<q.last or now-q.last>min(.15,3*dt)+.001 or q.name~=o.name
                       or q.proven==c.seq) then q=nil end
                    if q and not q.crossed and now+a>q.hi+2*dt and a>edge then
                        q.crossed=true
                    end
                    if (near or c.lateShot==id) and not q then
                        q=remember(c,id,o.edgeLo or 0,o.edgeHi or c.lateUntil-now,o.name)
                        q.crossed=true
                    end
                    if q and q.crossed and q.seen~=c.seq then
                        -- The old timing expires. A distant estimate sliding
                        -- forward every tick is still weak evidence. Act on a
                        -- new contact, a reliable clock or an improved reserve.
                        local stale=not q.estimate or a>=q.estimate-dt*.5
                        q.seen,q.last,q.estimate=c.seq,now,a
                        if not reason and (now<=q.hi+dt or stale and plan.floor<(plan.nearHold or plan.hold)) then
                            reason,actor,lo,hi="jump",id,max(0,q.lo-now),max(0,q.hi-now)
                            if now>q.hi+dt then reason,lo,hi="stale",a,b end
                        end
                    end
                    if near and (not reason or actor==id and reason~="elapsed") then
                        reason,actor,lo,hi="rhythm",id,o.edgeLo,o.edgeHi
                    end
                end
            end
        end
        if deferred then
            local keep=false
            for id,q in pairs(deferred) do
                if q.proven==c.seq or q.seen~=c.seq then deferred[id]=nil else keep=true end
            end
            if not keep then deferred=nil end
        end
        if not reason then
            if optional then deferred=nil end
            return
        end
        plan.watch,plan.actor,plan.early,plan.late=reason,actor,lo,hi
        plan.action,plan.reason,plan.delay="hold","await_impact",dt
        plan.floor,plan.ending,plan.selected,plan.planned=plan.nearHold or plan.hold,plan.nearEnd or plan.holdFinal,nil,nil
    end
    local function phaseReason(s,value,reason)
        if s.phaseTrace then s.phaseTrace.reason=reason end
        return value
    end
    function cadence.next(s,p,launch,travel,ready)
        local u,c=s.u,s.ctx
        local id=index(u)
        local r=hits[id]
        if c.debug then
            local f=s.flight
            s.phaseTrace={period=finite(p) and p or nil,travel=travel,ready=ready,age=r and c.now-r.at,n=r and r.n,
                          mid=r and r.mid,closed=f and f.traceClosed}
        end
        -- The cooldown inferred from an old launch is not a disarm and does
        -- not prove that the projectile has reached us.
        s.canFollow=not (s.flight and s.flight.attack>0) and s.gap<=0 and (s.readyBeforeFlight or ready)<=c.tick
        if s.canFollow and (r or deferred and deferred[id]) and NPC.IsChannellingAbility
           and NPC.IsChannellingAbility(u) then s.canFollow=false end
        if not r then return phaseReason(s,launch,"none") end
        if not finite(p) or p<=0 then return phaseReason(s,launch,"period") end
        local slack=min(p*.24,max(c.tick*1.6,p*.10))
        if r.u~=u or r.target~=s.me or r.name~=NPC.GetUnitName(u)
            or c.now<r.at or abs(r.period-p)>slack then
            local why=c.now<r.at and "expired"
                or abs(r.period-p)>slack and "speed" or "identity"
            forget(id)
            return phaseReason(s,launch,why)
        end
        if c.now>r.retire+.00001 then
            -- Expiry invalidates the samples, not the evidence that the
            -- predicted attack is still unacknowledged on this same unit.
            dropSamples(id)
            return phaseReason(s,launch,"expired")
        end
        if s.canFollow and ready<=c.tick and r.older then
            local pad=fringe(p,c.tick)+.00001
            local a,b=r.recent,r.older
            if abs(a-p)<=pad and abs(b-p)<=pad and abs(a-b)<=pad then
                local lo,hi=r.at+min(a,b,p),r.at+max(a,b,p)
                if hi+c.tick>=c.now and hi+c.tick<launch+travel+c.now then
                    s.edgeLo,s.edgeHi=max(0,lo-c.now-c.tick),hi-c.now+c.tick
                end
            end
        end
        -- A real projectile already owns its own ETA. Do not add a phantom
        -- swing, retime a committed hit, or assume a hit across a disarm.
        if c.now>r.untilAt then return phaseReason(s,launch,"expired") end
        -- A melee contact already consumed this swing. Rebuilding the
        -- wind-up at every update used to keep two fresh attackers just
        -- inside the OFF window forever. Anchor the NEXT possible swing to
        -- the contact, with a conservative early edge, never a confirmed hit.
        if r.melee and s.melee and s.kind=="hero" and s.canFollow and ready<=c.tick
           and travel==0 and not s.flight and state.cycle and state.cycle.on then
            local trained=r.n>=2 and r.mid and abs(r.mid-p)<=slack
            local period=trained and (r.mid+p)*.5 or min(p,r.period)
            local eta=r.at+period-c.now
            if eta>0 then
                s.interval,s.samples=period,r.n
                s.edgeLo,s.edgeHi=nil,nil
                s.scatter=max(c.tick,r.error or 0,abs(period-p),trained and c.tick or fringe(p,c.tick))
                -- Leave the measured multi-hit clock and late, inferred or
                -- changed contacts alone. Never tighten across a new swing
                -- which is due earlier than the previous contact suggested.
                if not trained and r.aligned and controls.limits:Get()==0 and state.freshLock
                   and abs(r.period-p)<=c.tick*.5 and (r.error or 0)<=2*c.tick+.001 then
                    local spread=max(r.error or 0,c.tick+r.aligned+abs(r.period-p))
                    local nextSwing=swings[id]
                    if nextSwing and nextSwing.at<c.now+eta-spread then
                        spread=c.now+eta-nextSwing.at+c.tick
                    end
                    s.scatter=min(s.scatter,spread)
                end
                -- If only the early edge is in range, stress the horizon
                -- instead of dropping an entire possible hit at the border.
                if eta>c.horizon and eta-s.scatter<=c.horizon then
                    s.scatter=s.scatter-(eta-c.horizon)
                    eta=c.horizon
                end
                local left=eta-s.scatter-c.horizon
                if left>0 and left<=settings.TICK+c.tick then
                    local due=c.now+max(c.tick,left)
                    state.recheckAt=min(state.recheckAt or due,due)
                end
                s.contactClock=not trained
                s.inferred=r.inferred==true
                s.justHit=c.now-r.at<=min(.34,p*.5)
                if s.justHit and not trained then
                    c.openSwings=c.openSwings+1
                    c.openHit=max(c.openHit,r.damage)
                    c.openSum=c.openSum+max(r.damage,number(NPC.GetTrueMaximumDamage(u),0)*c.phys)
                    c.openEdge=min(c.openEdge,eta-s.scatter)
                    c.openWatch=max(c.openWatch,r.at+min(max(0,launch-ready),settings.ABUSE_RECOVER/3))
                end
                return phaseReason(s,max(ready,eta),trained and "used" or "melee")
            end
        end
        if r.n<2 then return phaseReason(s,launch,"samples") end
        if abs(r.mid-p)>slack then return phaseReason(s,launch,"scatter") end
        if s.flight and s.flight.attack>0 then return phaseReason(s,launch,"flight") end
        if s.gap>0 then return phaseReason(s,launch,"range") end
        if ready>c.tick then return phaseReason(s,launch,"ready") end
        if not s.canFollow then return phaseReason(s,launch,"channel") end
        local period=(r.mid+p)*.5
        local eta=r.at+period-c.now
        if eta<=0 then return phaseReason(s,launch,"past") end
        if eta<travel-c.tick then return phaseReason(s,launch,"travel") end
        if eta>c.horizon then return phaseReason(s,launch,"horizon") end
        local shifted=max(ready,eta-travel)
        if shifted+travel>c.horizon then return phaseReason(s,launch,"late") end
        s.interval,s.samples=period,r.n
        s.edgeLo,s.edgeHi=nil,nil
        s.scatter=max(c.tick,r.error or 0,abs(period-p),shifted-launch)
        return phaseReason(s,shifted,"used")
    end
end

-- A second, bounded timeline. Never add its events to the threshold, the HUD
-- or the ordinary damage total. It can only advance an otherwise idle reset.
do
    local O={}
    drive.outlook=O
    local min,max,abs=math.min,math.max,math.abs
    local eps=1e-5
    local function limit(a,at,reason)
        if not a.cut or at<a.cut then a.cut,a.block=at,reason end
    end
    function O.begin(c)
        c.future=nil
        local s=state.cycle
        if not s or not s.on or s.ramp or s.badFrame or s.profileUnknown or not state.freshLock
           or not view.drive or s.hp<=1 or s.hp>s.profile[6]+settings.THR_MAX
           or c.horizon>=1.5 or drive.pending then return end
        local a=c.tailPool or {}
        c.tailPool,c.future=a,a
        -- One extra first-to-last ramp interval. No additional unit scans.
        a.span=min(1.5,c.horizon+settings.ABUSE_RECOVER*5/6)
        a.n,a.count,a.total,a.last=0,0,0,0
        a.cut,a.block,a.why,a.test,a.base,a.follow=nil,nil,nil,nil,nil,0
        a.first,a.amount,a.source=nil,nil,nil
        a.lastSafe,a.earliest,a.recheck,a.baseNow,a.baseNext=nil,nil,nil,nil,nil
    end
    local function push(a,at,spread,amount,kind,confirmed,source,id,tag)
        if a.n>=16 or not finite(at) or not finite(spread) or not finite(amount)
           or amount<=0 or spread<0 or at<0 then
            limit(a,0,"capacity")
            return
        end
        local n=a.n+1
        local e=a[n] or {origin={}}
        a[n],a.n=e,n
        e.damage,e.kind,e.eta,e.spread,e.confirmed,e.scale=amount,kind,at,spread,confirmed,nil
        local r=e.origin
        r.src,r.sourceID,r.clock,r.kind,r.owner=source,id,tag,tag=="future_dot" and "dot" or tag,nil
        r.period,r.samples=nil,nil
        if confirmed then
            a.count,a.total=a.count+1,a.total+amount
            a.last=max(a.last,at)
            if not a.first or at<a.first then a.first,a.amount,a.source=at,amount,source end
        else
            a.follow=a.follow+1
        end
        return e
    end
    local function exposed(c,kind,eta,spread,attack)
        local magic=kind=="magic" and c.magicImmune or 0
        local locked=attack and c.attackImmune or 0
        if min(c.invul,c.banish,magic,locked)<0 then return false end
        return max(c.invul,c.banish,magic,locked)<max(0,eta-spread)
    end
    -- One timestamp for diagnostics, even beyond the action horizon.
    -- Never publish a vague phase estimate as a confirmed contact.
    function O.note(c,name,eta,spread,damage)
        if damage>0 and (not c.traceAt or eta<c.traceAt) then
            c.traceAt,c.tracePad,c.traceHP,c.traceName=eta,max(c.tick,spread or 0),damage,name
        end
    end
    function O.periodic(c,id,name,kind,amount,step,eta,left,spread,portion,current,separate,known)
        local a=c.future
        local pad=max(c.tick,spread or 0)
        if not a or eta>a.span+eps then
            if c.debug and known and not separate and finite(left) and eta+pad<left-eps
               and (not c.traceAt or eta<c.traceAt) and exposed(c,kind,eta,pad,false) then
                O.note(c,name,eta,pad,amount*c:previewMult(kind,eta,false))
            end
            return
        end
        if not known or not finite(left) or not finite(step) or step<=0 then
            limit(a,eta-pad,"phase")
            return
        end
        local s=state.cycle
        while eta<=a.span+eps and eta<=left+eps do
            if eta+pad>=left-eps or not exposed(c,kind,eta,pad,false) then
                limit(a,eta-pad,"expiry")
                return
            end
            local factor=c:previewMult(kind,eta,false)
            local raw=amount
            if separate then
                local alive=0
                for j=1,separate.instances do
                    local expiry=separate.stops[j]
                    if not finite(expiry) or abs(expiry-c.now-eta)<=pad+eps then
                        limit(a,eta-pad,"stack_expiry")
                        return
                    end
                    if expiry>c.now+eta then alive=alive+1 end
                end
                raw=amount*alive/separate.instances
            end
            local dmg=raw*factor
            if dmg>0 then
                local e=push(a,eta,pad,dmg,kind,true,name,id,"future_dot")
                if not e then return end
                e.origin.period=step
                if portion and portion>0 then
                    local coefficient=dmg*portion
                    local fixed=dmg-coefficient*(current and s.hp or s.cap)
                    if fixed<-eps then limit(a,eta-pad,"scale") return end
                    local q=e.formula or {}
                    e.formula,e.scale=q,q
                    q.fixed,q.lost,q.live=max(0,fixed),0,true
                    q.perMax,q.perHP=current and 0 or coefficient,current and coefficient or 0
                end
                if c.debug then O.note(c,name,eta,pad,dmg) end
            end
            eta=eta+step
        end
    end
    -- Already launched projectiles are distinct from possible repeat attacks.
    -- A mixed or repriced packet must enter the regular resolver first.
    function O.shot(c,p,eta,spread)
        local a=c.future
        if not a or eta>a.span+eps then return end
        local pad=max(c.tick,spread or 0)
        if p.spell=="item_brick" or p.bonus or not exposed(c,p.kind,eta,pad,p.attack) then
            limit(a,eta-pad,"projectile")
            return
        end
        local amount=p.raw*c:previewMult(p.kind,eta,p.attack)
        if amount>0 then push(a,eta,pad,amount,p.kind,true,p.spell,p.sid,"future_flight") end
    end
    function O.unresolved(c,eta)
        local a=c.future
        if a and eta<=a.span+c.tick then limit(a,eta-c.tick,"unresolved") end
    end
    -- Only a continuation of an already represented series can veto a plan.
    -- It cannot establish a lethal threat on its own or change the near ETA.
    function O.follow(c,s,eta,last,peak)
        local a=c.future
        if not a or eta>a.span+c.tick then return end
        if not last or not finite(s.p) or s.p<=.055 or not finite(peak) or peak<=0
           or last.scale or last.sourceID~=s.id or last.src~="attack" then
            limit(a,eta-c.tick,"follow")
            return
        end
        local pad=max(c.tick,last.spread or 0)
        while eta<=a.span+pad do
            if not push(a,eta,pad,peak,nil,false,"attack",s.id,"future_risk") then return end
            eta,pad=eta+s.p,pad+c.tick
        end
    end
    local function veto(p)
        if not p then return "-" end
        return p.veto or (p.floor>0 and "safe" or "risk")
    end
    local function compare(c,x,base,a)
        -- Match the double-buffered snapshot. A disappearing field (e.g.
        -- pulse credit or borrowed delay) must not leak into a later forecast.
        local y=a.probe or {events={}}
        a.probe=y
        for k in pairs(y) do if k~="events" then y[k]=nil end end
        for k,v in pairs(x) do if k~="events" then y[k]=v end end
        local rows=y.events
        -- Include the immediate follow-up after the last burn. The item
        -- cannot supply another first stage on that same contact.
        local endAt=a.span
        local n=#x.events
        for i=1,n do rows[i]=x.events[i] end
        for i=1,a.n do
            local e=a[i]
            if e.eta-e.spread<=endAt+eps then n=n+1 rows[n]=e end
        end
        for j=#rows,n+1,-1 do rows[j]=nil end
        y.audit,y.horizon,y.outlook=true,endAt,true
        y.heal=0
        local p=drive.solver.choose(y)
        a.test,a.lastSafe=p,p.lastSafe
        a.base,a.baseNow,a.baseNext=base.reason,veto(base.instant),veto(base.nextTick)
        local wait=p.waitPath
        -- Possible swings are strictly a stress test. We need timed loss in
        -- both hold paths, and an immediate reset that survives all four.
        if not wait or wait.normal>0 or wait.wide>0 then a.why="survives" return base end
        local stride=max(x.frame,x.tick)
        a.recheck=true
        local now=p.instant
        if not now or now.veto or now.floor<=0 or not p.lastSafe then
            a.why=veto(now)
            return base
        end
        -- Keep a tick in hand for sampling and revalidation. A later safe
        -- candidate is not scheduled: the next snapshot can cancel it.
        if p.lastSafe>stride+eps then a.why="later" return base end
        a.why="last_window"
        p.action,p.reason,p.delay,p.planned="reset","last_window",0,"reset"
        p.floor,p.ending,p.selected,p.useHeal=now.floor,now.ending,now,false
        p.extended,p.baseReason,p.lookTime=true,base.reason,endAt
        if controls.limits:Get()==0 then
            p.trigger=max(x.threshold,threshold(wait.spent,true))
        end
        p.nearHold,p.nearEnd=base.hold,base.holdFinal
        c.planRows=rows
        return p
    end
    function O.review(c,s,x,base)
        local a=c.future
        if not a or a.count==0 then return base end
        if base.action~="hold" or base.useHeal or x.burst or base.reason=="no_window"
           or base.reason=="recovering" or base.reason=="untimed" then
            a.why="primary" return base
        end
        if not x.active or x.bonus~=x.size or s.ramp or s.profileUnknown or x.hp<=1
           or x.hp>=x.bonus or x.hp>settings.THR_MAX or not state.freshLock or state.invalidWindow
           or (controls.limits:Get()==1 and x.hp>x.threshold) then
            a.why="bounds" return base
        end
        if x.partial or base.partial or c.uncertainTime or c.dotUnknown or c.contactUncertain
           or c.barrierUncertain or c.banish<0 or c.invul<0 or c.lateShot
           or (c.brickDamage or 0)>0 or #x.events+a.n>64 or x.frame>x.tick*2
           or not finite(x.jitter) or x.jitter>max(x.tick*2,.075) then
            a.why="uncertain" return base
        end
        if a.cut and a.cut<=a.span+eps then a.why=a.block return base end
        if a.total+c.need<x.hp and not c.scaled and x.loss<=0 then a.why="small" return base end
        return compare(c,x,base,a)
    end
end
local function installPeriodic()
    local min,max,floor=math.min,math.max,math.floor
    local defs,observed,groups,slots,seen,probed={},{},{},{},{},{}
    local nObserved,serial=0,0
    local spear="huskar_burning_spear"
    local function define(names,field,period,unit,flags,pct,kind)
        local spec={field=field,period=period,unit=unit or "dps",flags=flags or "",pct=pct,kind=kind}
        for name in names:gmatch("%S+") do defs[name]=spec end
    end
    define(spear,"burn_damage",1,"tick","stacks", "burn_damage_max_pct")
    define("viper_poison_attack","damage",1,"tick","stacks")
    define("viper_corrosive_skin viper_viper_strike venomancer_poison_sting dazzle_poison_touch doom_bringer_doom lone_druid_spirit_bear_entangle","damage",1)
    define("venomancer_venomous_gale","tick_damage","tick_interval","tick","direct")
    define("queenofpain_shadow_strike","duration_damage","damage_interval","tick","direct")
    define("venomancer_snakebite","tick_damage","damage_interval","tick","direct")
    define("venomancer_latent_poison","duration_damage","damage_interval","tick","direct")
    define("venomancer_noxious_plague",nil,"damage_tick_rate","dps","direct","damage_per_second")
    define("venomancer_poison_nova","damage_base",1,"dps","", "hp_damage")
    define("viper_nethertoxin","min_damage",.5,"dps","ramp")
    define("axe_battle_hunger","damage_per_second",1,"dps","conditional")
    define("gnoll_assassin_envenomed_weapon broodmother_sticky_snare doom_bringer_scorched_earth furion_curse_of_the_forest treant_natures_grasp ancient_apparition_cold_feet ancient_apparition_ice_vortex shredder_flamethrower","damage_per_second",1)
    define("ancient_apparition_ice_blast batrider_flamebreak","damage_per_second",1,"dps","direct")
    define("crystal_maiden_frostbite ember_spirit_searing_chains ember_spirit_flame_guard batrider_firefly phoenix_fire_spirits phoenix_launch_fire_spirit invoker_ice_wall invoker_ice_wall_ad dark_seer_ion_shell","damage_per_second","tick_interval")
    define("phoenix_icarus_dive","damage_per_second","burn_tick_interval")
    define("phoenix_supernova","damage_per_sec","tick_interval")
    define("bane_enfeeble","enfeeble_tick_damage","damage_tick_rate","tick")
    define("bane_fiends_grip","fiend_grip_damage","fiend_grip_tick_interval")
    define("ogre_magi_ignite","burn_damage",1)
    define("jakiro_dual_breath","burn_damage",.5,"dps","fire")
    define("jakiro_liquid_fire jakiro_liquid_ice","damage","tick_rate","dps","", "pct_health_damage")
    define("jakiro_macropyre dragon_knight_fireball black_dragon_fireball","damage","burn_interval")
    define("snapfire_mortimer_kisses snapfire_spit_creep dawnbreaker_celestial_hammer beastmaster_summon_raptor_attack","burn_damage","burn_interval","dps","direct")
    define("doom_bringer_infernal_blade","burn_damage",1,"dps","", "burn_damage_pct")
    define("abyssal_underlord_firestorm",nil,"burn_interval","dps","direct","burn_damage")
    define("ringmaster_impalement",nil,"tick_interval","dps","direct","bleed_health_pct")
    define("pudge_rot","rot_damage","rot_tick")
    define("pudge_dismember","dismember_damage",.5,"dps","strength")
    define("pugna_life_drain","life_drain","tick_rate")
    define("warlock_shadow_word ember_spirit_immolation","damage","tick_interval")
    define("shadow_shaman_shackles","total_damage","tick_interval","total")
    define("shredder_chakram shredder_chakram_2 earth_spirit_magnetize","damage_per_second","damage_interval","dps","direct")
    define("alchemist_acid_spray enigma_black_hole","damage","tick_rate")
    define("enigma_midnight_pulse","base_damage","tick_rate","dps","current","damage_percent")
    define("winter_wyvern_arctic_burn",nil,"tick_rate","dps","current","percent_damage")
    define("abaddon_frostmourne","curse_dps","curse_interval")
    define("faceless_void_time_dilation","damage_per_stack",1,"tick","stacks")
    define("death_prophet_spirit_siphon","damage",.5,"dps","", "max_health_damage_pct")
    define("sandking_sand_storm","sand_storm_damage","damage_tick_rate")
    define("sniper_shrapnel","shrapnel_damage",1)
    define("night_stalker_crippling_fear","dps","tick_rate")
    define("arc_warden_flux","damage_per_second","think_interval")
    define("invoker_chaos_meteor invoker_chaos_meteor_ad","burn_dps",1,"dps","direct stacks")
    define("lich_frost_shield","damage","interval","tick")
    define("silencer_curse_of_the_silent","damage",1,"dps","direct")
    define("skeleton_king_hellfire_blast","blast_dot_damage",1,"dps","direct")
    define("witch_doctor_maledict","base",1,"tick","partial")
    define("disruptor_thunder_strike","strike_damage","strike_interval","tick","direct")
    define("grimstroke_ink_creature","damage_per_second","tick_interval","dps","direct")
    define("furion_hedgerow","damage_per_tick","damage_tick_interval","tick")
    define("disruptor_kinetic_field disruptor_kinetic_fence","damage_per_second","tick_rate","dps","talent")
    define("dragon_knight_elder_dragon_form","corrosive_damage_per_second",1)
    define("medusa_gorgon_grasp","damage_pers","damage_interval","dps","direct")
    define("phoenix_sun_ray","base_damage","tick_interval","dps","partial","hp_perc_damage")
    define("juggernaut_blade_fury","blade_fury_damage","blade_fury_damage_tick")
    define("weaver_the_swarm","damage","attack_rate","tick")
    define("grimstroke_spirit_walk","damage_per_tick","tick_rate","tick","direct")
    define("bex_howling_mass","damage_per_second","damage_tick_rate")
    define("bex_eldritch_grasp","damage_per_second","think_interval","dps","partial direct")
    define("ringmaster_wheel","aura_damage","aura_tick_interval","dps","partial direct")
    define("necrolyte_heartstopper_aura",nil,1,"dps","partial","aura_damage")
    define("warlock_upheaval","damage_per_second","damage_tick_interval","dps","increase partial")
    define("mars_spear","shard_dps","shard_interval","dps","trail direct")
    define("ancient_apparition_death_rime","damage",1,"tick","stacks partial")
    define("tiny_avalanche","avalanche_damage","tick_interval","split","partial")
    define("item_mage_slayer","dps",1)
    define("item_orb_of_venom","damage","tick_interval","tick","",nil,"magic")
    define("item_urn_of_shadows","soul_damage_amount",1,"dps","",nil,"magic")
    define("item_spirit_vessel","soul_damage_amount",1,"dps","current","enemy_hp_drain","magic")
    define("item_radiance","aura_damage",1,"dps","aura",nil,"magic")
    define("item_cloak_of_flames","damage",1,"dps","aura",nil,"magic")
    define("item_witch_blade","int_damage_multiplier",1,"dps","intellect",nil,"magic")
    define("item_devastator","int_damage_multiplier",1,"dps","intellect",nil,"magic")
    define("item_blood_grenade","damage_over_time","tick_rate","dps","direct",nil,"magic")
    define("item_essence_distiller","soul_damage_amount",1,"dps","",nil,"magic")
    local uncertain={
        bloodseeker_rupture=true, treant_leech_seed=true, disruptor_static_storm=true,
        lina_slow_burn=true, brewmaster_cinder_brew=true, bloodseeker_blood_mist=true,
        hoodwink_bushwhack=true, dark_willow_bramble_maze=true, batrider_smoldering_resin=true,
        skywrath_mage_mystic_flare=true, leshrac_pulse_nova=true,
        sandking_epicenter=true, slark_dark_pact=true, kez_kazurai_katana=true,
        largo_croak_of_genius=true,
    }
    local byModifier={
        modifier_huskar_burning_spear_debuff=spear,
        modifier_viper_poison_attack_slow="viper_poison_attack",
        modifier_venomancer_poison_sting_ward="venomancer_poison_sting",
        modifier_jakiro_dual_breath_burn="jakiro_dual_breath",
    }
    for name in pairs(defs) do
        byModifier["modifier_"..name]=name
        byModifier["modifier_"..name.."_debuff"]=name
    end
    local function read(fn,...)
        if not fn then return end
        local ok,value=pcall(fn,...)
        if ok then return value end
    end
    local function value(a,k)
        if not k then return 0 end
        if k=="base" then return number(read(Ability.GetDamage,a),0) end
        return number(read(Ability.GetLevelSpecialValueFor,a,k,-1),0)
    end
    local function class(a)
        local t=read(Ability.GetDamageType,a)
        local d=Enum.DamageTypes
        if t==d.DAMAGE_TYPE_MAGICAL then return "magic" end
        if t==d.DAMAGE_TYPE_PHYSICAL then return "phys" end
        if t==d.DAMAGE_TYPE_PURE then return "pure" end
    end
    local function hasFlag(spec,flag) return spec.flags:find(flag,1,true)~=nil end
    function periodic.only(name)
        local spec=defs[name]
        return spec and not hasFlag(spec,"direct")
    end
    function periodic.known(name) return defs[name]~=nil or uncertain[name]==true end
    function periodic.mixed(name)
        local spec=defs[name]
        return spec and hasFlag(spec,"direct") and not hasFlag(spec,"partial")
    end
    local autoFields={"damage_per_second","damage_per_sec","dps","tick_damage","damage_per_tick","duration_damage","burn_dps","dot_damage"}
    local periodFields={"tick_interval","damage_interval","damage_tick_interval","damage_tick_rate","tick_rate","burn_interval","dot_tick_interval"}
    local function discover(a,name)
        local level=read(Ability.GetLevel,a) or 0
        if probed[name]==level then return end
        probed[name]=level
        for j,k in ipairs(autoFields) do
            if value(a,k)>0 then
                local step
                for _,p in ipairs(periodFields) do if value(a,p)>0 then step=p break end end
                local perHit=(j>=4 and j<=6) or j==8
                if perHit and not step then uncertain[name]=true return end
                define(name,k,step or 1,perHit and "tick" or "dps","partial direct")
                return defs[name]
            end
        end
    end
    function periodic.reset()
        for k in pairs(observed) do observed[k]=nil end
        for k in pairs(seen) do seen[k]=nil end
        for k in pairs(groups) do groups[k]=nil end
        for i=1,#slots do slots[i]=nil end
        for name in pairs(probed) do
            probed[name],defs[name],uncertain[name]=nil,nil,nil
        end
        nObserved=0
        state.dotDirty,state.dotLogAt,state.dotLast,state.dotTime=nil,nil,nil,nil
    end
    local function mark()
        state.dotDirty,state.dirty=true,true
    end
    function periodic.changed(m)
        if not m or not controls.dot:Get() then return end
        if read(Modifier.IsDebuff,m)==true then mark() return end
        local a=read(Modifier.GetAbility,m)
        local name=a and read(Ability.GetName,a)
        if name and (defs[name] or uncertain[name]) then mark() end
    end
    function periodic.hurt(d)
        if not controls.dot:Get() or not state.enabledItem or not d or not finite(d.damage) or d.damage<=0 then return end
        local me=Heroes.GetLocal()
        if not readyHero(me) or d.target~=me or not valid(d.source) or Entity.IsSameTeam(d.source,me)
            or not valid(d.ability) or not Entity.IsAbility(d.ability) or GameRules.IsPaused() then return end
        local a=d.ability
        local name,id,source=Ability.GetName(a),index(a),index(d.source)
        local now=GameRules.GetGameTime()
        if not name or not id or not source or not finite(now) or bonus.linked(source,name,now) then return end
        local s=observed[id]
        if not s then
            if nObserved>=48 then return end
            nObserved=nObserved+1
            s={}
            observed[id]=s
        end
        if s.at and (s.source~=source or s.name~=name or s.ref~=a or s.actor~=d.source or now<s.at) then
            s={}
            observed[id]=s
        end
        s.ref,s.actor=a,d.source
        local dt=s.at and now-s.at
        -- A changing stack count changes damage, not necessarily its schedule.
        -- Keep a separate clock only for a known cadence and a single source.
        local def=defs[name]
        local period=def and (type(def.period)=="string" and value(a,def.period) or def.period)
        if finite(period) and period>.055 and period<=4.1 then
            local slack=min(.055,period*.17)
            local same=s.source==source and s.name==name and s.ability==a and s.step==period
            cadence.sample(s,same and not s.same and dt or nil,period,slack)
            if same and not s.same and dt and math.abs(dt-period)<=slack then
                s.beats=min(12,(s.beats or 1)+1)
                s.scatter=max(math.abs(dt-period),s.error or 0)
            else
                s.beats,s.scatter=1,0
            end
            s.step,s.ability=period,a
        else
            s.beats,s.step,s.ability=nil,nil,nil
        end
        if s.name~=name or s.source~=source or not dt or dt<=.055 or dt>4.1 then
            if dt and dt>=0 and dt<=.055 and s.source==source and s.name==name then
                s.same=true
                s.beats=0
                s.run=0
                return
            end
            s.run,s.period=1,nil
        elseif s.same or math.abs(d.damage-s.damage)>max(3,s.damage*.28) then
            s.run,s.period=1,nil
        else
            local stable=s.period and math.abs(dt-s.period)<=max(.041,s.period*.12)
            s.run=stable and s.run+1 or 2
            s.period=stable and (s.period*2+dt)/3 or dt
        end
        s.name,s.source,s.at,s.damage,s.same=name,source,now,d.damage,false
        s.kind=class(a) or (def and def.kind)
        s.expires=now+min(4.3,(s.step or s.period or 4)+.09)
        if s.run>=3 or defs[name] then mark() end
    end

    local function unknown(c,name)
        c.dotActive,c.dotPartial=true,true
        c.dotUnknown=c.dotUnknown or name
    end
    local function collectOne(c,m,n)
        local debuff=read(Modifier.IsDebuff,m)
        if debuff==false then return n end
        local stop=read(Modifier.GetDieTime,m)
        if finite(stop) and stop>0 and stop<=c.now then return n end
        local caster=read(Modifier.GetCaster,m)
        if valid(caster) and Entity.IsSameTeam(caster,c.hero) then return n end
        local a=read(Modifier.GetAbility,m)
        local mod=read(Modifier.GetName,m) or ""
        local fallback=byModifier[mod]
        if fallback and (not valid(a) or not Entity.IsAbility(a)) and valid(caster) then
            local restored
            if fallback:sub(1,5)=="item_" then restored=read(NPC.GetItem,caster,fallback,true)
            else restored=read(NPC.GetAbility,caster,fallback) end
            if valid(restored) and Entity.IsAbility(restored) and read(Ability.GetName,restored)==fallback then a=restored end
        end
        if not valid(a) or not Entity.IsAbility(a) then
            if debuff and (fallback or mod:find("burn",1,true) or mod:find("poison",1,true) or mod:find("bleed",1,true)
                or mod:find("_dot",1,true) or mod:find("corrosive",1,true)) then unknown(c,mod) end
            return n
        end
        local name,id=Ability.GetName(a),index(a)
        if not name or not id then return n end
        if bonus.linked(index(caster),name,c.now) then return n end
        local spec=defs[name]
        if not spec and not uncertain[name] and debuff then spec=discover(a,name) end
        local obs=observed[id]
        if obs and (obs.name~=name or obs.ref~=a or obs.expires<c.now or obs.at>c.now
            or (valid(caster) and (obs.actor~=caster or index(caster)~=obs.source))) then obs=nil end
        if not spec and not obs and not uncertain[name] then
            if debuff and (mod:find("_burn",1,true) or mod:find("_bleed",1,true) or mod:find("_poison",1,true) or mod:find("_dot",1,true)) then unknown(c,name) end
            return n
        end
        if not debuff and not valid(caster) and not spec then return n end
        if spec and hasFlag(spec,"fire") and mod:find("ice",1,true) then return n end
        if spec and hasFlag(spec,"talent") and value(a,spec.field)<=0 and not obs then return n end
        if spec and hasFlag(spec,"trail") and not (mod:find("burn",1,true) or mod:find("trail",1,true)) then return n end
        if name=="ancient_apparition_cold_feet" and mod:find("freeze",1,true) then return n end
        if seen[m] then return n end
        seen[m]=true
        local count=max(0,floor(number(read(Modifier.GetStackCount,m),0)))
        local born=read(Modifier.GetCreationTime,m)
        if not finite(born) or born<=0 then born=read(Modifier.GetLastAppliedTime,m) end
        if not finite(born) or born<=0 then born=nil end
        local g=groups[id]
        if not g then
            n=n+1
            if n>64 then unknown(c,"overflow") return n end
            g=slots[n] or {}
            slots[n]=g
            groups[id]=g
            g.id,g.a,g.name,g.spec,g.caster,g.obs=id,a,name,spec,caster,obs
            g.count,g.instances,g.born,g.stop=count,1,born,stop
            g.positive=count>0 and 1 or 0
        else
            g.instances=g.instances+1
            if count>0 then g.positive=g.positive+1 end
            g.count=max(g.count,count)
            if finite(stop) then g.stop=max(number(g.stop,0),stop) end
            if finite(born) then g.born=min(number(g.born,born),born) end
        end
        -- Lifetimes for independent stack instances. A manager with its
        -- own aggregate count follows a different representation.
        if name==spear or (spec and hasFlag(spec,"conditional")) then
            g.stops=g.stops or {}
            g.stops[g.instances]=finite(stop) and stop>0 and stop or false
        end
        return n
    end
    local function estimate(c,g)
        local a,s,name=g.a,g.spec,g.name
        local step=type(s.period)=="string" and value(a,s.period) or s.period
        if not finite(step) or step<=0 or step>30 then return end
        local kind=class(a) or s.kind
        if not kind then return end
        if name=="jakiro_macropyre" and value(a,"pure_damage_type")>0 then kind="pure" end
        local raw=value(a,s.field)
        local portion,isCurrent
        if s.pct then
            isCurrent=hasFlag(s,"current")
            local health=isCurrent and Entity.GetHealth(c.hero) or Entity.GetMaxHealth(c.hero)
            if not finite(health) or health<=0 then return end
            local pct=value(a,s.pct)
            if name==spear and (pct<=0 or raw<=0) then unknown(c,name) end
            raw=raw+health*pct*.01
            if pct>0 and raw>0 and not hasFlag(s,"partial") then
                portion=pct*.01/raw
            end
        end
        if hasFlag(s,"intellect") then
            local intellect=valid(g.caster) and Hero and read(Hero.GetIntellectTotal,g.caster)
            if not finite(intellect) or intellect<=0 then return end
            raw=raw*intellect
        elseif hasFlag(s,"aura") then
            if valid(g.caster) and read(NPC.IsIllusion,g.caster) then
                raw=value(a,s.field.."_illusions")
            end
        elseif hasFlag(s,"strength") then
            if valid(g.caster) and Hero and Hero.GetStrengthTotal then
                raw=raw+number(read(Hero.GetStrengthTotal,g.caster),0)*value(a,"strength_damage")
            else c.dotPartial=true end
        elseif hasFlag(s,"ramp") then
            local age=max(0,c.now-number(g.born,c.now))
            raw=raw+max(0,value(a,"max_damage")-raw)*min(1,age/max(step,value(a,"max_duration")))
        elseif hasFlag(s,"increase") then
            local age=max(0,c.now-number(g.born,c.now))
            raw=min(value(a,"max_damage"),value(a,"base_damage")+raw*(floor(age/step)+1))
        end
        if hasFlag(s,"conditional") and value(a,"should_stack")>0 then
            raw=raw*max(1,g.instances,g.count)
        elseif hasFlag(s,"stacks") then
            local count=max(1,g.count)
            if name==spear then
                if g.count==0 then count=g.instances
                elseif g.count==1 and g.positive>1 then count=g.positive end
                c.spearRaw=c.spearRaw+g.count
                c.spearMods=c.spearMods+g.instances
                c.spears=c.spears+count
                if g.count==0 then c.dotPartial=true end
            elseif name=="viper_poison_attack" then
                local cap=value(a,"max_stacks")
                if cap>0 then count=min(count,cap) end
            end
            raw=raw*count
        end
        if s.unit=="total" then
            local duration=value(a,"channel_time")
            if duration<=0 then return end
            raw=raw/duration
        end
        if s.unit=="split" then
            local count=value(a,"tick_count")
            if count<=0 then return end
            raw=raw/count
        elseif s.unit~="tick" then raw=raw*step end
        if raw<=0 or not finite(raw) then return end
        return raw,step,kind,portion,isCurrent
    end
    -- Unknown phase of one regular effect: keep a damage interval, never
    -- fabricate a timestamp. Ticks at the exact expiry are only possible.
    local function boundedTicks(c,id,name,kind,amount,step,left)
        local finish=min(left,c.horizon)
        local magic=kind=="magic" and c.magicImmune or 0
        local blocked=max(0,c.invul,c.banish,magic)
        local duration=finish-blocked
        if duration<=0 then return end
        local q=duration/step
        local low,high=floor(q+.000001),max(1,math.ceil(q-.000001))
        if left<=c.horizon and math.abs(q-low)<.000001 then low=max(0,low-1) end
        if min(c.invul,c.banish,magic)<0 then
            c.incomplete=true
            low=0
        end
        if high>32 then
            unknown(c,name)
            c.incomplete=true
            high,low=32,min(low,32)
        end
        local mult=kind=="magic" and c.magic or kind=="phys" and c.phys or 1
        local damage=amount*mult
        if damage<=0 or not finite(damage) then return end
        c.dotMinTicks,c.dotMaxTicks=c.dotMinTicks+low,c.dotMaxTicks+high
        c.dotExtra=c.dotExtra+(high-low)*damage
        planner.phase(c,damage,step,blocked,finish,low,high,name,id)
        for i=1,low do c:add(name,"dot",id,damage,nil,name,kind,false) end
        c.dotDamage,c.dotTicks=c.dotDamage+low*damage,c.dotTicks+low
    end
    local function project(c,id,name,kind,amount,step,anchor,stop,measured,stacks,regular,spread,reliable,separate,portion,isCurrent)
        c.dotActive=true
        local eta
        if finite(anchor) and anchor<=c.now and c.now-anchor<3600 then
            local since=c.now-anchor
            eta=step*(floor((since+.00001)/step)+1)-since
        end
        local left=finite(stop) and stop>0 and stop-c.now or math.huge
        local uncertainPhase=not eta or stacks
        if uncertainPhase then
            c.dotPartial=true
            c.phaseSource=c.phaseSource or name
            if regular and not stacks then return boundedTicks(c,id,name,kind,amount,step,left) end
            eta=min(step,c.horizon,max(0,left))
        end
        local hits=0
        while eta<=left+.00001 and eta<=c.horizon+.00001 and hits<32 do
            local mult=c:mult(kind,eta,false)
            local adjusted=amount
            if separate and not uncertainPhase then
                local alive=0
                for j=1,separate.instances do
                    local expiry=separate.stops[j]
                    if not expiry or expiry>=c.now+eta-.00001 then alive=alive+1 end
                    if not expiry or math.abs(expiry-c.now-eta)<=c.tick then
                        reliable=false
                        c.dotPartial=true
                    end
                end
                adjusted=amount*alive/separate.instances
            end
            local damage=measured and (mult>0 and adjusted or 0) or adjusted*mult
            if damage>0 then
                local instant=eta
                if uncertainPhase then
                    instant=nil
                    planner.phase(c,damage,step,max(0,eta-step),eta,1,1,name,id)
                end
                local previous=#c.rows
                local fixed,perMax,perHP
                if reliable and portion and instant and not measured then
                    local ref=isCurrent and Entity.GetHealth(c.hero) or Entity.GetMaxHealth(c.hero)
                    if finite(ref) and ref>0 then
                        local rate=damage*portion
                        fixed=max(0,damage-rate*ref)
                        if isCurrent then perHP=rate else perMax=rate end
                    end
                end
                c:add(name,"dot",id,damage,instant,name,kind,false,nil,nil,fixed,nil,perMax,perHP)
                if #c.rows>previous then
                    local r=c.rows[#c.rows]
                    local obs=observed[id]
                    r.dotCertain=instant~=nil and not measured and reliable==true
                    if c.debug and r.dotCertain then
                        drive.outlook.note(c,name,instant,spread,damage)
                    end
                    r.owner=obs and obs.source or nil
                    r.clock=measured and "sample" or spread and "tick" or instant and "modifier" or "phase"
                    r.period,r.samples=step,obs and (measured and obs.run or obs.n) or 0
                end
                if spread and instant and #c.rows>previous then
                    c.rows[#c.rows].spread=spread
                    c.etaSpread=max(c.etaSpread,spread)
                end
                c.dotDamage=c.dotDamage+damage
                c.dotTicks=c.dotTicks+1
            end
            hits=hits+1
            eta=eta+step
        end
        if hits>=32 then unknown(c,name) end
        if not uncertainPhase and eta<=left+.00001 and eta>c.horizon then
            local at=c.now+eta-c.horizon
            if c.future or c.debug then
                drive.outlook.periodic(c,id,name,kind,amount,step,eta,left,spread,portion,isCurrent,separate,
                    not measured and reliable==true and (regular or spread~=nil))
                if c.future and eta>c.future.span then at=c.now+eta-c.future.span end
            end
            if not c.wake or at<c.wake then c.wake=at end
        end
    end
    local function apply(c,g)
        local s,obs=g.spec,g.obs
        if obs then obs.seen=serial obs.bound=true end
        if s then
            local raw,period,kind,portion,isCurrent=estimate(c,g)
            if raw then
                if hasFlag(s,"partial") then c.dotPartial=true end
                local anchor=g.born
                local synced=obs and not obs.same and obs.ability==g.a and obs.step==period
                    and (obs.beats or 0)>=2 and obs.at+period>c.now+.00001
                    and (not finite(g.born) or g.born<=obs.at+c.tick)
                local spread
                if synced then
                    anchor=obs.at
                    spread=max(c.tick,obs.scatter or 0,math.abs(period-(obs.mid or period)))
                    c.syncedDots=c.syncedDots+1
                end
                local rolling=not synced and ((hasFlag(s,"stacks") and (g.count~=1 or g.instances>1))
                    or (hasFlag(s,"conditional") and (g.count>1 or g.instances>1)))
                local regular=g.instances==1 and not (hasFlag(s,"partial") or hasFlag(s,"stacks")
                    or hasFlag(s,"conditional") or hasFlag(s,"ramp") or hasFlag(s,"increase")
                    or hasFlag(s,"current") or hasFlag(s,"trail") or hasFlag(s,"aura"))
                local separate
                if g.instances>1 and g.stops then
                    local instanceSpears=g.name==spear and g.count==1 and g.positive==g.instances
                    local independent=hasFlag(s,"conditional") and value(g.a,"should_stack")>0 and g.count<=1
                    if instanceSpears or independent then separate=g end
                end
                local reliable=not hasFlag(s,"partial") and not rolling and (regular or synced)
                    and (g.name~=spear or g.count>0)
                project(c,g.id,g.name,kind,raw,period,anchor,g.stop,false,rolling,regular,spread,reliable,separate,portion,isCurrent)
                return
            end
        end
        if obs and obs.run>=3 and obs.kind and obs.at+obs.period>c.now+.00001 then
            c.dotPartial=true
            project(c,g.id,g.name,obs.kind,obs.damage,obs.period,obs.at,g.stop,true,false)
        elseif s or uncertain[g.name] or (obs and obs.run>=2) then unknown(c,g.name) end
    end
    function periodic.collect(c)
        if not controls.dot:Get() then return end
        serial=serial+1
        for key in pairs(groups) do groups[key]=nil end
        for key in pairs(seen) do seen[key]=nil end
        local mods=NPC.GetModifiers(c.hero)
        if not mods then unknown(c,"modifiers") return end
        local n=0
        for i,m in ipairs(mods) do
            if i>192 or n>=64 then unknown(c,"overflow") break end
            n=collectOne(c,m,n)
        end
        for i=1,n do
            local g=slots[i]
            local before,phases=#c.rows,c.phaseCount
            local tail=c.future and c.future.n
            apply(c,g)
            local owner=index(g.caster)
            for j=before+1,#c.rows do c.rows[j].owner=owner or c.rows[j].owner end
            for j=phases+1,c.phaseCount do c.phases[j].owner=owner end
            if tail then
                for j=tail+1,c.future.n do c.future[j].origin.owner=owner end
            end
            g.a,g.caster,g.obs=nil,nil,nil
        end
        for id,obs in pairs(observed) do
            if c.now<obs.at or c.now>obs.expires or (obs.bound and obs.seen~=serial)
                or bonus.linked(obs.source,obs.name,c.now) then
                observed[id]=nil
                nObserved=nObserved-1
            elseif not obs.bound and obs.kind and obs.run>=4 and obs.period<=1.5 and obs.at+obs.period>c.now+.00001 then
                local overlaps=false
                for _,r in ipairs(c.rows) do
                    if r.src==obs.name or (r.sourceID==obs.source and (r.flight or r.src=="attack")) then overlaps=true break end
                end
                if not overlaps then
                    c.dotPartial=true
                    project(c,id,obs.name,obs.kind,obs.damage,obs.period,obs.at,obs.at+obs.period,true,false)
                end
            end
        end
    end
end
installPeriodic()

do
    local max,min,abs=math.max,math.min,math.abs
    local memory,used={},0
    local function read(fn,...)
        if not fn then return nil end
        local ok,v=pcall(fn,...)
        if ok then return v end
    end
    local function val(a,key)
        return max(0,number(read(Ability.GetLevelSpecialValueFor,a,key,-1),0))
    end
    local growth={
        viper_predator={field="damage",base=.24,step=.06,talent="special_bonus_unique_viper_predator_damage",delta=.35},
        mirana_celestial_quiver={field="bonus_damage",base=5,step=3,talent="special_bonus_unique_mirana_quiver_damage",delta=50}
    }
    local function scaled(u,a,name,k)
        local v,r=val(a,k),growth[name]
        if not r or k~=r.field or abs(v-r.base)>.00001 then return v end
        local level=read(NPC.GetCurrentLevel,u)
        if not finite(level) or level<1 then return v end
        local talent=read(NPC.GetAbility,u,r.talent)
        local add=valid(talent) and number(read(Ability.GetLevel,talent),0)>0 and r.delta or 0
        return v+(level-1)*r.step+add
    end
    local function kind(a)
        local k=read(Ability.GetDamageType,a)
        if k==Enum.DamageTypes.DAMAGE_TYPE_PHYSICAL then return "phys" end
        if k==Enum.DamageTypes.DAMAGE_TYPE_MAGICAL then return "magic" end
        if k==Enum.DamageTypes.DAMAGE_TYPE_PURE then return "pure" end
    end
    local orbs={
        ancient_apparition_chilling_touch="damage",clinkz_searing_arrows="damage_bonus",
        drow_ranger_frost_arrows="damage",silencer_glaives_of_wisdom="intellect_damage_pct",
        enchantress_impetus="distance_damage_pct",obsidian_destroyer_arcane_orb="mana_pool_damage_pct",
        mirana_celestial_quiver="bonus_damage",omniknight_hammer_of_purity="base_damage",
        bounty_hunter_jinada="bonus_damage",kunkka_tidebringer="damage_bonus"
    }
    local attached={
        viper_predator=true,antimage_mana_break=true,ursa_fury_swipes=true,
        life_stealer_feast=true,meepo_ransack=true,dragon_knight_wyrms_wrath=true,
        bounty_hunter_jinada=true,slardar_bash=true,sniper_headshot=true,
        faceless_void_time_lock=true,spirit_breaker_greater_bash=true,
        riki_backstab=true,riki_innate_backstab=true,spectre_desolate=true,
        item_diffusal_blade=true,item_disperser=true,omniknight_hammer_of_purity=true,
        mirana_celestial_quiver=true,storm_spirit_overload=true,templar_assassin_meld=true,
        zuus_lightning_hands=true,kunkka_tidebringer=true
    }
    function bonus.reset()
        memory,used={},0
    end
    function bonus.orb(name) return orbs[name]~=nil or name=="zuus_lightning_hands" end
    local function attackBehavior(a)
        local flag=Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_ATTACK
        local bits=flag and read(Ability.GetBehavior,a)
        return state.behaviorFlag(bits,flag)
    end
    local function proven(s,r,t)
        return r and r.pairs>=2 and t>=r.last and t-r.last<=s.ttl and r.serial==s.serial
    end
    function bonus.linked(id,name,now)
        if attached[name] or orbs[name] then return true end
        local s=memory[id]
        return s and proven(s,s.parts[name],now)
    end
    local function pair(s,r)
        if not s.at or abs(s.at-r.at)>.041 or r.serial==s.serial then return end
        local continuous=r.serial==s.serial-1 and s.at-r.last<=s.ttl
        r.pairs=continuous and r.pairs+1 or 1
        r.serial,r.last,r.amount=s.serial,s.at,r.pending
        if r.pairs>=2 then state.dirty,state.dotDirty=true,true end
    end
    function bonus.hurt(d)
        if not controls.onhit:Get() or not state.enabledItem or not finite(d.damage) or d.damage<=0 then return end
        local me,u=Heroes.GetLocal(),d.source
        if not readyHero(me) or d.target~=me or not valid(u) or not Entity.IsHero(u)
            or Entity.IsSameTeam(u,me) or GameRules.IsPaused() or NPC.IsIllusion(u) then return end
        local id,t=index(u),GameRules.GetGameTime()
        if not id or not finite(t) then return end
        local a=d.ability
        local name,damageType
        if a then
            if not valid(a) or not Entity.IsAbility(a) then return end
            name,damageType=Ability.GetName(a),kind(a)
            if not name or not damageType or periodic.known(name) or settings.ATTACK_NUKES[name] then return end
            if not attached[name] and not orbs[name] and not attackBehavior(a) and not read(Ability.IsPassive,a)
                and not read(Ability.IsInnatePassive,a) and not read(Ability.GetAutoCastState,a) then return end
        end
        local s=memory[id]
        if not s or s.unit~=u or s.name~=NPC.GetUnitName(u) or t<s.time then
            if not s and used>=40 then
                for k,v in pairs(memory) do if t-v.time>4 then memory[k]=nil used=used-1 end end
                if used>=40 then return end
            end
            if not s then used=used+1 end
            s={unit=u,name=NPC.GetUnitName(u),parts={},serial=0,n=0,ttl=2.2}
            memory[id]=s
        end
        s.time=t
        if not name then
            if s.at and t-s.at<.045 then return end
            s.at,s.serial=t,s.serial+1
            s.ttl=clamp(number(read(NPC.GetSecondsPerAttack,u,false),1)*1.6,.45,3)
            for _,r in pairs(s.parts) do pair(s,r) end
        else
            local r=s.parts[name]
            if not r then
                if s.n>=12 then return end
                r={kind=damageType,pairs=0,last=-100}
                s.parts[name]=r
                s.n=s.n+1
            end
            r.at,r.pending=t,d.damage
            pair(s,r)
        end
    end
    local function stacks(target,a)
        local n=0
        for _,m in ipairs(read(NPC.GetModifiers,target) or {}) do
            if read(Modifier.GetAbility,m)==a then n=max(n,number(read(Modifier.GetStackCount,m),0)) end
        end
        return n
    end
    function bonus.prepare(u,me)
        if not controls.onhit:Get() or not valid(u) or not Entity.IsHero(u) or NPC.IsIllusion(u) then return end
        return {id=index(u),broken=has(u,"PASSIVES_DISABLED"),native={},target=index(me)}
    end
    -- Read the attacker's real tally. Hits on other units count too, so a
    -- local counter of hits on our hero cannot establish a charged attack.
    local function chargedBash(u,a)
        local need=val(a,"attack_count")
        if need<1 or need%1~=0 or kind(a)~="phys" then return end
        local key="modifier_slardar_bash_active"
        local m=read(NPC.GetModifier,u,key)
        if not m then
            for _,candidate in ipairs(read(NPC.GetModifiers,u) or {}) do
                if read(Modifier.GetName,candidate)==key then m=candidate break end
            end
        end
        if not m or read(Modifier.GetAbility,m)~=a then return nil,nil,need end
        local caster=read(Modifier.GetCaster,m)
        if caster and caster~=u then return nil,nil,need end
        local n=read(Modifier.GetStackCount,m)
        if not finite(n) or n<0 or n%1~=0 then return nil,nil,need end
        if n~=need then return nil,n,need end
        -- Avoid adding any part that might already be in the shown bonus.
        return max(0,val(a,"bonus_damage")-max(0,number(read(NPC.GetBonusDamage,u),0))),n,need
    end
    function bonus.inspect(p,u,me,a,explicit)
        if not p or not valid(a) or not Entity.IsAbility(a) then return end
        local name=Ability.GetName(a)
        if not name or (not attached[name] and not orbs[name]) or not (number(read(Ability.GetLevel,a),0)>0) then return end
        local key=orbs[name]
        if key then
            if not explicit and (not read(Ability.GetAutoCastState,a) or (has(u,"SILENCED") and name~="omniknight_hammer_of_purity")
                or read(Ability.IsOwnersManaEnough,a)==false or read(Ability.IsActivated,a)==false) then return end
            local damage,ctype=scaled(u,a,name,key),kind(a)
            if not ctype then return end
            if name=="silencer_glaives_of_wisdom" then
                damage=damage*number(read(Hero.GetIntellectTotal,u),0)*.01
            elseif name=="enchantress_impetus" then
                local d=distance(u,me)
                if not finite(d) then return end
                damage=damage*min(val(a,"distance_cap"),d)*.01
            elseif name=="obsidian_destroyer_arcane_orb" then
                damage=damage*number(read(NPC.GetMana,u),0)*.01
            elseif name=="omniknight_hammer_of_purity" then
                local base=number(read(NPC.GetTrueMaximumDamage,u),0)-number(read(NPC.GetBonusDamage,u),0)
                damage=damage+max(0,base)*val(a,"bonus_damage")*.01
            elseif name=="bounty_hunter_jinada" or name=="kunkka_tidebringer" then
                damage=max(0,damage-max(0,number(read(NPC.GetBonusDamage,u),0)))
            end
            if damage>0 and (not p.orb or explicit) then
                p.orb,p.orbDamage,p.orbKind=name,damage,ctype
                p.explicitOrb=explicit==true
                p.cd=explicit and 0 or number(read(Ability.GetCooldown,a),0)
                p.reuse=number(read(Ability.GetCooldownLength,a),0)
                p.charges=max(0,number(read(Ability.GetCurrentCharges,a),0))
                if p.charges>0 then p.cd=0 end
                if not explicit and p.cd<=0 and p.charges==0 and read(Ability.IsReady,a)==false then p.orb=nil; p.explicitOrb=false end
            end
            return
        end
        if name=="zuus_lightning_hands" and read(Ability.GetToggleState,a) then
            local arc=read(NPC.GetAbility,u,"zuus_arc_lightning")
            if valid(arc) then p.arc=val(arc,"arc_damage")*val(a,"arc_lightning_damage_pct")*.01 end
        end
        if p.broken then return end
        if name=="viper_predator" then p.missing=scaled(u,a,name,"damage")
        elseif name=="slardar_bash" then p.bash,p.bashCount,p.bashNeed=chargedBash(u,a)
        elseif name=="life_stealer_feast" then p.maxPct=val(a,"hp_damage_percent")
        elseif name=="antimage_mana_break" then
            p.burn=val(a,"mana_per_hit")+val(a,"mana_per_hit_pct")*.01*number(read(NPC.GetMaxMana,me),0)
            p.burnMult=val(a,"percent_damage_per_burn")*.01
        elseif name=="ursa_fury_swipes" then
            p.fury,p.stacks=val(a,"damage_per_stack"),stacks(me,a)
        elseif name=="meepo_ransack" then p.steal=val(a,"health_steal_heroes")
        elseif name=="dragon_knight_wyrms_wrath" then p.fire=val(a,"magic_damage")
        end
    end
    local function clientPredictor(shared)
        local lib
        if shared then lib=_G and _G["LIB_DAMAGE_PREDICTION"]
        else lib=LIB_DAMAGE_PREDICTION end
        if (type(lib)=="table" or type(lib)=="userdata") and
            (type(lib.calculate_damage)=="function" or type(lib.committed_attack_damage)=="function") then
            return lib
        end
    end
    function bonus.predictor()
        return read(clientPredictor,false) or read(clientPredictor,true)
    end
    local function native(u,me,eta,committed,repeatHit)
        local lib=bonus.predictor()
        if not lib or not valid(u) or Entity.IsDormant(u) or not NPC.IsVisible(u) then return end
        local value
        if committed and not repeatHit then
            value=read(lib.committed_attack_damage,lib,u,me,eta)
        end
        if not finite(value) or value<=0 then
            if lib.calculate_outgoing_preview or lib.resolve_orb_composition then
                value=read(lib.calculate_damage,lib,u,me,eta,1,1,repeatHit,false)
            elseif not repeatHit then
                value=read(lib.calculate_damage,lib,u,me)
            end
        end
        if finite(value) and value>0 and value<100000 then return value end
    end
    -- Reject learned extras and non-empty bonus profiles, including any
    -- new type of on-hit damage the estimator may learn in the future.
    function bonus.plain(p,now)
        local m=memory[p.id]
        if m and m.n>0 and now>=m.time and now-m.time<=m.ttl then return false end
        for key in pairs(p) do
            if key~="native" and key~="broken" and key~="id" and key~="target" then return false end
        end
        return true
    end
    function bonus.launch(u,me,orb,eta)
        local p=bonus.prepare(u,me)
        if not p then return end
        for i=0,23 do
            local a=NPC.GetAbilityByIndex(u,i)
            if a then bonus.inspect(p,u,me,a,orb==a) end
        end
        if orb then bonus.inspect(p,u,me,orb,true) end
        p.committed=native(u,me,eta,true,false)
        local ok,ranged=pcall(NPC.IsRanged,u)
        if not ok or ranged~=true then p.unusualLaunch=true end
        return p
    end
    local function estimate(c,p,u,base,eta,slot,launch,flight)
        if not p or base<=0 or p.target~=index(c.hero) or not controls.onhit:Get() then return base end
        local me=c.hero
        local cap,hp=Entity.GetMaxHealth(me),Entity.GetHealth(me)
        local phys,mag,pure=0,0,0
        if finite(hp) and finite(cap) and cap>0 then
            phys=(p.missing or 0)*100*clamp(1-hp/cap,0,1)+(p.maxPct or 0)*cap*.01
        end
        if p.burn then
            local mana=number(read(NPC.GetMana,me),0)
            phys=phys+clamp(mana-slot*p.burn,0,p.burn)*p.burnMult
        end
        if p.fury then phys=phys+p.fury*(p.stacks+slot+1) end
        if slot==0 and p.bash then phys=phys+p.bash end
        mag,pure=(p.fire or 0)+(p.arc or 0),p.steal or 0
        local orbReady=p.orb and ((flight and p.explicitOrb) or (launch>=p.cd and (slot==0 or slot<p.charges or (p.charges==0 and p.reuse<=0)
            or (p.reuse>0 and launch>=p.cd+max(1,slot-max(1,p.charges)+1)*p.reuse))))
        if orbReady then
            if p.orbKind=="magic" then mag=mag+p.orbDamage
            elseif p.orbKind=="pure" then pure=pure+p.orbDamage
            else phys=phys+p.orbDamage end
        end
        local extra=phys*c.phys+pure
        if mag>0 then extra=extra+mag*c:mult("magic",eta,true) end
        local fixed,lost,perMax
        if ((p.missing or 0)>0 or (p.maxPct or 0)>0) and finite(hp) and finite(cap)
            and cap>0 and hp>=0 and hp<=cap and c.phys>0 then
            lost=(p.missing or 0)*100*c.phys
            perMax=(p.maxPct or 0)*.01*c.phys
            fixed=max(0,base+extra-lost*(1-hp/cap)-perMax*cap)
        end
        local method=extra>0 and "formula" or nil
        local s=memory[p.id]
        if s and s.unit==u and not p.broken and c.now>=s.time and c.now-s.time<=s.ttl then
            local learned=0
            for name,r in pairs(s.parts) do
                if name~="slardar_bash" and proven(s,r,c.now) and (not orbs[name] or (p.orb==name and orbReady))
                    and not (name=="viper_predator" and p.missing and p.missing>0)
                    and c:mult(r.kind,eta,true)>0 then
                    learned=learned+r.amount
                end
            end
            if learned>extra then extra,method=learned,"paired" end
        end
        local total=p.committed
        if not flight and valid(u) and c.nativeCalls<48 then
            local cache=p.native
            local ix=slot+1
            if cache[ix]==nil then
                c.nativeCalls=c.nativeCalls+1
                cache[ix]=native(u,me,eta,false,slot>0) or false
            end
            total=cache[ix]
        end
        if finite(total) and total>base+extra and not (c.magicImmune~=0 and c:blocked(c.magicImmune,eta)) then
            extra,method=total-base,"native"
        end
        return base+extra,extra,method,fixed,lost,perMax
    end
    function bonus.hit(...)
        local ok,total,extra,how,fixed,lost,perMax=pcall(estimate,...)
        if ok then return total,extra,how,fixed,lost,perMax end
        report("bonus",total)
        local c,_,_,base=...
        c.incomplete=true
        return base
    end
end

do
    local min, max, inf = math.min, math.max, math.huge
    local DT, B = Enum.DamageTypes, Enum.AbilityBehavior
    local function read(fn, ...)
        if not fn then return nil end
        local ok, v = pcall(fn, ...)
        if ok then return v end
        return nil
    end
    local function num(v)
        return finite(v) and max(0, v) or 0
    end
    local function flag(bits, mask)
        return state.behaviorFlag(bits,mask)
    end
    local function live(a)
        return a and (not Entity.IsAbility or Entity.IsAbility(a))
    end
    local function raw(u)
        return u and num(NPC.GetTrueMaximumDamage(u)) or 0
    end
    local function stacks(unit, a, untilTime)
        if not unit then return 0 end
        local count = 0
        for _, m in ipairs(NPC.GetModifiers(unit) or {}) do
            if read(Modifier.GetAbility, m) == a then
                local expires = read(Modifier.GetDieTime, m)
                if not untilTime or not finite(expires) or expires <= 0 or expires >= untilTime then
                    count = max(count, num(read(Modifier.GetStackCount, m)))
                end
            end
        end
        return count
    end
    local function enhanced(a, name, dmg)
        local k = settings.ATTACK_NUKES[name]
        local mult = k.crit and special(a, k.crit) or 0
        local flat = k.flat and special(a, k.flat) or 0
        if name == "mars_gods_rebuke" then flat = special(a, "bonus_damage_vs_heroes") end
        return dmg * (mult > 0 and mult / 100 or 1) + flat
    end
    local dagon = {}
    for _, name in ipairs(settings.DAGONS) do dagon[name] = true end
    local function spell(a, u, target, impact)
        local name = Ability.GetName(a)
        if periodic.only(name) then return 0,nil end
        if dagon[name] then return special(a, "damage"), "magic" end
        if settings.ATTACK_NUKES[name] then return enhanced(a, name, raw(u)), "phys" end
        local t = Ability.GetDamageType(a)
        local k = t == DT.DAMAGE_TYPE_MAGICAL and "magic"
            or t == DT.DAMAGE_TYPE_PHYSICAL and "phys"
            or t == DT.DAMAGE_TYPE_PURE and "pure"
            or t == DT.DAMAGE_TYPE_HP_REMOVAL and "removal"
        if not k then return 0, nil end
        local n
        if name == "bounty_hunter_shuriken_toss" then
            n = special(a, "bonus_damage")
        elseif name == "abaddon_death_coil" then
            n = special(a, "damage_heal")
        elseif name == "antimage_mana_void" then
            if target then
                local mp, cap = NPC.GetMana(target), NPC.GetMaxMana(target)
                if finite(mp) and finite(cap) then n = (cap - mp) * special(a, "mana_void_damage_per_mana") end
            end
        elseif name == "bristleback_quill_spray" then
            local cap = special(a, "max_damage")
            n = special(a, "quill_base_damage") + stacks(target, a, impact) * special(a, "quill_stack_damage")
            if cap > 0 then n = min(n, cap) end
        elseif name == "visage_soul_assumption" then
            local charges = min(stacks(u, a), special(a, "stack_limit"))
            n = special(a, "soul_base_damage") + charges * special(a, "soul_charge_damage")
        elseif name == "centaur_stampede" then
            n = special(a, "base_damage") + num(read(Hero and Hero.GetStrengthTotal, u)) * special(a, "strength_damage")
        elseif name == "skywrath_mage_arcane_bolt" then
            n = special(a, "bolt_damage") + num(read(Hero and Hero.GetIntellectTotal, u)) * special(a, "int_multiplier")
        elseif name == "earthshaker_echo_slam" then
            n = special(a, "echo_slam_initial_damage")
        elseif name == "mirana_arrow" then
            n = Ability.GetDamage(a)
        elseif name == "phantom_assassin_stifling_dagger" then
            n = special(a, "base_damage") + raw(u) * max(0, 100 + special(a, "attack_factor")) / 100
        elseif name == "slark_dark_pact" then
            n = special(a, "total_damage") / max(1, special(a, "total_pulses"))
        else
            local key = settings.ABILITY_DMG[name]
            if key then n = special(a, key)
            else
                n = Ability.GetDamage(a)
                if num(n) == 0 then n = special(a, "damage") end
            end
        end
        return num(n), k
    end
    function combat.rawSpell(a, u)
        if not live(a) then return 0, nil end
        return spell(a, u, Heroes.GetLocal())
    end

    local function imageScale(u)
        if not NPC.IsIllusion(u) then return 1 end
        for _, m in ipairs(NPC.GetModifiers(u) or {}) do
            local a = read(Modifier.GetAbility, m)
            local name = live(a) and Ability.GetName(a)
            local d = settings.ILLUSIONS[name]
            if d then
                local key = d.key or (NPC.IsRanged(u) and d.ranged or d.melee)
                local pct = read(Ability.GetLevelSpecialValueFor, a, key, -1)
                if finite(pct) then
                    return max(0, (pct + (d.abs and 0 or 100)) / 100)
                end
            end
        end
        return settings.ILLUSION_DEFAULT
    end
    local function criticals(u)
        if NPC.IsStructure(u) then return nil end
        local candidates
        local function consider(a, key)
            if not live(a) then return end
            local pct=special(a,key)
            if pct<=100 then return end
            candidates=candidates or {}
            candidates[#candidates+1]={mult=pct/100,ready=num(read(Ability.GetCooldown,a)),
                reset=num(read(Ability.GetCooldownLength,a))}
        end
        if not has(u,"PASSIVES_DISABLED") then
            for name,key in pairs(settings.CRIT_ABILITIES) do
                local a=NPC.GetAbility(u,name)
                if live(a) and Ability.GetLevel(a)>0 then consider(a,key) end
            end
        end
        if NPC.IsHero(u) then
            for name,key in pairs(settings.CRIT_ITEMS) do
                local a=NPC.GetItem(u,name,true)
                if live(a) and itemEnabled(a) then consider(a,key) end
            end
        end
        local wolf=NPC.GetAbility(u,"lycan_shapeshift")
        if live(wolf) and Ability.GetLevel(wolf)>0 then
            local since=read(Ability.SecondsSinceLastUse,wolf)
            if finite(since) and since>=special(wolf,"transformation_time") then
                candidates=candidates or {}
                candidates[#candidates+1]={mult=special(wolf,"crit_multiplier")/100,
                    ready=0,reset=0,expires=special(wolf,"duration")-since}
            end
        end
        return candidates
    end
    local function crit(list,eta)
        if not list then return 1 end
        local best
        for _,k in ipairs(list) do
            if k.ready<=eta and (not k.expires or k.expires>eta) and k.mult>1
                and (not best or k.mult>best.mult) then best=k end
        end
        if not best then return 1 end
        best.ready=eta+best.reset
        return best.mult
    end
    function combat.rawAttack(u, a)
        local n = raw(u) * imageScale(u)
        local name = live(a) and Ability.GetName(a)
        if settings.ATTACK_NUKES[name] then return enhanced(a, name, n) end
        return n > 0 and n * crit(criticals(u), 0) or 0
    end

    local delays = {
        centaur_hoof_stomp="windup_time", lion_finger_of_death="damage_delay",
        lina_laguna_blade="damage_delay",
        slark_dark_pact="delay", gyrocopter_homing_missile="pre_flight_time",
        lina_light_strike_array="light_strike_array_delay_time", kunkka_torrent="delay",
        pugna_nether_blast="delay", storm_spirit_static_remnant="static_remnant_delay",
        void_spirit_astral_step="pop_damage_delay", visage_summon_familiars_stone_form="stun_delay",
        grimstroke_ink_creature="latch_duration", grimstroke_spirit_walk="buff_duration",
    }
    local speeds = {
        queenofpain_sonic_wave="speed",
        vengefulspirit_magic_missile="magic_missile_speed", abaddon_death_coil="missile_speed",
        sven_storm_bolt="bolt_speed", bounty_hunter_shuriken_toss="speed", mirana_arrow="arrow_speed",
        skywrath_mage_arcane_bolt="bolt_speed", visage_soul_assumption="bolt_speed",
        phantom_assassin_stifling_dagger="dagger_speed", phantom_lancer_spirit_lance="lance_speed",
        chaos_knight_chaos_bolt="chaos_bolt_speed", lina_dragon_slave="dragon_slave_speed",
        magnataur_shockwave="shock_speed", medusa_mystic_snake="initial_speed",
        nyx_assassin_impale="speed", witch_doctor_paralyzing_cask="speed",
        venomancer_venomous_gale="speed", windrunner_powershot="arrow_speed",
        invoker_tornado="travel_speed", dark_willow_terrorize="destination_travel_speed",
    }
    local radii = {
        earthshaker_echo_slam="echo_slam_damage_range", slardar_slithereen_crush="crush_radius",
        lina_light_strike_array="light_strike_array_aoe", magnataur_reverse_polarity="pull_radius",
        mars_gods_rebuke="radius", shredder_whirling_death="whirling_radius",
        storm_spirit_static_remnant="static_remnant_damage_radius", dazzle_shadow_wave="damage_radius",
        sandking_epicenter="epicenter_radius_base", puck_dream_coil="coil_radius",
        visage_summon_familiars_stone_form="stun_radius", hoodwink_bushwhack="trap_radius",
    }
    local function block(u, key)
        if not has(u, key) then return 0 end
        local id = Enum.ModifierState["MODIFIER_STATE_" .. key]
        if not id then return inf end
        local data = read(NPC.GetStatesDuration, u, {[id] = true}, true)
        local v = data and data[id]
        return finite(v) and v >= 0 and v or inf
    end
    local function approach(s, range)
        if s.d <= range then return 0 end
        if s.speed <= 0 then return inf end
        return max(s.free,s.root) + (s.d - range) / s.speed
    end
    local function towerAims(s, reach)
        local target = read(Tower and Tower.GetAttackTarget, s.u)
        if target and valid(target) then return index(target) == index(s.me) end
        for _, other in ipairs(Entity.GetUnitsInRadius(s.u, reach, Enum.TeamType.TEAM_ENEMY, true, true) or {}) do
            if valid(other) and Entity.IsAlive(other) and NPC.IsCreep(other) and not NPC.IsHero(other) then
                return false
            end
        end
        return true
    end
    local function attackPlan(s)
        local u, ctx = s.u, s.ctx
        local base = NPC.GetAttackRange(u)
        if not finite(base) then ctx.incomplete = true return end
        local range = base + num(NPC.GetAttackRangeBonus(u)) + num(NPC.GetHullRadius(u))
        local reach = range + num(NPC.GetHullRadius(s.me)) + settings.RANGE_PAD
        local walk = approach(s, reach)
        if walk > ctx.horizon then return end
        if s.kind == "tower" and not towerAims(s, range) then return end
        local available = max(s.free, block(u, "DISARMED"))
        if available > ctx.horizon then return end
        local p = read(NPC.GetSecondsPerAttack, u, false)
        if num(p) == 0 then
            local aps = num(read(NPC.GetAttacksPerSecond, u))
            if aps <= 0 then return end
            p = 1 / aps
        end
        local windup = num(read(NPC.GetAttackAnimPoint, u))
        local gap = max(0, s.d - reach)
        local ready=max(available,s.free+s.face,walk)
        s.readyBeforeFlight=ready
        local launch = ready + windup
        if s.flight and finite(s.flight.latest) then
            ready=max(ready,s.flight.latest+p-ctx.now)
            launch = max(launch,ready)
        end
        local ranged=NPC.IsRanged(u)
        s.melee=ranged==false
        local speed = ranged and num(read(NPC.GetAttackProjectileSpeed, u)) or 0
        local travel = speed > 0 and min(s.d, reach) / speed or 0
        s.gap=gap
        launch=cadence.next(s,p,launch,travel,ready)
        if launch + travel > ctx.horizon then
            if ctx.future then drive.outlook.unresolved(ctx,launch+travel) end
            return
        end
        s.p, s.launch, s.travel, s.gap, s.windup = p, launch, travel, gap, windup
        if gap>0 then s.walkBegin,s.walkEnd=max(s.free,s.root),walk end
    end
    -- IsInAbilityPhase proves the enemy started a cast, not whom it targets.
    -- Keep its time separate from projectile confirmation and attack rhythm.
    local clocks={}
    function combat.resetCasts() clocks={} combat.cancelAt=nil state.castScan=nil end
    function combat.castHurt(h)
        if not h.source or not h.ability or not finite(h.damage) or h.damage<=0 then return end
        local id=index(h.source)
        local r=id and clocks[id]
        if r and r.unit==h.source and r.ability==h.ability and r.delay and r.epoch==state.epoch then
            local now=GameRules.GetGameTime()
            if finite(now) and math.abs(now-r.at-r.delay)<=2*tickInterval()+.001 then
                clocks[id]=nil
                state.dirty,state.contactDirty=true,true
            end
        end
    end
    function combat.notice(u,a,now,cp)
        local id=index(u)
        if not id or not finite(cp) or cp<0 or cp>5 then return end
        local r=clocks[id]
        if r and r.unit==u and r.ability==a and r.epoch==state.epoch
           and r.born<=now and (now<=r.at+.001 or r.last and now-r.last<=.11) then return r end
        r={unit=u,ability=a,epoch=state.epoch,born=now,at=now+cp}
        clocks[id]=r
        return r
    end
    local function phaseTime(s,a,cp)
        local c=s.ctx
        local r=combat.notice(s.u,a,c.now,cp)
        if not r then return cp,false end
        local release=read(Ability.GetCastStartTime,a)
        -- Local references describe both a finish stamp and an onset stamp.
        -- Never give ourselves more time on successive scans of one cast.
        if finite(release) and release>=c.now and release<=c.now+cp+c.tick then
            r.at=min(r.at,release)
            r.timed=true
        elseif finite(release) and release>0 and release<c.now and release+cp>=c.now then
            r.at=min(r.at,release+cp)
            r.timed=true
        end
        if r.animated and not r.timed then r.at=min(r.at,r.born+cp) end
        r.last=c.now
        state.recheckAt=c.now+c.tick
        return max(0,r.at-c.now),r.timed==true or r.animated==true,r
    end
    -- A delayed strike may still be pending after the phase disappears.
    -- Keep a short veto only on observed use. Cancelling leaves no tail.
    function combat.afterCasts(c)
        for id,r in pairs(clocks) do
            local u,a=r.unit,r.ability
            if r.epoch~=c.epoch or c.now<r.born or c.now>r.at+(r.delay or 0)+c.tick
               or not valid(u) or index(u)~=id or not valid(a) or not live(a)
               or not Entity.IsAlive(u) or Entity.IsDormant(u) or not NPC.IsVisible(u)
               or Entity.IsSameTeam(c.hero,u) then
                clocks[id]=nil
            elseif r.last~=c.now then
                if read(Ability.IsInAbilityPhase,a) then
                    if r.at<c.now then r.at=c.now end
                elseif r.delay and r.name and r.raw and r.last and c.now>=r.at-c.tick-.001 then
                    local age=read(Ability.SecondsSinceLastUse,a)
                    if finite(age) and age>=0 and age<=r.delay+c.tick and math.abs(c.now-age-r.at)<=2*c.tick+.001 then
                        local eta=r.delay-age
                        local f=c.flights[id]
                        local duplicate=f and f.spells and f.spells[r.name]
                        for _,e in ipairs(c.rows) do
                            if e.sourceID==id and e.src==r.name then duplicate=true break end
                        end
                        if not duplicate and eta>=-c.tick then
                            local n=#c.rows
                            c:add(r.hero,"hero",id,r.raw*c:mult(r.kind,max(0,eta),false),max(0,eta),r.name,r.kind,false)
                            if #c.rows>n then
                                c.rows[n+1].spread=c.tick
                                c.rows[n+1].lingering=true
                                c.castTail=true
                            end
                            state.recheckAt=c.now+c.tick
                        end
                    elseif c.now>r.at+c.tick then clocks[id]=nil end
                elseif c.now>r.born+c.tick or r.last then clocks[id]=nil end
            end
        end
    end
    local function spellPlan(s, a, item)
        if not live(a) then return end
        if not item and (Ability.GetLevel(a) <= 0 or Ability.IsPassive(a) or Ability.IsHidden(a)) then return end
        if item and not itemEnabled(a) then return end
        local name = Ability.GetName(a)
        if settings.NUKE_SKIP[name] or (s.flight and s.flight.spells and s.flight.spells[name]) then return end
        local phase = not item and read(Ability.IsInAbilityPhase, a)
        if phase then s.casting=true end
        if name=="huskar_inner_fire" and not phase then return end
        if periodic.only(name) or (controls.onhit:Get() and bonus.orb(name)) then return end
        if not phase and (read(Ability.IsActivated, a) == false or not Ability.IsOwnersManaEnough(a)) then return end
        local bits = read(Ability.GetBehavior, a) or 0
        local free = s.free
        if item then free = max(free, s.mute)
        elseif not flag(bits, B.DOTA_ABILITY_BEHAVIOR_IGNORE_SILENCE) then free = max(free, s.silence) end
        if not phase and not Ability.IsReady(a) and num(read(Ability.GetCurrentCharges, a)) == 0 then
            local cd = read(Ability.GetCooldown, a)
            if num(cd) == 0 then return end
            free = max(free, cd)
        end
        local ctx, u = s.ctx, s.u
        if free > ctx.horizon then return end
        local cp = num(read(Ability.GetCastPoint, a))
        local delay = delays[name] and special(a, delays[name]) or 0
        if name == "windrunner_powershot" then
            if not phase then return end
        end
        local selfCast = flag(bits, B.DOTA_ABILITY_BEHAVIOR_NO_TARGET)
        local point = flag(bits, B.DOTA_ABILITY_BEHAVIOR_POINT)
        local range = num(read(Ability.GetCastRange, a))
        if name == "zuus_thundergods_wrath" then range = inf
        elseif name == "tidehunter_anchor_smash" then
            range = num(NPC.GetAttackRange(u)) + num(NPC.GetAttackRangeBonus(u)) + special(a, "additional_range")
        elseif selfCast or name == "mars_gods_rebuke" or name == "dazzle_shadow_wave" then
            range = special(a, radii[name] or "radius")
            if range <= 0 then range = special(a, "shadowraze_range") + special(a, "shadowraze_radius") end
        else
            if range > 0 then range = range + s.castBonus end
            if point then range = range + special(a, radii[name] or "radius") end
        end
        if range <= 0 then return end
        local walk = approach(s, range)
        local start = max(free,walk,s.free+(selfCast and 0 or s.face))
        local timed,cast
        if phase then
            if s.d > range + settings.RANGE_PAD then return end
            cp,timed,cast=phaseTime(s,a,cp)
            start=0
        end
        local leave = start + cp
        if name == "tusk_walrus_punch" then
            if not s.launch then return end
            leave = max(leave, s.launch)
        end
        if leave + delay > ctx.horizon then return end
        local speed = special(a, speeds[name] or "projectile_speed")
        local eta = leave + delay + (speed > 0 and min(range, s.d) / speed or 0)
        if eta > ctx.horizon then return end
        local n, k = spell(a, u, s.me, ctx.now + eta)
        if n <= 0 or not k then return end
        local punch=name=="tusk_walrus_punch"
        local occupies=not punch and cp>0 and not flag(bits,B.DOTA_ABILITY_BEHAVIOR_IMMEDIATE)
        local damage = n * ctx:mult(k, eta, punch)
        if damage <= 0 then
            if not occupies or phase or not s.launch or s.launch<=start then return end
            local later=eta+s.launch+ctx.tick-start
            if later>ctx.horizon or ctx:previewMult(k,later,false)<=0 then return end
        end
        s.count = s.count + 1
        s.best=max(s.best,damage)
        s.options=s.options or {}
        local active=phase==true and not punch and not item and s.d<=range
            and (selfCast or s.face<=ctx.tick) and not flag(bits,B.DOTA_ABILITY_BEHAVIOR_TOGGLE)
        -- A unit or ground cast may have another target. Never open an OFF
        -- window because someone merely turned towards our hero.
        local resetCast=active and timed and speed==0 and selfCast and not point
            and not flag(bits,B.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET)
            and not flag(bits,B.DOTA_ABILITY_BEHAVIOR_DIRECTIONAL)
            and (range==inf or s.d+settings.RANGE_PAD<range)
        if active and cast and delay>0 and speed==0 then
            cast.name,cast.hero,cast.raw,cast.kind,cast.delay=name,NPC.GetUnitName(u),n,k,delay
        end
        s.options[#s.options+1]={name=name,class=k,eta=eta,damage=damage,raw=n,leave=leave,
            start=start,occupies=occupies,punch=punch,started=phase,item=item,
            windup=active,resetCast=resetCast,
            targetRisk=active and timed and speed==0 and not point and not selfCast
                and flag(bits,B.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET)}
        if damage>0 and ctx.debug and not phase and not punch then
            local pool = item and s.items or s.spells
            local pos = (not pool[1] or damage > pool[1].damage) and 1 or 2
            if not pool[pos] or pool[pos].damage < damage then
                if pos == 1 then pool[2] = pool[1] end
                pool[pos] = {damage=damage, mana=read(Ability.GetManaCost, a), eta=eta, leave=leave, start=start}
            end
        end
    end
    local function combo(s)
        if #s.items == 0 or #s.spells == 0 then return end
        local mp, ctx = NPC.GetMana(s.u), s.ctx
        if not finite(mp) then return end
        local function fits(a, b)
            return b.eta + max(0, a.leave + ctx.tick - b.start) <= ctx.horizon
        end
        local best = s.best
        for _, i in ipairs(s.items) do
            for _, a in ipairs(s.spells) do
                if finite(a.mana) and finite(i.mana) and mp >= i.mana + a.mana and (fits(i,a) or fits(a,i)) then
                    best = max(best, i.damage + a.damage)
                end
            end
        end
        ctx.combo = ctx.combo + best - s.best
    end
    local history = setmetatable({}, {__mode="k"})
    local function chase(s)
        local pos, foe = origin(s.me), origin(s.u)
        if not pos or not foe or s.d == 0 then return end
        local h, ctx = history[s.u], s.ctx
        local x, y = pos.x, pos.y
        local dt = h and ctx.now - h.t or 0
        history[s.u] = {t=ctx.now, x=x, y=y, life=ctx.life}
        if not h or h.life ~= ctx.life or dt <= 0 or dt > 2 * settings.TICK then return end
        local vx, vy = (x - h.x) / dt, (y - h.y) / dt
        local radial = (vx * (x - foe.x) + vy * (y - foe.y)) / s.d
        if radial <= 0 or radial * radial < 0.96 * (vx*vx + vy*vy) then return end
        local closing = s.speed - radial
        return closing > 0 and max(s.free+s.face,max(s.free,s.root)+s.gap/closing)+s.windup or inf
    end
    local function strikes(s, choice, delay, emit)
        if not s.launch or s.attack<=0 then return 0 end
        local c=s.ctx
        local launch=s.launch
        local from,to
        if choice then
            if choice.punch then launch=choice.leave+s.p
            elseif choice.occupies then from,to=choice.start+delay,choice.leave+delay end
        end
        if from and s.walkEnd and from<s.walkEnd and to>s.walkBegin then
            local lost=to-max(s.walkBegin,from)
            launch=max(launch,s.walkEnd+lost+s.windup)
        end
        if s.sources then
            for _,k in ipairs(s.sources) do
                k.original=k.original or k.ready
                k.ready=k.original
            end
        end
        local total=0
        local last,peak=nil,0
        for slot=0,7 do
            if from and launch>from+1e-6 and launch-s.windup<to then
                launch=max(launch,to+s.windup)
            end
            local eta=launch+s.travel
            if eta>c.horizon+1e-6 then
                if emit and c.future then drive.outlook.follow(c,s,eta,last,peak) end
                return total
            end
            local value=s.attack*crit(s.sources,launch)*c:mult("phys",eta,true)
            if value>0 then
                local extra,method,fixed,lost,perMax
                if s.bonus then
                    value,extra,method,fixed,lost,perMax=bonus.hit(c,s.bonus,s.u,value,eta,slot+(s.flight and s.flight.attack or 0),launch,false)
                end
                -- A ready spell can displace an entire physical attack from
                -- the main forecast. Keep its extra damage as a veto even
                -- when the winning spell option suppresses that row.
                if s.uncommitted and (s.sources or (extra or 0)>0 or fixed~=nil) then
                    s.uncommitted=false
                    c.armedHit=true
                end
                total=total+value
                if emit then
                    local n=#c.rows
                    c:add(s.name,s.kind,s.id,value,eta,"attack","phys",false,extra,method,fixed,lost,perMax)
                    if #c.rows>n then
                        local row=c.rows[n+1]
                        row.phaseTrace=s.phaseTrace
                        row.primary=slot==0 and not choice and not s.inferred and (s.melee or s.travel>0)
                            and (s.attackState or s.interval~=nil)
                        row.melee=s.melee
                        row.uncommitted=s.uncommitted
                        if c.future then last,peak=row,max(peak,value) end
                        if slot==0 and not choice then
                            row.edgeLo,row.edgeHi,row.canFollow=s.edgeLo,s.edgeHi,s.canFollow
                        else row.canFollow=false end
                    end
                    if s.interval and (not choice or s.keptFirst and slot==0) and #c.rows>n then
                        local r=c.rows[n+1]
                        r.clock,r.period,r.samples=s.contactClock and "contact" or "swing",s.interval,s.samples
                        r.spread=s.scatter+slot*math.abs(s.p-s.interval)
                        c.etaSpread=max(c.etaSpread,r.spread)
                        if not s.contactClock then c.syncedAttacks=c.syncedAttacks+1 end
                    end
                    if s.alt and s.alt+s.travel+slot*s.p>c.horizon then c.chase=c.chase-value end
                end
            end
            launch=launch+s.p
        end
        if launch+s.travel<=c.horizon then c.incomplete=true end
        return total
    end
    local function schedule(s)
        local c=s.ctx
        s.attack=s.launch and raw(s.u)*imageScale(s.u) or 0
        -- A spent flight can outlive impact to track the attacker's next
        -- launch. Re-evaluate only its hypothetical follow-up, and only on
        -- an explicit idle reading. The fired projectile stays in its ledger.
        if s.kind=="hero" and view.itemOn and state.cycle and state.cycle.hp
           and state.cycle.hp<=settings.THR_MAX and (s.launch or s.options) and not s.interval and not s.casting
           and not s.justHit and not s.edgeLo and not s.inferred then
            local f=s.flight
            if not f or (f.latest and f.attack==0 and not f.pending and not next(f.spells)
               and not c.lateShot and not f.unresolved and NPC.IsAttacking and not s.melee and s.launch
               and not s.options and controls.limits:Get()==0) then
                local busy=read(NPC.IsAttacking,s.u)
                s.uncommitted=not NPC.IsAttacking or busy==false
                s.attackState=type(busy)=="boolean"
            end
        end
        if s.attack>0 then
            s.sources=criticals(s.u)
            s.alt=c.debug and s.gap>0 and chase(s)
        end
        if not s.options then
            strikes(s,nil,0,true)
            return
        end
        local best=strikes(s,nil,0,false)
        local baseHits=best
        local winner,shift,amount=nil,0,0
        -- A visible cast already in progress wins over an idle spell with
        -- a higher tooltip value. It still may be cancelled or miss us.
        for _,q in ipairs(s.options) do
            if q.windup and q.damage>0 and (not winner or q.eta<winner.eta) then
                winner,amount=q,q.damage
            end
        end
        for _,q in ipairs(s.options) do
            if winner and winner.windup then break end
            local damage=q.damage+strikes(s,q,0,false)
            if damage>best then
                best,winner,shift,amount=damage,q,0,q.damage
            end
            if s.attack>0 and q.occupies and not q.started and s.launch>q.start then
                local dt=s.launch+c.tick-q.start
                if q.eta+dt<=c.horizon then
                    local alt=q.raw*c:mult(q.class,q.eta+dt,false)
                    local total=alt+strikes(s,q,dt,false)
                    if total>best then best,winner,shift,amount=total,q,dt,alt end
                end
            end
        end
        if winner then
            local before=#c.rows
            c:add(s.name,s.kind,s.id,amount,winner.eta+shift,winner.name,winner.class,false)
            if #c.rows>before and winner.started==false and not winner.punch and not winner.item
               and s.uncommitted then
                local row=c.rows[before+1]
                row.idleEnvelope=true
                row.baseHits,row.baseEta=baseHits,s.launch and s.launch+s.travel
            end
            if #c.rows>before and winner.windup then
                local row=c.rows[before+1]
                row.windup,row.resetCast,row.targetRisk=true,winner.resetCast,winner.targetRisk
                row.spread=winner.resetCast and c.tick or 0
                c.castRisk=true
                if row.resetCast then c.canResetCast=true end
            end
            -- Ready does not imply cast. Mark only an unstarted option
            -- from a fresh melee source when it displaced NO real swing.
            -- A true projectile or active cast is never marked here.
            if #c.rows>before and s.justHit and not s.inferred and not s.casting and not s.flight
               and winner.started==false and not winner.item and not winner.punch and shift==0
               and (not s.launch or not winner.occupies or s.launch-s.windup>=winner.leave) then
                c.rows[before+1].readyCast=true
                -- The optional cast ends before the swing begins. Keep
                -- the early edge for both the full and reduced forecast.
                s.keptFirst=true
                c.readyCasts=c.readyCasts+1
            end
        end
        strikes(s,winner,shift,true)
    end
    function combat.scan(ctx, u, kind)
        local id = index(u)
        local d = distance(u, ctx.hero)
        if not id or not finite(d) then ctx.incomplete = true return end
        local free = max(block(u, "STUNNED"), block(u, "HEXED"), block(u, "OUT_OF_GAME"))
        if free > ctx.horizon then return end
        local mobile = kind ~= "tower"
        local s = {ctx=ctx, me=ctx.hero, u=u, kind=kind, d=d, free=free, flight=ctx.flights[id],
            root=block(u, "ROOTED"), speed=mobile and num(read(NPC.GetMoveSpeed, u)) or 0,
            face=mobile and num(read(NPC.GetTimeToFace, u, ctx.hero)) or 0, count=0, best=0}
        attackPlan(s)
        if kind == "hero" then
            if s.launch then s.bonus=bonus.prepare(u,ctx.hero) end
            s.castBonus = num(read(NPC.GetCastRangeBonus, u))
            s.silence, s.mute = block(u, "SILENCED"), block(u, "MUTED")
            if ctx.debug then s.spells, s.items = {}, {} end
            for _, name in ipairs(settings.DAGONS) do
                local item = NPC.GetItem(u, name, true)
                if item then spellPlan(s, item, true) end
            end
            for i = 0, 23 do
                local a = NPC.GetAbilityByIndex(u, i)
                if a then
                    if s.bonus then bonus.inspect(s.bonus,u,ctx.hero,a,false) end
                    if s.count<8 then spellPlan(s,a,false) else ctx.incomplete=true end
                end
            end
            if ctx.debug then
                combo(s)
                local b=s.bonus
                if b and b.bashNeed and (not ctx.bashNeed or (b.bashCount or -1)>(ctx.bashCount or -1)) then
                    ctx.bashCount,ctx.bashNeed=b.bashCount,b.bashNeed
                end
            end
        end
        s.name,s.id=NPC.GetUnitName(u),id
        schedule(s)
    end
end

do
    local shots, casts, splashes, lines = {}, {}, {}, {}
    local blockedUntil, serial = nil, 0
    local contactUntil
    local lastX, lastY, lastTime, vx, vy
    local MAX_FLIGHT, MAX_CAST, MAX_LINEAR = 64, 16, 8
    local MAX_LIFETIME = 12

    local function remove(list, i)
        list[i] = list[#list]
        list[#list] = nil
    end

    -- Keep matching and expiry on the uncorrected clock. Never train a
    -- predictor against its own corrected ETA or against ambiguous orbs.
    local clocks,clockCount={},0
    local function timingKey(p)
        return p.sid.."/"..p.name.."/"..p.spell
    end
    local function learn(p,now,dt)
        local e=p.hit-now
        if not finite(e) or math.abs(e)>math.min(.15,4*dt)+.001 or p.radius or now<=p.born then return end
        local k=timingKey(p)
        local q=clocks[k]
        if not q then
            if clockCount>=64 then
                local stale,oldest=nil,math.huge
                for id,v in pairs(clocks) do if v.at<oldest then stale,oldest=id,v.at end end
                clocks[stale]=nil
                clockCount=clockCount-1
            end
            clockCount=clockCount+1
        end
        if not q or now-q.at>12 or now<q.at or math.abs(p.speed-q.speed)>q.speed*.15 then
            q={pos=0,speed=p.speed,sorted={},shift=0,spread=0}
            clocks[k]=q
        end
        q.pos=q.pos%12+1
        q[q.pos],q.at=e,now
        if #q<4 then return end
        local a=q.sorted
        for i=1,#q do a[i]=q[i] end
        table.sort(a)
        local median=(a[math.ceil(#a/2)]+a[math.floor(#a/2)+1])*.5
        local span=math.max(median-a[math.ceil(#a*.15)],a[math.ceil(#a*.85)]-median)
        local bound=math.min(.1,3*dt)
        q.shift=span<=dt*1.6 and clamp(median,-bound,bound) or 0
        q.spread=math.min(bound,span+math.abs(median-q.shift))
        if state.debug and (#q==4 or q.pos==12) then
            trace("event=FLIGHT_CLOCK src=%d spell=%s n=%d shift_ms=%.0f scatter_ms=%.0f",p.sid,p.spell,#q,q.shift*1000,q.spread*1000)
        end
    end
    local function correction(p,now)
        if clockCount==0 or p.radius then return 0,0 end
        local q=clocks[timingKey(p)]
        if not q or #q<4 or now<q.at or now-q.at>12 or math.abs(p.speed-q.speed)>q.speed*.15 then return 0,0 end
        return q.shift,q.spread
    end
    function events.reset()
        clocks,clockCount={},0
        shots, casts, splashes, lines = {}, {}, {}, {}
        combat.resetCasts()
        state.contactDirty, state.contacts = nil, 0
        blockedUntil, serial = nil, 0
        contactUntil=nil
        lastX, lastY, lastTime, vx, vy = nil, nil, nil, nil, nil
    end

    local function point(p)
        return p and finite(p.x) and finite(p.y)
    end

    local function visible(u)
        return valid(u) and Entity.IsNPC(u) and not Entity.IsDormant(u) and NPC.IsVisible(u)
    end

    local function ability(a)
        return a and Entity.IsAbility(a)
    end

    local function duration()
        local dt = GlobalVars.GetIntervalPerTick()
        return finite(dt) and dt > 0 and dt < 0.25 and dt or 1 / 30
    end

    local function unknown(now)
        blockedUntil = now + math.max(settings.TICK, settings.PROJ_GRACE)
        state.dirty = true
        interruptLower()
    end
    function events.hasShots() return #shots>0 end
    function events.hasCasts() return #casts>0 end

    local function aliveSource(entry)
        local u = Entity.Get(entry.sid)
        if visible(u) and Entity.IsAlive(u) and NPC.GetUnitName(u) == entry.name then
            return u
        end
    end

    function events.animation(data, hero, now)
        if not data or not finite(data.activity) then return end
        local u = data.unit
        if not visible(u) or not Entity.IsHero(u) or not Entity.IsAlive(u)
            or Entity.IsSameTeam(u, hero) or NPC.IsIllusion(u) then return end
        local a = NPC.GetAbilityByActivity(u, data.activity)
        if not ability(a) then return end
        local spell = Ability.GetName(a)
        if spell == "zuus_lightning_hands" then
            local wrath = NPC.GetAbility(u, "zuus_thundergods_wrath")
            if not ability(wrath) or not Ability.IsInAbilityPhase(wrath) then return end
            a, spell = wrath, Ability.GetName(wrath)
        end
        local sid, aid = index(u), index(a)
        if not sid or not aid or not spell or Ability.GetLevel(a) <= 0 then return end
        for i = 1, #shots do
            local p = shots[i]
            if p.sid == sid and p.spell == spell and p.expires >= now then return end
        end
        for i = #casts, 1, -1 do
            local c = casts[i]
            if now > c.untilTime then
                remove(casts, i)
            elseif c.sid == sid and c.aid == aid and c.spell == spell then
                return
            end
        end
        if #casts + #splashes >= MAX_CAST then return end
        local cp = Ability.GetCastPoint(a, true)
        if not finite(cp) or cp < 0 then return end
        serial = serial + 1
        local phase=Ability.IsInAbilityPhase(a)
        if phase then
            local clock=combat.notice(u,a,now,cp)
            if clock then clock.animated=true end
            state.castScan=true
        else
            state.recheckAt=now+duration()
        end
        casts[#casts + 1] = {
            sid = sid, aid = aid, name = NPC.GetUnitName(u), spell = spell, seq = serial,
            born = now, cp = cp, untilTime = now + cp + 3 * duration(), attempts = 0,
            phase = phase
        }
    end

    function events.animationEnd(data, hero, now)
        if #casts == 0 or not data then return end
        local sid = index(data.unit)
        for i = 1, #casts do
            local c=casts[i]
            if c.sid == sid then
                c.ended=now
                if data.snap==true and c.phase and now>=c.born and now<c.born+c.cp-duration() then
                    combat.cancelAt=now
                    state.castScan=true
                end
            end
        end
    end

    local function collectCasts(ctx, dt)
        for i = #casts, 1, -1 do
            local c = casts[i]
            local u = aliveSource(c)
            local a = u and NPC.GetAbility(u, c.spell)
            local drop = ctx.now > c.untilTime or ctx.now < c.born or not ability(a)
                or index(a) ~= c.aid or Entity.IsSameTeam(u, ctx.hero)
            if not drop then
                if Ability.IsInAbilityPhase(a) then
                    if not c.phase then
                        local clock=combat.notice(u,a,c.born,c.cp)
                        if clock then clock.animated=true end
                    end
                    c.phase, c.lost = true, nil
                    if controls.pill:Get() and controls.pill_cause:Get() or ctx.debug then ctx.hint=c.spell end
                    if c.spell=="zuus_thundergods_wrath" then ctx.globalCast=u end
                    ctx.casting=ctx.casting or {}
                    ctx.casting[c.sid]=u
                    if ctx.debug and c.spell == "zuus_thundergods_wrath" and c.cp > 0
                        and c.born + c.cp >= ctx.now and c.born + c.cp <= ctx.now + ctx.horizon then
                        local raw, kind = combat.rawSpell(a, u)
                        if kind and finite(raw) and raw > 0 then
                            ctx.phase = ctx.phase + raw * ctx:previewMult(kind, c.born + c.cp - ctx.now, false)
                            ctx.phaseSource = c.sid
                        end
                    end
                elseif c.phase or c.ended then
                    c.lost = c.lost or ctx.now
                    drop = ctx.now - c.lost >= dt - 1e-6
                elseif c.lastCheck ~= ctx.now then
                    c.attempts, c.lastCheck = c.attempts + 1, ctx.now
                    drop = c.attempts >= 2
                    if not drop then ctx.hint = ctx.hint or "?" end
                end
            end
            if drop then remove(casts, i) end
        end
    end

    local function id(value)
        if finite(value) and value > 0 then return value end
    end

    local function match(list, sid, dst, handle, particle, tick, spell, now)
        for i = #list, 1, -1 do
            local p = list[i]
            if now > p.expires or (now<p.born and p.born-now>tickInterval()+0.001) then
                remove(list, i)
            elseif p.sid == sid and p.dst == dst and p.spell == spell
                and (not tick or not p.tick or p.tick == tick) then
                if handle and p.handle then
                    if handle == p.handle then return p end
                elseif particle and p.particle then
                    if particle == p.particle then return p end
                elseif now - p.born <= settings.PROJ_GRACE then
                    return p
                end
            end
        end
    end

    -- Check only the local target and only for a mixed spell already in
    -- flight. Unknown age or an older instance can make a tick look direct.
    local function noOlderEffect(target,p,contact)
        local mods=NPC.GetModifiers(target)
        if not mods then return false end
        for i,m in ipairs(mods) do
            if i>192 then return false end
            local a=Modifier.GetAbility(m)
            local match=index(a)==p.aid
            if not match and not valid(a) and Modifier.GetName then
                local name=Modifier.GetName(m)
                match=name and name:find(p.spell,1,true)
            end
            if match then
                if not contact then return false end
                local born=Modifier.GetCreationTime(m)
                if not finite(born) or born<=0 or math.abs(born-contact)>.001 then return false end
            end
        end
        return true
    end
    local function directDamage(p,target,damage,now)
        if not p.clearAtLaunch or not noOlderEffect(target,p,now) then return false end
        local mult
        if p.kind=="magic" then mult=NPC.GetMagicalArmorDamageMultiplier(target)
        elseif p.kind=="phys" then mult=NPC.GetArmorDamageMultiplier(target)
        elseif p.kind=="pure" then mult=1 end
        return finite(mult) and mult>0 and math.abs(p.raw*mult-damage)<=1
    end
    function events.projectile(data, hero, now)
        if not data or not data.target then return end
        local source, target = data.source, data.target
        local dst, ours = index(target), index(hero)
        if not dst or not ours then return end
        local direct = dst == ours
        if not direct and (not state.debug or data.isAttack) then return end
        if not source then
            if direct then unknown(now) end
            return
        end
        local sid = index(source)
        if not sid or not Entity.IsNPC(source) then
            if direct then unknown(now) end
            return
        end
        if Entity.IsSameTeam(source, hero) then return end
        local attack = data.isAttack == true
        local a = ability(data.ability) and data.ability or nil
        local spell = attack and "attack" or (a and Ability.GetName(a))
        if not direct and spell ~= "sven_storm_bolt" then return end
        if not spell then unknown(now) return end
        local handle, particle = id(data.handle), id(data.particleSystemHandle)
        local tick = id(data.launch_tick)
        local list = direct and shots or splashes
        local old = match(list, sid, dst, handle, particle, tick, spell, now)
        if old then
            old.handle, old.particle = old.handle or handle, old.particle or particle
            old.tick = old.tick or tick
            return
        end
        if not handle and not particle and not tick then
            if direct then unknown(now) end
            return
        end
        if direct and #shots >= MAX_FLIGHT then unknown(now) return end
        if not direct and (#casts + #splashes >= MAX_CAST or not visible(target)) then return end
        if not visible(source) then
            if direct then unknown(now) end
            return
        end
        local pos, dest = origin(source), origin(target)
        local speed = data.moveSpeed
        if not point(pos) or not point(dest) or not finite(speed) or speed <= 0 then
            if direct then unknown(now) end
            return
        end
        local dx, dy = dest.x - pos.x, dest.y - pos.y
        local travel = math.sqrt(dx * dx + dy * dy) / speed
        if not finite(travel) or travel > MAX_LIFETIME then
            if direct then unknown(now) end
            return
        end
        local raw, kind, nextShot
        if attack then
            raw, kind = combat.rawAttack(source, a), "phys"
            local aps = NPC.GetAttacksPerSecond(source)
            if finite(aps) and aps > 0 then nextShot = now + math.min(1 / aps, MAX_LIFETIME) end
        else
            raw, kind = combat.rawSpell(a, source)
        end
        if not kind or not finite(raw) or raw <= 0 then
            if direct then unknown(now) end
            return
        end
        local p = {
            sid = sid, dst = dst, handle = handle, particle = particle, tick = tick,
            aid = not attack and index(a) or nil,
            name = NPC.GetUnitName(source), spell = spell, attack = attack,
            born = now, x = pos.x, y = pos.y, speed = speed, raw = raw, kind = kind,
            hit = now + travel, nextShot = nextShot,
            expires = math.max(now + travel + settings.PROJ_GRACE, nextShot or now)
        }
        if direct and not attack and periodic.mixed(spell) then
            local ok,clear=pcall(noOlderEffect,target,p)
            p.clearAtLaunch=ok and clear
        end
        if direct and spell=="item_brick" then
            local ok,amount=pcall(special,a,"barrier_damage")
            if ok and finite(amount) and amount>0 then p.barrierDamage=amount end
        end
        if attack and direct and controls.onhit:Get() then
            local ok,profile=guard("launch bonus",bonus.launch,source,hero,a,travel)
            if ok then p.bonus=profile end
            -- A projectile reported on a melee/unknown hero or carrying an
            -- ability must not be retired by a numerical coincidence alone.
            p.opaque=not ok or a~=nil or (Entity.IsHero(source) and not profile)
        elseif attack then
            p.opaque=true
        end
        if attack and a then
            local attackName = Ability.GetName(a)
            if settings.ATTACK_NUKES and settings.ATTACK_NUKES[attackName] then
                p.attackName = attackName
            end
        end
        if not direct then
            p.radius, p.targetName = special(a, "bolt_aoe"), NPC.GetUnitName(target)
            if p.radius <= 0 then return end
        end
        for i = #casts, 1, -1 do
            local c = casts[i]
            if c.sid == sid and c.spell == spell then
                p.cast = c.seq
                remove(casts, i)
            end
        end
        list[#list + 1] = p
        if direct then
            state.dirty,state.shotDirty = true,true
            cadence.arrival(source,hero,"projectile")
            if state.debug then state.launchAt=state.launchAt or now end
        end
    end

    function events.hurt(d)
        if #shots==0 or not finite(d.damage) or d.damage<=0 or GameRules.IsPaused() then return end
        local sid,dst=index(d.source),index(d.target)
        local now=GameRules.GetGameTime()
        if not sid or not dst or not finite(now) or not Entity.IsNPC(d.source)
            or Entity.IsSameTeam(d.source,d.target) then return end
        local spell,aid,mixed="attack",nil,false
        if d.ability then
            if not valid(d.ability) or not Entity.IsAbility(d.ability) then return end
            spell,aid=Ability.GetName(d.ability),index(d.ability)
            if not spell or not aid or bonus.orb(spell) then return end
            mixed=periodic.mixed(spell)
            if periodic.known(spell) and not mixed then return end
        end
        local handle,particle,launch
        if type(d)=="table" then
            if not aid and d.isAttack==false then return end
            handle=id(d.projectileHandle) or id(d.projectile_handle)
            particle,launch=id(d.particleSystemHandle),id(d.launch_tick)
        end
        local dt=duration()
        local best,score,tied,method
        local candidates=0
        for i=1,#shots do
            local p=shots[i]
            if p.sid==sid and p.dst==dst and p.spell==spell and p.aid==aid
                and not (handle and p.handle and handle~=p.handle)
                and not (particle and p.particle and particle~=p.particle)
                and not (launch and p.tick and launch~=p.tick)
                and now>=p.born-.001 and now<=p.expires+.001 then
                local exact=(handle and handle==p.handle) or (particle and particle==p.particle)
                local delta=math.abs(p.hit-now)
                if p.landed and (exact or math.abs(now-p.landed)<.001) then return end
                if not p.landed and ((exact and not mixed) or delta<=math.min(settings.PROJ_GRACE,3*dt)+.001) then
                    candidates=candidates+1
                    local rank=exact and -1 or delta
                    if not score or rank<score-.001 then
                        best,score,tied,method=p,rank,false,exact and "id" or "time"
                    elseif math.abs(rank-score)<=.001 then tied=true end
                end
            end
        end
        if mixed and best then
            local ok,confirmed=false,false
            if candidates==1 then ok,confirmed=pcall(directDamage,best,d.target,d.damage,now) end
            if not ok or not confirmed then
                contactUntil=now+settings.PROJ_GRACE
                state.dirty,state.contactDirty=true,true
                return
            end
            method="direct"
        end
        if not best or tied then return end
        if candidates==1 and not mixed and NPC.GetUnitName(d.source)==best.name then
            learn(best,now,dt)
        end
        best.landed,best.closed=now,true
        best.expires=math.max(now+settings.PROJ_GRACE,best.nextShot or now)
        state.dirty,state.contactDirty=true,true
        state.contacts=(state.contacts or 0)+1
        if state.debug then
            planner.contact(now,sid,d.damage,best.hit)
            trace("event=CONTACT t=%.3f src=%d dst=%d kind=%s match=%s early_ms=%.0f amount=%.1f",
                now,sid,dst,spell,method,(best.hit-now)*1000,d.damage)
        end
    end

    local function motion(hero, pos, now)
        if not point(pos) then
            lastTime, vx, vy = nil, nil, nil
            return
        end
        if now == lastTime then return end
        local dt = lastTime and now - lastTime
        vx, vy = nil, nil
        if dt and dt > 0 and dt <= settings.TICK * 3 then
            local x, y = (pos.x - lastX) / dt, (pos.y - lastY) / dt
            local ms = NPC.GetMoveSpeed(hero)
            if finite(ms) and x * x + y * y <= (ms * 1.25) ^ 2 then vx, vy = x, y end
        end
        lastTime, lastX, lastY = now, pos.x, pos.y
    end

    local function retime(p, pos, ctx)
        if not point(pos) then ctx.incomplete = true return end
        local dx, dy = pos.x - p.x, pos.y - p.y
        local dist = math.sqrt(dx * dx + dy * dy)
        local left = dist - p.speed * (ctx.now - p.born)
        local radial = vx and dist > 0 and (vx * dx + vy * dy) / dist or 0
        local speed = p.speed - radial
        local hit = speed > 0 and ctx.now + left / speed or math.huge
        if not finite(hit) or hit > p.born + MAX_LIFETIME then
            ctx.incomplete = true
            hit = ctx.now + left / p.speed
            if not finite(hit) or hit > p.born + MAX_LIFETIME then return end
        end
        p.hit = hit
        p.expires = math.max(hit + settings.PROJ_GRACE, p.nextShot or p.born)
    end

    -- After both predicted impact times, match one missing hurt callback
    -- against the actual HP loss. This never adjusts the flight clock or
    -- records a hit. Unpriced effects and overlapping packets remain live.
    local function spentShot(ctx,p,spread)
        local at=drive.missingAt
        if not at or p.landed or p.attackName or p.kind=="removal"
           or not drive.observedLoss or ctx.incomplete or ctx.contactUncertain or ctx.unpricedUntil
           or ctx.now<at or ctx.now-at>settings.PROJ_GRACE or p.born>=at or spread>ctx.tick+.001
           or drive.pending or not view.itemOn or not state.cycle or not controls.onhit:Get()
           or ctx.dotDirty or #lines>0 or #casts>0 or #splashes>0
           or (view.ctx and (view.ctx.dotActive or view.ctx.castRisk or view.ctx.castTail))
           or state.cycle.ramp or state.cycle.profileUnknown or state.cycle.badFrame then return end
        local auto=controls.limits:Get()==0
        if p.attack then
            if p.kind~="phys" or (auto and p.opaque) then return end
            if p.bonus and (not auto or not bonus.plain(p.bonus,ctx.now)) then return end
        elseif not auto or not p.aid or periodic.mixed(p.spell) or p.spell=="item_brick" then
            return
        end
        local slack=auto and math.min(settings.PROJ_GRACE,3*ctx.tick) or ctx.tick*.5
        if math.abs(at-p.hit)>slack+.001 then return end
        local damage=p.raw*ctx:previewMult(p.kind,0,p.attack)
        if damage<=0 then return end
        local diff=drive.observedLoss-damage
        if math.abs(diff)>1 then
            local s=state.cycle
            if s.overlapAt~=at or not finite(s.overlapDelta) or math.abs(diff+s.overlapDelta)>1 then return end
        end
        local overlap=auto and math.max(2*ctx.tick,slack)+.001 or settings.PROJ_GRACE+ctx.tick
        for _,q in ipairs(shots) do
            -- A second impact in the same window is ambiguous even if HP
            -- happens to match one cost. Never let a delta pay two flights.
            if q~=p and math.abs(q.hit-at)<=overlap then return end
        end
        if math.abs(diff)>1 then ctx.matchedNet=state.cycle.overlapDelta end
        return true
    end
    -- Only a short grace period remains after both ETA bounds have
    -- elapsed. A close HP delta or a hit larger than the HP in hand may
    -- justify reconsidering that wait. This is not a paid hit: do not
    -- erase a live flight, infer a source, or train either clock.
    local function releaseGrace(ctx,p,spread)
        local at,s=drive.missingAt,state.cycle
        if not at or not p.attack or p.opaque or p.attackName or p.kind~="phys" or p.landed
           or ctx.now-p.hit<ctx.tick*.5-.00001 or at<=p.born or at>ctx.now
           or math.abs(at-p.hit)>settings.PROJ_GRACE+.001 or spread>ctx.tick+.001
           or controls.limits:Get()~=0 or not controls.onhit:Get() or drive.pending
           or not s or not s.on or not finite(s.hp) or s.hp<=0 or s.ramp or s.profileUnknown or s.badFrame
           or ctx.contactUncertain or ctx.incomplete or ctx.unpricedUntil or ctx.dotDirty
           or #lines>0 or #casts>0 or #splashes>0
           or view.ctx and (view.ctx.dotActive or view.ctx.castRisk or view.ctx.castTail)
           or p.bonus and not bonus.plain(p.bonus,ctx.now) then return end
        local damage=p.raw*ctx:previewMult(p.kind,0,true)
        local loss=drive.observedLoss or 0
        -- A stricter bound than melee inference (half the relative band),
        -- capped at one small net pulse. Use only after the predicted hit.
        local nearAmount=damage>0 and math.abs(loss-damage)<=math.min(8,damage*.08)
        local urgent=loss>=s.hp and damage>=s.hp+state.margin()*.5
        if not (nearAmount or urgent) then return end
        for _,q in ipairs(shots) do
            if q~=p and not q.landed and math.abs(q.hit-p.hit)<=ctx.tick+.001 then return end
        end
        return true
    end
    local function collectShots(ctx, pos)
        local me = index(ctx.hero)
        for i = #shots, 1, -1 do
            local p = shots[i]
            if ctx.now<p.born then
                local lead=p.born-ctx.now
                if lead<=ctx.tick+0.001 then
                    p.born,p.hit,p.expires=ctx.now,p.hit-lead,p.expires-lead
                    if p.nextShot then p.nextShot=p.nextShot-lead end
                    ctx.aligned=ctx.aligned+1
                else
                    ctx.incomplete=true
                end
            end
            if not p.closed and ctx.now>=p.born and ctx.now <= p.hit + settings.PROJ_GRACE then
                retime(p, pos, ctx)
            end
            if ctx.now > p.expires or ctx.now < p.born or me ~= p.dst then
                remove(shots, i)
            else
                local f = ctx.flights[p.sid]
                if not f then
                    f = { attack = 0, spells = {} }
                    ctx.flights[p.sid] = f
                end
                if p.attack then
                    f.latest = math.max(f.latest or p.born, p.born)
                    if p.attackName then f.spells[p.attackName] = true end
                else
                    f.spells[p.spell] = true
                end
                local shift,spread=correction(p,ctx.now)
                local raw=p.hit-ctx.now
                local eta=raw-shift
                -- An early prediction must not retire an unconfirmed missile.
                if math.max(eta,raw)<-1e-6 then p.closed=true end
                if not p.closed and math.max(eta,raw)<=1e-6 and spentShot(ctx,p,spread) then
                    ctx.recentImpact,ctx.spent=true,p.sid
                    if not p.attack then ctx.payment=true end
                elseif p.closed then
                    -- Keep a bounded, unresolved impact separate from health
                    -- demand. An ETA expiring is not an impact notification.
                    local endAt=p.hit+settings.PROJ_GRACE
                    -- Without a hurt callback one isolated spell can be
                    -- consistent with the observed HP delta. Do not learn a
                    -- landing, damage amount or attacker from that inference.
                    local likely=spentShot(ctx,p,spread)
                    if likely then ctx.spent=p.sid end
                    if not p.attack and not p.landed and #shots==1 and not p.bonus
                       and not periodic.mixed(p.spell) and drive.lastHitAt and drive.observedLoss
                       and math.abs(drive.lastHitAt-p.hit)<=ctx.tick+.001
                       and ctx.now>=drive.lastHitAt and ctx.now-drive.lastHitAt<=settings.PROJ_GRACE
                       and not ctx.contactUncertain and not ctx.incomplete then
                        local damage=p.raw*ctx:previewMult(p.kind,0,false)
                        likely=damage>0 and math.abs(drive.observedLoss-damage)<=1
                    end
                    if not p.landed and not likely and ctx.now<endAt-.00001
                       and (not ctx.lateUntil or endAt>ctx.lateUntil) then
                        -- Reopening the decision does not prove a landing or
                        -- make the next attack from this same actor optional.
                        if releaseGrace(ctx,p,spread) then ctx.graceReview,f.unresolved=true,true
                        else ctx.lateShot,ctx.lateUntil=p.sid,endAt end
                    end
                    if ctx.debug and p.attack then
                        local tag=p.landed and "matched" or "elapsed"
                        f.traceClosed=f.traceClosed and f.traceClosed~=tag and "mixed" or tag
                    end
                    if (p.landed or p.hit)+settings.PROJ_GRACE>=ctx.now then ctx.recentImpact = true end
                elseif eta > ctx.horizon + 1e-6 then
                    if p.attack then f.pending=true end
                    local due = ctx.now+eta-ctx.horizon
                    if ctx.future then
                        drive.outlook.shot(ctx,p,eta,spread)
                        if eta>ctx.future.span then due=ctx.now+eta-ctx.future.span end
                    end
                    if not ctx.wake or due < ctx.wake then ctx.wake = due end
                else
                    eta = math.max(0, eta)
                    if p.attack then f.attack = f.attack + 1 end
                    local amount = p.raw * ctx:mult(p.kind, eta, p.attack)
                    if amount > 0 then
                        local extra,method,fixed,lost,perMax
                        if p.bonus then
                            local u=Entity.Get(p.sid)
                            local slot=0
                            for _,other in ipairs(shots) do
                                if other~=p and other.attack and other.sid==p.sid and not other.closed
                                    and other.hit>=ctx.now and other.hit<p.hit then slot=slot+1 end
                            end
                            amount,extra,method,fixed,lost,perMax=bonus.hit(ctx,p.bonus,u,amount,eta,slot,0,true)
                        end
                        if p.spell=="item_brick" then
                            ctx.brickDamage=ctx.brickDamage+amount
                            ctx.barrierDamage=ctx.barrierDamage+(p.barrierDamage or 0)
                            if not p.barrierDamage or p.kind~="phys" then ctx.barrierUncertain=true end
                        end
                        local n=#ctx.rows
                        ctx:add(p.name, "projectile", p.sid, amount, eta, p.spell, p.kind, true,extra,method,fixed,lost,perMax)
                        if #ctx.rows>n then
                            local row=ctx.rows[n+1]
                            row.shift,row.spread=shift,spread
                            ctx.etaSpread=math.max(ctx.etaSpread,spread)
                        end
                    end
                end
            end
        end
    end

    local function collectSplash(ctx)
        for i = #splashes, 1, -1 do
            local p = splashes[i]
            local eta = p.hit - ctx.now
            local dst = Entity.Get(p.dst)
            if eta < 0 or ctx.now < p.born or not visible(dst)
                or NPC.GetUnitName(dst) ~= p.targetName or not Entity.IsAlive(dst) then
                remove(splashes, i)
            elseif eta <= ctx.horizon and distance(ctx.hero, dst) <= p.radius then
                ctx.splash = ctx.splash + p.raw * ctx:previewMult(p.kind, eta, false)
            end
        end
    end

    function events.linearCreate(data, hero, now)
        if not state.debug or not data or not id(data.handle) or not point(data.origin)
            or not point(data.velocity) or not finite(data.distance) or data.distance <= 0 then return end
        if data.acceleration and (not point(data.acceleration)
            or data.acceleration.x ~= 0 or data.acceleration.y ~= 0) then return end
        if not visible(data.source) or Entity.IsSameTeam(data.source, hero) then return end
        local sid = index(data.source)
        local candidate
        for i = 1, #casts do
            local c = casts[i]
            if c.sid == sid and c.spell == "mirana_arrow" and c.phase
                and math.abs(now - (c.born + c.cp)) <= 2 * duration() then
                candidate = c
                break
            end
        end
        if not candidate then return end
        local a = NPC.GetAbility(data.source, candidate.spell)
        if not ability(a) or index(a) ~= candidate.aid then return end
        local speed = math.sqrt(data.velocity.x ^ 2 + data.velocity.y ^ 2)
        if speed <= 0 or math.abs(speed - special(a, "arrow_speed")) > 1 then return end
        for i = #lines, 1, -1 do
            if lines[i].expires < now then remove(lines, i)
            elseif lines[i].handle == data.handle then return end
        end
        if #lines >= MAX_LINEAR then return end
        local raw, width = Ability.GetDamage(a), special(a, "arrow_width")
        if not finite(raw) or raw <= 0 or width <= 0 then return end
        lines[#lines + 1] = {
            handle = data.handle, born = now, expires = now + math.min(MAX_LIFETIME, data.distance / speed),
            x = data.origin.x, y = data.origin.y, dx = data.velocity.x, dy = data.velocity.y,
            raw = raw, width = width, fullName = data.fullName, cast = candidate.seq
        }
    end

    function events.linearDestroy(data, hero, now)
        if not data then return end
        for i = #lines, 1, -1 do
            if lines[i].handle == data.handle then remove(lines, i) end
        end
    end

    local function contact(x, y, dx, dy, radius)
        local c = x*x + y*y - radius*radius
        if c <= 0 then return 0 end
        local a, b = dx*dx + dy*dy, x*dx + y*dy
        if a < 1e-6 or b >= 0 then return nil end
        local d = b*b - a*c
        if d >= 0 then return c / (-b + math.sqrt(d)) end
    end

    local function collectLines(ctx, pos)
        for i = #lines, 1, -1 do
            local p = lines[i]
            local elapsed = ctx.now - p.born
            if ctx.now > p.expires or elapsed < 0 then
                remove(lines, i)
            elseif point(pos) then
                local x = p.x + elapsed * p.dx - pos.x
                local y = p.y + elapsed * p.dy - pos.y
                local r = NPC.GetHullRadius(ctx.hero)
                local eta = contact(x, y, p.dx - (vx or 0), p.dy - (vy or 0),
                    p.width + (finite(r) and r or 0))
                if eta and eta <= ctx.horizon and eta + ctx.now <= p.expires then
                    ctx.linear = ctx.linear + p.raw * ctx:previewMult("magic", eta, false)
                end
            end
        end
    end

    local function brickBarriers(ctx)
        local b=NPC.GetBarriers(ctx.hero)
        if not b then return end
        local physical,shared=0,0
        if b.physical then physical=b.physical.current end
        if b.all then shared=b.all.current end
        if not finite(physical) or not finite(shared) or physical<0 or shared<0 then return end
        ctx.barrierPhysical,ctx.barrierAll=physical,shared
        ctx.barrierMagic=number(b.magic and b.magic.current,0)
        return physical+shared
    end
    function events.collect(ctx)
        ctx.aligned=0
        ctx.contactUncertain=contactUntil~=nil and ctx.now<=contactUntil
        ctx.brickDamage,ctx.barrierDamage,ctx.barrierNow,ctx.barrierUncertain=0,0,nil,false
        ctx.barrierPhysical,ctx.barrierAll,ctx.barrierMagic=nil,nil,nil
        ctx.unpricedUntil=nil
        if blockedUntil and ctx.now <= blockedUntil then
            ctx.incomplete,ctx.unpricedUntil=true,blockedUntil
        end
        local pos
        if #shots > 0 or #lines > 0 then pos = origin(ctx.hero) end
        if #shots > 0 then
            motion(ctx.hero, pos, ctx.now)
            collectShots(ctx, pos)
            if ctx.brickDamage>0 then
                -- A live barrier may expire or take damage before contact.
                -- Its separate damage parameter is never HP or a discount.
                local ok,left=pcall(brickBarriers,ctx)
                if ok then ctx.barrierNow=left end
                if not ok or not left or left>0 then ctx.barrierUncertain=true end
            end
        else
            lastTime, vx, vy = nil, nil, nil
        end
        if #casts > 0 then
            collectCasts(ctx, duration())
        end
        if ctx.debug then
            if #splashes > 0 then collectSplash(ctx) end
            if #lines > 0 then collectLines(ctx, pos) end
        elseif #splashes + #lines > 0 then
            splashes, lines = {}, {}
        end
    end
end

local Snapshot={}
Snapshot.__index=Snapshot

local function immunity(u,key)
    if not has(u,key) then return 0 end
    local id=flags[key]
    if NPC.GetStatesDuration then
        local ok,remain=pcall(NPC.GetStatesDuration,u,{[id]=true},true)
        if ok and remain and finite(remain[id]) and remain[id]>0 then return remain[id] end
    end
    return -1
end
local function held(u,kind,value,now)
    local memory=state.damageHold
    if not memory then memory={} state.damageHold=memory end
    local last=memory[kind]
    if not last then
        last={at=now,v=value}
        memory[kind]=last
    elseif value>=last.v or now-last.at>settings.HOLD_TIME or now<last.at then
        last.at,last.v=now,value
    end
    return last.v
end
function Snapshot:blocked(remain,eta)
    if remain<0 then
        self.incomplete=true
        return eta<=self.tick
    end
    return remain>eta
end
function Snapshot:mult(kind,eta,attack)
    eta=number(eta,0)
    if self:blocked(self.invul,eta) or self:blocked(self.banish,eta) then return 0 end
    if attack and self:blocked(self.attackImmune,eta) then return 0 end
    if kind=="phys" then return self.phys end
    if kind=="magic" then
        if self:blocked(self.magicImmune,eta) then return 0 end
        return self.magic
    end
    if kind=="pure" or kind=="removal" then return 1 end
    return 0
end
function Snapshot:previewMult(kind,eta,attack)
    local incomplete=self.incomplete
    local result=self:mult(kind,eta,attack)
    self.incomplete=incomplete
    return result
end
function Snapshot:add(name,kind,id,dmg,eta,source,class,flight,extra,method,fixed,lost,perMax,perHP)
    if not finite(dmg) or dmg<=0 or (eta and eta>self.horizon+0.00001) then return end
    local n=#self.rows+1
    if n>192 then self.incomplete=true return end
    local r=self.pool[n]
    if not r then r={} self.pool[n]=r end
    r.name,r.kind,r.sourceID,r.window=name,kind,id,dmg
    r.eta,r.src,r.class,r.flight=eta,source,class,flight
    r.extra,r.method=extra or 0,method
    r.scale,r.initial=nil,dmg
    r.clock,r.period,r.samples,r.owner=nil,nil,nil,nil
    r.phaseTrace,r.readyCast,r.primary,r.melee=nil,nil,nil,nil
    r.windup,r.resetCast,r.lingering=nil,nil,nil
    r.idleEnvelope,r.baseEta,r.baseHits,r.uncommitted=nil,nil,nil,nil
    r.edgeLo,r.edgeHi,r.canFollow=nil,nil,nil
    r.targetRisk=nil
    if finite(fixed) and finite(eta) then
        local q=r.scaleSlot or {}
        q.fixed,q.lost,q.perMax,q.perHP=fixed,lost or 0,perMax or 0,perHP or 0
        q.live=false
        local s=state.cycle
        if s and not s.badFrame and finite(s.hp) and finite(s.cap) and s.cap>=s.hp and s.hp>0
            and method~="native" and method~="paired" and fixed>=0
            and finite(q.lost) and finite(q.perMax) and finite(q.perHP)
            and q.lost>=0 and q.perMax>=0 and q.perHP>=0 then
            local check=fixed+q.lost*(1-s.hp/s.cap)+q.perMax*s.cap+q.perHP*s.hp
            q.live=math.abs(check-dmg)<.0001
        end
        r.scaleSlot,r.scale,self.scaled=q,q,true
    end
    r.shift,r.spread=0,0
    r.dotCertain=false
    self.bonusDamage=self.bonusDamage+r.extra
    if flight then
        local u=Entity.Get(id)
        r.hidden=not valid(u) or Entity.IsDormant(u) or not Entity.IsNPC(u)
            or not NPC.IsVisible(u) or NPC.GetUnitName(u)~=name
    else r.hidden=false end
    self.rows[n]=r
    if dmg>self.single then self.single,self.leader,self.source=dmg,name,source end
    self.need=self.need+dmg
    if finite(eta) then
        if not self.first or eta<self.first then self.second,self.first=self.first,eta
        elseif not self.second or eta<self.second then self.second=eta end
        self.latest=math.max(self.latest,eta)
        if flight then
            if not self.impact or eta<self.impact then
                self.after,self.impact,self.firstDamage=self.impact,eta,dmg
            elseif not self.after or eta<self.after then self.after=eta end
        end
    end
end
local buffers={
    setmetatable({rows={},pool={},flights={},scanned={}},Snapshot),
    setmetatable({rows={},pool={},flights={},scanned={}},Snapshot)
}
local function startSnapshot(hero,now,dt,quick,tick)
    local c=view.ctx==buffers[1] and buffers[2] or buffers[1]
    for i=#c.rows,1,-1 do c.rows[i]=nil end
    for id in pairs(c.flights) do c.flights[id]=nil end
    for id in pairs(c.scanned) do c.scanned[id]=nil end
    c.hero,c.now,c.life,c.epoch,c.seq,c.tick,c.tickId=hero,now,state.life,state.epoch,state.seq,dt,tick
    local out=NetChannel.GetAvgLatency(Enum.Flow.FLOW_OUTGOING)
    local inc=NetChannel.GetAvgLatency(Enum.Flow.FLOW_INCOMING)
    local sampled=finite(out) and finite(inc) and out>=0 and inc>=0
    if sampled then state.lastPing=clamp(out+inc,0,2) end
    local frame=GlobalVars.GetAbsFrameTime()
    c.window=(state.lastPing or 0)+clamp(number(frame,dt),0,0.2)+dt+state.toggle
    c.horizon=c.window+settings.ABUSE_RECOVER
    c.quick,c.debug,c.incomplete=quick,state.debug,not sampled or not finite(frame) or frame<0 or (state.uncertainUntil or -math.huge)>now
    c.first,c.second,c.latest,c.impact,c.after,c.firstDamage=nil,nil,0,nil,nil,0
    c.need,c.single,c.seen,c.leader,c.source=0,0,0,nil,nil
    c.scaled,c.hpExtra=false,0
    c.wake,c.hint,c.gapRisk=nil,nil,false
    c.combo,c.chase,c.phase,c.splash,c.linear=0,0,0,0,0
    c.phaseSource=nil
    c.dotDamage,c.dotTicks,c.spears,c.dotActive,c.dotPartial,c.dotUnknown=0,0,0,false,false,nil
    c.dotMinTicks,c.dotMaxTicks,c.dotExtra=0,0,0
    c.phases,c.phaseCount,c.phaseOverflow=c.phases or {},0,false
    c.syncedDots,c.syncedAttacks,c.phaseSource=0,0,nil
    c.newSource,c.newReason,c.rivals=nil,nil,0
    c.choice,c.planRows=nil,nil
    c.traceAt,c.tracePad,c.traceHP,c.traceName=nil,nil,nil,nil
    c.planWindow,c.jitter,c.calibrated=nil,nil,false
    c.etaSpread,c.clockSource=0,"base"
    c.poolP,c.poolM,c.poolA,c.barrierTotal=nil,nil,nil,nil
    c.bonusDamage,c.spearRaw,c.spearMods,c.nativeCalls=0,0,0,0
    c.armedHit=false
    c.dotDirty=state.dotDirty
    state.dotDirty=nil
    c.recentImpact,c.spent,c.matchedNet,c.payment=false,nil,nil,nil
    c.lateShot,c.lateUntil,c.readyCasts,c.graceReview=nil,nil,0,nil
    c.openSwings,c.openHit,c.openSum,c.openEdge,c.openWatch=0,0,0,math.huge,0
    c.bashCount,c.bashNeed=nil,nil
    c.casting,c.globalCast,c.castTail,c.castRisk=nil,nil,nil,nil
    c.cancelAt,c.canResetCast,c.hasIdleSpell=combat.cancelAt,nil,nil
    c.rate,c.drain,c.shield,c.smooth=0,0,0,nil
    c.invul=immunity(hero,"INVULNERABLE")
    c.banish=immunity(hero,"OUT_OF_GAME")
    c.magicImmune=immunity(hero,"MAGIC_IMMUNE")
    c.attackImmune=immunity(hero,"ATTACK_IMMUNE")
    local phys,magic=NPC.GetArmorDamageMultiplier(hero),NPC.GetMagicalArmorDamageMultiplier(hero)
    if not finite(phys) or not finite(magic) then c.incomplete=true end
    c.phys=held(hero,"phys",math.max(0,number(phys,1)),now)
    c.magic=held(hero,"magic",math.max(0,number(magic,1)),now)
    drive.outlook.begin(c)
    return c
end
local function consider(c,u,kind)
    if not valid(u) or not Entity.IsNPC(u) or not Entity.IsAlive(u) or Entity.IsDormant(u)
        or Entity.IsSameTeam(c.hero,u) or not NPC.IsVisible(u) then return end
    if kind=="hero" and NPC.IsIllusion(u) then kind="illusion" end
    if kind=="creep" and (NPC.IsHero(u) or NPC.IsStructure(u) or NPC.IsCourier(u)
        or NPC.IsWard(u) or NPC.IsWaitingToSpawn(u)) then return end
    local id=index(u)
    if id then
        if c.scanned[id] then return end
        c.scanned[id]=true
    end
    c.seen=c.seen+1
    local ok,err=pcall(combat.scan,c,u,kind)
    if not ok then
        c.incomplete=true
        report("source",err)
    end
end
local prior={count=0}
local function rememberSources(c)
    local n,previous=0,nil
    for _,r in ipairs(c.rows) do
        if not r.flight and r.sourceID and r.sourceID~=previous then
            n=n+1
            if n>16 then break end
            previous=r.sourceID
            local entry=prior[n]
            if not entry then entry={} prior[n]=entry end
            entry.id,entry.name,entry.kind=r.sourceID,r.name,r.kind
        end
    end
    prior.count,prior.epoch,prior.time=n,c.epoch,c.now
end
local function refreshSources(c)
    if prior.epoch~=c.epoch or prior.count==0 then return end
    if c.now<prior.time or c.now-prior.time>settings.TICK+2*c.tick then
        c.incomplete=true
        return
    end
    if prior.count>16 then c.incomplete=true end
    for i=1,math.min(16,prior.count) do
        local r=prior[i]
        local u=Entity.Get(r.id)
        if valid(u) and Entity.IsNPC(u) and not Entity.IsDormant(u) and NPC.IsVisible(u)
            and NPC.GetUnitName(u)==r.name and Entity.IsAlive(u) then
            local hero=r.kind=="hero" or r.kind=="illusion"
            local radius=hero and state.radius() or settings.UNIT_RADIUS
            local d=distance(u,c.hero)
            if not finite(d) then c.incomplete=true
            elseif d<=radius then consider(c,u,r.kind) end
        end
    end
end
local function scan(c,heroes)
    local u=c.hero
    local pos=origin(u)
    if not pos then c.incomplete=true return end
    local enemy=Enum.TeamType.TEAM_ENEMY
    local units=Entity.GetUnitsInRadius(u,settings.UNIT_RADIUS,enemy,true,true)
    local towers=Towers.InRadius(pos,settings.UNIT_RADIUS,Entity.GetTeamNum(u),enemy)
    if not heroes or not units or not towers then c.incomplete=true end
    for _,v in ipairs(heroes or {}) do consider(c,v,"hero") end
    for _,v in ipairs(towers or {}) do consider(c,v,"tower") end
    for i,v in ipairs(units or {}) do
        if i>128 then c.incomplete=true break end
        consider(c,v,"creep")
    end
end

-- Sample confirmed changes in HP and recovery separately for each item.
do
    local max,min=math.max,math.min
    local function ms(x) return x and math.floor(x*1000+.5) or -1 end
    planner.ms=ms
    local function clock()
        local db=state.timing
        if not db or db.hero~=state.heroId then
            db={hero=state.heroId}
            state.timing=db
        end
        local key=view.boots and "boots" or "arm"
        if not db[key] then db[key]={visible={},inferred={},frames={},ping={}} end
        return db[key]
    end
    -- Bounded rolling percentiles, sorted on insertion only.
    local function add(list,value,capacity)
        list.pos=(list.pos or 0)%capacity+1
        list[list.pos]=value
        local ordered=list.ordered or {}
        list.ordered=ordered
        for i=1,#list do ordered[i]=list[i] end
        table.sort(ordered)
        list.p90=ordered[math.ceil(#list*.9)]
    end
    function planner.sample(r,t,dt,step)
        if r.kind=="activation" or r.firstStage~=1 or r.steps<4 or r.first<r.active then return end
        local elapsed=r.first-r.active-step
        if math.abs(elapsed)>max(.07,dt*2+.002) or t-r.active>settings.ABUSE_RECOVER+max(.07,dt*2+.002) then return end
        local series=clock()[r.kind]
        add(series,clamp(elapsed,0,2*dt),16)
        trace("event=CALIBRATE item=%s source=%s n=%d residual_ms=%d p90_ms=%d",
            view.itemName,r.kind,#series,ms(max(0,elapsed)),ms(series.p90))
    end
    function planner.offset(s)
        local db=clock()
        if #db.visible>=3 then return db.visible.p90,"visible" end
        -- Only full, validated six-stage recoveries date the ramp.
        -- This is a residual from its start, never a command latency.
        if #db.inferred>=4 then
            return math.max(s.lastVisible or 0,db.inferred.p90),"inferred"
        end
        return s.lastVisible or 0,"base"
    end
    function planner.window(c,s)
        local timing=clock()
        local frame=number(GlobalVars.GetAbsFrameTime(),c.tick)
        local ping=state.lastPing or 0
        if timing.at~=c.tickId and not c.incomplete then
            add(timing.frames,clamp(frame,0,.2),24)
            add(timing.ping,ping,24)
            timing.at=c.tickId
        end
        local late,source=planner.offset(s)
        local jitter=max(0,(timing.frames.p90 or frame)-frame)+max(0,(timing.ping.p90 or ping)-ping)
        c.planWindow=c.window+late
        c.jitter=max(c.tick,min(.25,jitter),max(0,(timing.inferred.p90 or 0)-late))
        c.calibrated,c.clockSource=source~="base",source
        if controls.limits:Get()~=0 or s.badFrame or not s.profile then return end
        -- A single bad frame does not permanently widen the scan or inflate
        -- the HP reserve. Re-use the clocks of this hero and this item only.
        local base,radius,hold=controls.margin:Get(),controls.radius:Get(),controls.hold:Get()
        if c.incomplete or not finite(frame) or frame<0 or ping<0 or ping>1 then
            -- Do not propagate a previous enemy's low-risk release timer.
            state.autoHold=nil
            return
        end
        if state.autoAt and c.now<state.autoAt then state.clearAuto() end
        state.autoAt=c.now
        local pulse=settings.ABUSE_RECOVER/6
        local link=max(ping,timing.ping.p90 or 0)*.5
        local frame90=timing.frames.p90 or frame
        local extra=max(0,link+max(c.tick,frame90)+late-pulse*.75)
        local bucket=min(3,math.floor(extra/(pulse*.25)+.5))
        if bucket>=(state.autoLink or 0) then
            state.autoLink,state.autoKeep=bucket,c.now+settings.ABUSE_RECOVER
        elseif c.now>=(state.autoKeep or 0) then
            state.autoLink,state.autoKeep=bucket,c.now+settings.ABUSE_RECOVER
        end
        local band=state.autoLink
        local contact=c.impact or c.castRisk or c.castTail or c.dotActive or c.recentImpact
            or c.openSwings>0 or c.syncedAttacks>0 or drive.recent and c.now<drive.recent
        if contact then state.autoBusy=c.now end
        local busy=state.autoBusy and c.now>=state.autoBusy and c.now-state.autoBusy<=settings.ABUSE_RECOVER
        -- Damage is already priced by the forecast. Only pay for the extra
        -- uncertainty, never add the full incoming hit a second time.
        local pad=0
        if base>0 and band>0 and contact and not c.uncertainTime and not s.profileUnknown then
            local budget=min(s.profile[1]*.5,s.cap*.02)
            pad=math.floor(budget*band/(3*settings.STEP)+.5)*settings.STEP
        end
        local reach=math.min(2000,radius+band*100)
        if reach~=state.radius() then state.due=nil end
        state.autoRadius=reach
        state.autoMargin=math.min(300,base+pad)
        local span=hold
        if state.autoBusy and not busy and not c.castRisk and not c.dotActive and c.need<=0 then
            span=min(hold,2*settings.ABUSE_RECOVER+band*.1)
        end
        state.autoHold=math.max(.5,span)
    end

end
local recovery={}
do
    local max,min,abs=math.max,math.min,math.abs
    -- Cumulative lower bounds. The single extra 20 HP of Armlet can arrive
    -- on different pulses. Sabatons have six equal pulses.
    local arm={ [0]=0,80,160,240,320,400,500,extra=20 }
    local boots={ [0]=0,100,200,300,400,500,600,extra=0 }
    local step=settings.ABUSE_RECOVER/6
    local function stage(profile,r,value)
        for i=r.stage,6 do
            local offset=value-profile[i]
            if i==6 then
                if abs(offset)<=1 then return i,profile.extra end
            elseif abs(offset-r.extra)<=1 then
                return i,r.extra
            elseif i>r.stage and r.extra==0 and abs(offset-profile.extra)<=1 then
                return i,profile.extra
            end
        end
    end
    local function granted(s,r,i)
        if i==6 then return s.profile[6] end
        return s.profile[i]+r.extra
    end
    local function start(s,kind,base,t,active)
        s.ramp={kind=kind,base=base,at=t,active=active,stage=0,steps=0,extra=0}
        s.stableSince=nil
        s.pulse,s.regen=nil,nil
        state.samples=nil
        state.dirty,state.recoveryDirty=true,true
    end
    local function advance(s,cap,t,dt)
        local r=s.ramp
        local elapsed=t-r.active
        local i,extra=stage(s.profile,r,cap-r.base)
        local tolerance=max(.07,2*dt+.002)
        if not i or i<r.stage or elapsed>(i+1)*step+tolerance then return false end
        if i==r.stage then return true end
        if abs(elapsed-i*step)>tolerance then return false end
        if not r.first then r.first,r.firstStage=t,i end
        r.stage,r.steps,r.extra=i,r.steps+1,extra
        state.dirty,state.recoveryDirty=true,true
        if i==6 then
            if r.steps<3 then return false end
            s.profileUnknown,s.stableSince=false,nil
            if r.kind=="visible" then s.visible=s.visible+1
            elseif r.kind=="inferred" then s.inferred=s.inferred+1 end
            s.firstDelay,s.duration=r.first-r.at,t-r.at
            s.late=clamp(r.first-r.active-step,0,dt*2)
            if r.kind=="visible" and r.firstStage==1 and r.steps>=4 then s.lastVisible=s.late end
            s.provedAt,s.provedBase,s.provedKind=t,r.base,r.kind
            s.provedStart,s.provedFirst,s.provedSteps=r.at,r.first,r.steps
            s.trainingOK=r.steps>=4 and r.firstStage==1 and not not r.first
            planner.sample(r,t,dt,step)
            trace("event=RECOVERY t=%.3f kind=%s item=%s steps=%d first_ms=%.0f full_ms=%.0f visible=%d inferred=%d",
                t,r.kind,view.itemName,r.steps,s.firstDelay*1000,s.duration*1000,s.visible,s.inferred)
            s.ramp=nil
        end
        return true
    end
    -- Track the sign and phase of clean net ticks separately from the HP
    -- budget. A hit can mask one tick between two observations. This clock
    -- never grants HP, seeds regeneration, or confirms a projectile.
    local function trackOverlap(s,hp,cap,t,dt)
        local d=hp-s.hp
        local gap=s.cleanAt and t-s.cleanAt
        local edge=min(dt*.5,.018)+.001
        if not s.on or s.ramp or s.profileUnknown or cap~=s.cap or hp>=cap or hp<=0
           or t<s.time or t-s.time>dt+.001 or (gap and gap>2*step+edge) then
            s.cleanAt,s.cleanAmount,s.coherent=nil,nil,nil
        elseif not s.hurt and d~=0 and abs(d)<=8 then
            s.coherent=gap and (abs(gap-step)<=edge or abs(gap-2*step)<=edge)
                and abs(d-s.cleanAmount)<=1 and d*s.cleanAmount>0
            s.cleanAt,s.cleanAmount=t,d
        end
        if not s.hurt and d < -12 and s.coherent and gap and abs(gap-step)<=edge then
            s.overlapAt,s.overlapDelta=t,s.cleanAmount
        elseif s.overlapAt and (d < -12 or t<s.overlapAt or t-s.overlapAt>settings.PROJ_GRACE) then
            s.overlapAt,s.overlapDelta=nil,nil
        end
    end
    local function observeNet(s,hp,cap,t,dt)
        if not s.time then return end
        trackOverlap(s,hp,cap,t,dt)
        local age=s.pulse and t-s.pulse
        if s.hurt then
            -- Skip contaminated deltas, including overheal and absorbed damage.
            -- An intervening hit does not invalidate the cadence of clean pulses.
            s.hurt=nil
            if not age or age>=step-.001 or cap~=s.cap or hp>=cap then
                s.pulse,s.regen,s.run=nil,nil,nil
            end
            return
        end
        local delta=hp-s.hp-(cap-s.cap)
        if delta==0 then
            if age and age>step+min(.045,dt+.003) then s.pulse,s.regen,s.run=nil,nil,nil end
            return
        end
        if delta < -12 or delta>max(25,cap*.015) then
            s.pulse,s.regen,s.run=nil,nil,nil
            return
        end
        if age and abs(age-step)<=min(.045,dt+.003)
            and abs(delta-s.delta)<=max(2,abs(delta)*.25) then
            s.regen=min(delta,s.delta,s.previousDelta or s.delta)
            s.run=(s.run or 1)+1
        else s.regen,s.run=nil,1 end
        s.previousDelta=s.run>1 and s.delta or nil
        s.pulse,s.delta=t,delta
    end
    -- Unexplained changes invalidate only the hypothetical toggle. They are
    -- never a source of restored HP, regeneration or a recorded recovery.
    local function changedBase(s,cap,t,why)
        if not s.profileUnknown then
            trace("event=HP_SYNC t=%.3f phase=wait reason=%s from=%s to=%s",t,why,tostring(s.cap),tostring(cap))
        end
        s.profileUnknown,s.stableSince=true,t
        s.ramp,s.pulse,s.regen,s.delta=nil,nil,nil,nil
        state.samples=nil
        state.dirty,state.recoveryDirty=true,true
    end
    local function watchOff(s,hp,cap,t,dt)
        -- Keep a short record of the falling edge, not a pending recovery.
        -- A delayed MaxHP change can arrive together with the next ON tick.
        if s.on then
            s.offAt,s.offFrom=t,s.cap
            s.offPartial=s.ramp and s.ramp.stage>=2 and s.ramp.base or nil
        end
        if s.offAt then
            if t-s.offAt>=.4 then
                s.offAt,s.offBase,s.offFrom,s.offPartial=nil,nil,nil,nil
            elseif s.offBase and s.offBase~=cap then
                s.offAt,s.offBase,s.offFrom,s.offPartial=nil,nil,nil,nil
            elseif t-s.offAt<=dt+.002 and (abs(s.offFrom-cap-s.profile[6])<=1 or s.offPartial==cap) then
                s.offBase=cap
            end
        end
        if s.on or s.cap~=cap or s.profileUnknown then
            s.ramp,s.pulse,s.regen,s.delta=nil,nil,nil,nil
            s.profileUnknown,s.stableSince=false,nil
            state.samples=nil
            if s.time then state.dirty,state.recoveryDirty=true,true end
        elseif s.time then observeNet(s,hp,cap,t,dt) end
        s.time,s.on,s.hp,s.cap=t,false,hp,cap
    end
    function recovery.watch(hero,hp,cap,t,dt)
        local on=view.itemOn
        local s=state.cycle
        if type(on)~="boolean" or not finite(hp) or not finite(cap) or cap<=0 then
            if s then
                s.profileUnknown,s.badFrame=true,true
                s.ramp,s.pulse,s.regen=nil,nil,nil
                state.dirty,state.recoveryDirty=true,true
            end
            return
        end
        local level=NPC.GetCurrentLevel and NPC.GetCurrentLevel(hero)
        local profile=view.boots and boots or arm
        if not s or s.badFrame or s.profile~=profile or s.level~=level or s.item~=state.itemRef
            or t<s.time or t-s.time>max(.15,2*dt+.001) then
            local previous=s
            s={profile=profile,level=level,item=state.itemRef,visible=0,inferred=0,profileUnknown=false}
            state.cycle=s
            if previous then
                state.dirty,state.recoveryDirty=true,true
                if on and previous.profile==profile and previous.item==state.itemRef
                    and (previous.profileUnknown or previous.ramp or previous.on~=on or previous.cap~=cap) then
                    s.profileUnknown,s.stableSince=true,t
                end
            end
        end
        local changed=s.on~=on
        if changed or cap~=s.cap or s.profileUnknown or s.ramp then
            s.cleanAt,s.cleanAmount,s.coherent=nil,nil,nil
            s.overlapAt,s.overlapDelta=nil,nil
        end
        if changed then
            state.samples=nil
            s.pulse,s.regen=nil,nil
            if state.debug and s.on~=nil then
                trace("event=TOGGLE t=%.3f item=%s state=%s hp=%s max_hp=%s T=%s",t,view.itemName,tostring(on),hp,cap,tostring(view.thr))
            end
        end
        if not on then return watchOff(s,hp,cap,t,dt) end
        local drop=s.cap and s.cap-cap or 0
        local repeated=s.ramp and s.ramp.stage>=2 and cap==s.ramp.base and drop>0
        local consistent=hp<=max(1,(s.hp or hp)-drop)+max(25,cap*.01)
        if s.on==false then
            local recent=s.offAt and t-s.offAt<.4
            local delayed=recent and not s.offBase and t-s.offAt<=dt+.002
                and (abs(s.offFrom-cap-profile[6])<=1 or s.offPartial==cap)
            if recent and (s.offBase or delayed) then
                start(s,"visible",s.offBase or cap,s.offAt,drop<0 and s.time or t)
            elseif drop<=0 and not recent then
                start(s,"activation",s.cap,t,drop<0 and s.time or t)
            else
                changedBase(s,cap,t,"unmatched_toggle")
            end
            s.offAt,s.offBase,s.offFrom,s.offPartial=nil,nil,nil,nil
        elseif s.on and (abs(drop-profile[6])<=1 or repeated) and consistent then
            start(s,"inferred",cap,t,t)
        end
        if s.ramp then
            if not advance(s,cap,t,dt) then
                changedBase(s,cap,t,"interrupted")
            elseif not changed and drop<=0 then observeNet(s,hp,cap,t,dt) end
        elseif drop~=0 and not changed then
            changedBase(s,cap,t,"max_hp")
        elseif s.profileUnknown then
            -- Require a continuous, stable observation longer than a full ramp.
            -- Only future toggle estimates resume. No gain is added to current HP.
            if hp<=0 or hp>cap or cap<=profile[6] then
                s.stableSince=nil
            elseif not s.stableSince then
                s.stableSince=t
            elseif t-s.stableSince+1e-6>=settings.ABUSE_RECOVER+max(.07,2*dt+.002) then
                trace("event=HP_SYNC t=%.3f phase=stable max_hp=%s elapsed_ms=%.0f",t,tostring(cap),(t-s.stableSince)*1000)
                s.profileUnknown,s.stableSince=false,nil
                state.dirty,state.recoveryDirty=true,true
            end
        elseif not changed then observeNet(s,hp,cap,t,dt) end
        s.time,s.on,s.hp,s.cap=t,on,hp,cap
    end
    local function stageAt(seconds)
        return clamp(math.floor((seconds-.001)/step),0,6)
    end
    -- The hold projection and the command solver share one observation.
    -- Positive deltas are net of max-HP growth and ongoing item drain.
    local function dotPulse(c,s)
        if not c.dotActive or not s or not s.on or s.badFrame or s.profileUnknown
            or not finite(s.regen) or s.regen<=0 or (s.run or 0)<3 or not s.pulse
            or s.hp>=s.cap or s.hp<=0 or s.hurt or drive.pendingHeal
            or c.dotPartial or c.dotUnknown or c.incomplete or c.uncertainTime
            or c.phaseOverflow or c.contactUncertain or c.barrierUncertain
            or (c.brickDamage or 0)>0 then return end
        local age=c.now-s.pulse
        if age<0 or age>step+.001 or not drive.guard.pulseAllowed(c.hero) then return end
        -- One tick of slack. A simultaneous impact always wins the tie.
        return s.regen,max(0,step-age)+c.tick
    end
    local function gains(s,now,eta,c)
        local r=s.ramp
        local gain,net=0,0
        if r and r.active and s.on then
            local untilHit=now-r.active+eta
            local stop=stageAt(untilHit-(r.first and 0 or s.late or 0))
            if r.first then stop=min(stop,stageAt(now-r.first+step+eta)) end
            gain=max(0,granted(s,r,stop)-granted(s,r,r.stage))
        end
        if c and c.dotActive then
            if c.pulseAmount and eta>c.pulseAt+.001 then
                local count=1+math.floor((eta-c.pulseAt-.001)/step)
                net=c.pulseAmount*min(3,count)
            end
        elseif s.regen and now-s.pulse<=step+.001 then
            net=s.regen*max(0,math.floor((now+eta-s.pulse-.001)/step))
        end
        return gain,net
    end
    recovery.gains=gains
    local function bucket(eta,tick)
        return math.ceil(max(0,eta-.001)/tick)+1
    end
    -- One reusable slot per server tick. A speculative attack may lead the
    -- display, but can't consume HP or hide a later committed impact.
    local groups,generation={},0
    recovery.bucket=bucket
    -- Project one chronological balance for all sources. This is separate
    -- from the short committed-hit guard and never consumes real HP.
    local function remaining(v)
        if not v then return 0 end
        return max(0,number(v.current,0))
    end
    local function pools(hero)
        local b=NPC.GetBarriers(hero)
        if not b then return 0,0,0 end
        return remaining(b.physical),remaining(b.magic),remaining(b.all)
    end
    recovery.pools=pools
    local ordered={}
    local function before(a,b)
        if a.eta~=b.eta then return a.eta<b.eta end
        return (a.scale and a.scale.lost or 0)<(b.scale and b.scale.lost or 0)
    end
    -- Update the on-screen hold estimate from timed contacts only. The solver
    -- uses the original row and applies the same model on each separate path.
    local function projectScaled(c,s)
        if not c.scaled or not s or s.badFrame or s.profileUnknown or c.incomplete or c.contactUncertain
            or c.barrierUncertain or c.brickDamage>0 or s.hp<=0 or s.cap<s.hp then return end
        if NPC.GetBarriers then
            local ok,p,m,a=pcall(pools,c.hero)
            if not ok or p+m+a>0 then return end
        end
        local n=0
        for _,r in ipairs(c.rows) do
            if finite(r.eta) and (r.flight or r.dotCertain) then
                n=n+1
                ordered[n]=r
            end
        end
        for i=#ordered,n+1,-1 do ordered[i]=nil end
        if n>1 then table.sort(ordered,before) end
        local hp,prevGain,prevNet=s.hp,0,0
        local reduced=false
        for i=1,n do
            local r=ordered[i]
            local gain,net=gains(s,c.now,max(0,r.eta),c)
            hp=clamp(hp+gain-prevGain+net-prevNet,1,s.cap+gain)
            if r.scale then
                local adjusted=drive.solver.damageAt(r.initial,r.scale,hp,s.cap+gain,
                    not c.dotPartial and not c.uncertainTime)
                local delta=adjusted-r.initial
                if math.abs(delta)>.00001 then
                    if delta<0 then reduced=true end
                    r.window=adjusted
                    c.need,c.hpExtra=c.need+delta,c.hpExtra+delta
                    if r.kind=="dot" then c.dotDamage=c.dotDamage+delta
                    else
                        r.extra=max(0,r.extra+delta)
                        c.bonusDamage=max(0,c.bonusDamage+delta)
                    end
                    if adjusted>c.single then c.single,c.leader,c.source=adjusted,r.name,r.src end
                end
            end
            hp,prevGain,prevNet=hp-r.window,gain,net
            if hp<=0 then break end
        end
        if reduced then
            c.single,c.leader,c.source=0,nil,nil
            for _,r in ipairs(c.rows) do
                if r.window>c.single then c.single,c.leader,c.source=r.window,r.name,r.src end
            end
            c.need,c.dotDamage=max(0,c.need),max(0,c.dotDamage)
        end
    end
    local function projectBudget(c,s,last)
        if last==0 or c.need<=0 or not s or s.badFrame then return end
        -- Missing impact times, mixed barrier damage or uncertain contacts
        -- cannot justify a lower threshold. Preserve the raw estimate.
        if c.incomplete or c.uncertainTime or c.dotPartial or c.dotUnknown or c.contactUncertain
            or c.barrierUncertain or c.brickDamage>0 or c.resetUnknown or c.recentImpact
            or s.hp<=0 or s.cap<s.hp then return end
        local hp,cap=s.hp,s.cap
        local phys,magic,all=0,0,0
        local reserve=state.margin()
        local creditable=not c.risk and hp>c.need and reserve>0
        if creditable and NPC.GetBarriers then
            local ok,p,m,a=pcall(pools,c.hero)
            if ok then
                phys,magic,all=p,m,a
                c.poolP,c.poolM,c.poolA=p,m,a
            end
        end
        -- Signed, observed pulses include passive drain. Do not extrapolate
        -- damage from a DoT a second time or count a one-off heal as regen.
        local pulse=s.regen and (s.run or 0)>=3
            and s.pulse and c.now-s.pulse<=step+.001
        local lossRate=not c.dotActive and s.on and not s.ramp and max(0,c.rate or 0) or 0
        local ramp=s.on and s.ramp and s.ramp.stage>=2
        local spent,peak,prevNet,prevGain=0,0,0,0
        for i=1,last do
            local g=groups[i]
            if g and g.generation==generation then
                local eta=g.at
                local gain,net=gains(s,c.now,eta,c)
                if not ramp then gain=0 end
                if not pulse then net=-lossRate*eta end
                local growth=max(0,gain-prevGain)
                cap=cap+growth
                local delta=net-prevNet
                local heal=min(max(0,delta),max(0,cap-hp-growth))
                local drain=max(0,-delta)
                prevGain,prevNet=gain,net
                c.drain=c.drain+drain
                c.itemGrowth=c.itemGrowth+growth
                c.healing=c.healing+heal
                -- Only committed, classifiable hits can spend a barrier.
                -- Physical and magic pools are used before the shared pool.
                local p,m=min(phys,g.phys),min(magic,g.magic)
                local a=min(all,max(0,g.cover-p-m))
                phys,magic,all=phys-p,magic-m,all-a
                local absorbed=p+m+a
                c.shield=c.shield+absorbed
                hp=hp+growth+heal-drain-g.total+absorbed
                c.minProjected=min(c.minProjected,hp)
                spent=spent+g.total
                c.batches=c.batches+1
                -- No future heal offsets a preceding hit. Even for a healthy
                -- hero credits may only spend the reserve above gross damage.
                local credit=0
                if creditable and spent+c.drain<s.hp then
                    credit=min(reserve,c.shield+c.healing+c.itemGrowth)
                end
                peak=max(peak,spent+c.drain-credit)
            end
        end
        c.pressure=max(0,peak)
    end
    local function protect(c,s,last)
        if last==0 then return end
        state.recheckAt=c.now+c.tick
        local hp,prevGain,prevNet=s.hp,0,0
        for i=1,last do
            local g=groups[i]
            if g and g.generation==generation and g.damage>0 then
                local gain,net=gains(s,c.now,g.eta,c)
                hp=clamp(hp+gain-prevGain+net-prevNet,1,s.cap+gain)
                if hp<=g.damage then
                    c.firstLethalAt,c.hpAtRisk,c.damageAtRisk=g.eta,hp,g.damage
                    c.evidence=g.flight and (g.dot and "mixed" or "flight") or "dot"
                    c.protect,c.risk=true,"hit"
                    return
                end
                hp,prevGain,prevNet=hp-g.damage,gain,net
            end
        end
    end
    function recovery.predict(c)
        local s=state.cycle
        -- Snapshots are pooled. Resolve the current contact times before
        -- either the scaled-damage pass or the HP budget can spend a pulse.
        c.uncertainTime=false
        if c.dotActive then
            for i=1,#c.rows do
                local eta=c.rows[i].eta
                if not finite(eta) then c.uncertainTime=true
                elseif bucket(eta,c.tick)>192 then c.incomplete=true end
            end
        end
        c.pulseAmount,c.pulseAt=dotPulse(c,s)
        projectScaled(c,s)
        c.pressure,c.batches,c.shield,c.itemGrowth,c.healing,c.drain=c.need,0,0,0,0,0
        c.minProjected=s and s.hp or 0
        c.packet,c.packetCount,c.byHit,c.resetHP,c.restored,c.netGain=nil,0,nil,nil,nil,nil
        c.risk,c.gapRisk,c.protect=nil,false,false
        c.legacyProtect,c.resetUnknown=false,view.itemOn==true and (not s or s.profileUnknown==true)
        c.firstLethalAt,c.hpAtRisk,c.damageAtRisk,c.evidence,c.nextGroup=nil,nil,nil,nil,nil
        if not s or s.badFrame then c.incomplete=true end
        if not finite(c.first) then return end
        local first=max(0,c.first)
        local lead=bucket(first,c.tick)
        local horizon=settings.TICK+c.tick
        local damage,observed,last,final=0,false,0,0
        generation=generation+1
        for _,row in ipairs(c.rows) do
            if not finite(row.eta) then c.uncertainTime=true
            else
                local eta=max(0,row.eta)
                local i=bucket(eta,c.tick)
                local committed=row.flight or row.kind=="dot"
                if i==lead then
                    damage=damage+row.window
                    c.packetCount=c.packetCount+1
                    observed=observed or committed
                elseif i>lead and (not c.nextGroup or eta<c.nextGroup) then c.nextGroup=eta end
                if i>192 then c.incomplete=true
                else
                    local g=groups[i]
                    if not g then g={} groups[i]=g end
                    if g.generation~=generation then
                        g.generation,g.eta,g.damage,g.flight,g.dot=generation,math.huge,0,false,false
                        g.at,g.total,g.phys,g.magic,g.cover=eta,0,0,0,0
                    end
                    g.at,g.total=min(eta,g.at),g.total+row.window
                    final=max(final,i)
                    if committed then
                        if row.class=="phys" or row.class=="magic" or row.class=="pure" then
                            -- On-hit extras can have a different damage type.
                            local typed=max(0,row.window-row.extra)
                            if row.class~="pure" then g[row.class]=g[row.class]+typed end
                            g.cover=g.cover+typed
                        end
                        if eta<=horizon then
                            g.eta,g.damage=min(eta,g.eta),g.damage+row.window
                            if row.flight then g.flight=true end
                            if row.kind=="dot" then g.dot=true end
                            last=max(last,i)
                        end
                    end
                end
            end
        end
        if not s or s.badFrame or damage<=0 then return end
        local r=s.ramp
        local gain,net=gains(s,c.now,first,c)
        c.packet,c.restored,c.netGain=damage,gain,net
        c.byHit=clamp(s.hp+gain+net,1,s.cap+gain)
        if s.on and not c.resetUnknown then
            local already=r and granted(s,r,r.stage) or s.profile[6]
            local room=first-c.window
            if room>0 then
                c.resetHP=max(1,max(1,s.hp-already)+s.profile[stageAt(room-planner.offset(s))]+min(0,net))
            end
        end
        if c.byHit<=damage then
            c.risk="hit"
            c.legacyProtect=observed and first<=horizon
        elseif c.resetHP and c.resetHP<=damage and s.hp<=settings.THR_MAX+state.margin() then
            c.risk="reset"
        end
        protect(c,s,last)
        if c.risk=="hit" and NPC.GetBarriers then
            if c.poolP then
                c.barrierTotal=c.poolP+c.poolM+c.poolA
            else
                local ok,p,m,a=pcall(pools,c.hero)
                if ok then c.barrierTotal=p+m+a end
            end
        end
        c.gapRisk=c.risk~=nil
        projectBudget(c,s,final)
    end
end

-- Untimed damage series use one bounded interval, never an extra certain hit.
do
    local max,min,floor=math.max,math.min,math.floor
    local step=settings.ABUSE_RECOVER/6
    function planner.phase(c,d,stepSize,a,b,lo,hi,name,id)
        if c.phaseCount>=32 then c.phaseOverflow=true return end
        local i=c.phaseCount+1
        local r=c.phases[i] or {}
        c.phases[i],c.phaseCount=r,i
        r.damage,r.step,r.a,r.b,r.lo,r.hi=d,stepSize,a,b,lo,hi
        r.src,r.sourceID,r.clock,r.owner=name,id,"phase",nil
    end

    local ms=planner.ms
    -- Pair a native contact with the next observed HP and barrier snapshot.
    -- Multiple contacts in one update share a delta. Never attribute all of
    -- that delta to one source or feed it back into damage estimates.
    local function shields(hero)
        if not NPC.GetBarriers then return nil end
        local ok,p,m,a=pcall(recovery.pools,hero)
        if ok then return p+m+a end
    end
    function planner.contact(now,id,amount,eta)
        local c=view.ctx
        local record=state.receipt
        if not record then
            local known=c and c.poolP~=nil and c.poolM~=nil and c.poolA~=nil
            record={hp=state.lastHP,cap=state.lastMax,t=now,amount=0,n=0,id=id,seq=c and c.seq or -1,
                shield=known and (c.poolP+c.poolM+c.poolA) or nil,eta=eta}
            state.receipt=record
        end
        record.amount,record.n=record.amount+amount,record.n+1
        if record.id~=id then record.id=-1 end
    end
    function planner.observe(hero,t,hp,cap,dt,dead)
        local r=state.receipt
        if r then
            state.receipt=nil
            local shield=shields(hero)
            local valid=r.cap==cap and finite(r.hp) and finite(hp) and t>=r.t and t-r.t<=max(.15,dt*2+.001)
            trace("event=OBSERVED_HP seq=%d src=%d count=%d observed=%.1f hp_delta=%.1f shield_delta=%.1f early_ms=%d valid=%s",
                r.seq,r.id,r.n,r.amount,valid and (r.hp-hp) or -1,
                valid and shield and r.shield and (r.shield-shield) or -1,ms(r.eta-r.t),tostring(valid))
        end
    end

end
local function trend(c)
    local cycle=state.cycle
    if not cycle or cycle.badFrame or cycle.profileUnknown or cycle.ramp then
        state.samples=nil
        return
    end
    if not view.itemOn or c.need>0 or c.incomplete or c.dotActive then
        local s=state.samples
        if s and s.rate and c.now-s.t<=0.5 and view.itemOn then c.rate=s.rate end
        if not c.quick then state.samples=nil end
        return
    end
    if c.quick then return end
    local hp,cap=cycle.hp,cycle.cap
    local s=state.samples
    if not s or s.cap~=cap or hp>s.hp or s.hp-hp>12 or c.now<=s.t or c.now-s.t>0.22 then
        s={cap=cap,values={}}
        state.samples=s
    end
    s.hp,s.t=hp,c.now
    local samples=s.values
    local reuse
    while #samples>1 and c.now-samples[2].t>=1-1e-6 do reuse=table.remove(samples,1) end
    reuse=reuse or {}
    reuse.v,reuse.t=hp,c.now
    samples[#samples+1]=reuse
    if #samples>20 then state.samples=nil return end
    if #samples>=7 and c.now-samples[1].t>=1-1e-6 then
        local a,b=samples[1],samples[math.ceil(#samples/2)]
        local v1=(a.v-b.v)/(b.t-a.t)
        local v2=(b.v-hp)/(c.now-b.t)
        if math.abs(v1-v2)<=5 then
            s.rate=(a.v-hp)/(c.now-a.t)
            c.rate=s.rate
        else s.rate=nil end
    end
end
local function smoothLower(c,target)
    if c.quick or c.incomplete or c.emergency then return end
    local window=state.hold()
    if not state.bandEnd then
        state.bandEnd={}
        state.bandStart=c.now
    end
    if state.bandLast then state.bandEnd[state.bandLast]=c.now end
    state.bandLast=target
    local high=target
    for value,stop in pairs(state.bandEnd) do
        if stop<=c.now-window+1e-6 then state.bandEnd[value]=nil
        elseif value>high then high=value end
    end
    if c.now-state.bandStart+1e-6>=window then c.smooth=high end
end
local function classicRating(c,t)
    if not finite(t) or t<=0 or c.dotActive or c.incomplete then return nil end
    if c.need==0 then return 100 end
    if c.single>=t then return 0 end
    local raw=100/(1+math.exp(11*(c.need/t-1)))
    return math.max(1,math.floor(raw*clamp(1-(c.window-.15)*1.2,.3,1)+.5))
end
local function diagnostics(c)
    if not state.debug then return end
    local key=c.dotActive and (tostring(c.spears).."/"..tostring(c.dotUnknown or "known")) or "-"
    if key~=state.dotLast or (c.dotActive and c.now>=(state.dotLogAt or 0)) then
        state.dotLast,state.dotLogAt=key,c.now+.5
        trace("event=DOT t=%.3f active=%s hp=%s max_hp=%s spears=%d ticks=%d estimate=%.1f total=%.1f partial=%s unknown=%s T=%s raw_stacks=%d spear_mods=%d bonus=%.1f",
            c.now,tostring(c.dotActive),tostring(state.lastHP),tostring(state.lastMax),c.spears,c.dotTicks,c.dotDamage,c.need,
            tostring(c.dotPartial),c.dotUnknown or "-",tostring(view.thr),c.spearRaw,c.spearMods,c.bonusDamage)
    end
    if state.reportAt and c.now<state.reportAt and not c.quick and state.lastReason==view.why
        and state.lastStatus==view.status and state.lastNative==view.drive then return end
    state.lastReason,state.lastStatus,state.lastNative=view.why,view.status,view.drive
    state.reportAt=c.now+0.5
    if c.need>0 then
        trace("event=BUDGET seq=%d groups=%d gross=%.1f drain=%.1f regen=%.1f item=%.1f shield=%.1f estimate=%.1f target=%s min_hp=%s hp_extra=%.1f",
            c.seq,c.batches,c.need,c.drain,c.healing,c.itemGrowth,c.shield,c.pressure,tostring(view.target),
            c.batches>0 and tostring(math.floor(c.minProjected)) or "-",c.hpExtra or 0)
    end
    if c.packet then
        trace("event=IMPACT t=%.3f eta_ms=%.0f hit_group=%d hit_dmg=%.1f hp_before=%.0f item_gain=%.0f net_gain=%.0f reset_hp=%.0f risk=%s partial=%s",
            c.now,c.first*1000,c.packetCount,c.packet,c.byHit,c.restored,c.netGain,c.resetHP or -1,c.risk or "-",
            tostring(c.uncertainTime or c.dotPartial or c.incomplete or (c.choice and c.choice.partial) or false))
    end
    if c.firstLethalAt then
        trace("event=RISK seq=%d eta_ms=%.0f hp_before=%.1f hit=%.1f evidence=%s",
            c.seq,c.firstLethalAt*1000,c.hpAtRisk,c.damageAtRisk,c.evidence or "unknown")
    end
    if c.dotUpper then
        trace("event=DOT_RANGE seq=%d ticks=%d..%d extra=%.1f T=%d..%d",c.seq,
            c.dotMinTicks,c.dotMaxTicks,c.dotExtra,c.dotLower,c.dotUpper)
    end
    if (c.brickDamage or 0)>0 or c.resetUnknown or c.contactUncertain then
        trace("event=UNCERTAINTY seq=%d reset=%s contact=%s hp_damage=%s barrier_damage=%s barrier_now=%s barrier_uncertain=%s",
            c.seq,tostring(c.resetUnknown),tostring(c.contactUncertain),tostring(c.brickDamage),
            tostring(c.barrierDamage),tostring(c.barrierNow),tostring(c.barrierUncertain))
    end
    local t=view.thr
    local old=classicRating(c,t) or -1
    trace("seq=%d tick=%d t=%.3f owner=%s enabled=%s item=%s scan=%d/%d quick=%s seen=%d active=%d leader=%s/%s need=%.1f W=%.3f H=%.3f target=%s T=%s why=%s incomplete=%s bonus=%.1f",
        c.seq,c.tickId,c.now,view.status,tostring(view.drive),view.itemName or "?",state.started,state.finished,
        tostring(c.quick),c.seen,#c.rows,c.leader or "-",c.source or "-",c.need,c.window,c.horizon,
        tostring(view.target),tostring(view.thr),view.why,tostring(c.incomplete),c.bonusDamage)
    trace("event=COMPARISON T(pair,barrier if retained,hold,withoutDoT,drain,linear,chase)=%d/%d/%s/%d/%d/%d/%d phaseHP=%.1f splashHP=%.1f oldScore=%d rate=%.1f",
        threshold(c.need+c.combo),threshold(c.need-c.shield),tostring(c.smooth),threshold(c.need-c.dotDamage),
        threshold(c.need+c.drain),threshold(c.need+c.linear),threshold(c.need+c.chase),c.phase,c.splash,old,c.rate)
end
-- Fixed-size journal. Hold at most one frame per game tick, plus separate hits.
-- A fatal HP delta is a lower bound unless the game delivered damage data.
do
    local maxRows=384
    local buffer,head,n,overwritten={},0,0
    local frozen,spare,current,last,late
    local cacheKey="better_armlet.deaths_v1"
    local stampKey="better_armlet.diagnostic"
    local hudKey="better_armlet.hud02"
    function history.returned(form,path,gap,wait,ack,tries)
        if not db or not state.debug or not controls.history:Get() then return end
        local key="better_armlet.return02"
        local line=string.format("%s path=%s gap_ms=%d wait_ms=%d ack_ms=%d tries=%d",
            form,path,gap,wait,ack,tries)
        if db[key]~=line then db[key]=line end
    end
    local place="pending"
    function history.hud(why)
        if why then place=why end
        if not db or not state.debug or not controls.history:Get() then return end
        local low,high=state.range()
        local msg="HUD-02 menu=ready bind="..menuInfo.bind.." hint="..menuInfo.hint..
            " panel="..tostring(controls.pill:Get()).." slot="..place.." build=PAIR-03c pair="..tostring(controls.pair:Get())..
            " mode="..(controls.limits:Get()==0 and "auto" or "custom").." ui="..tostring(widgets.limits:Get())..
            " range="..tostring(low).."-"..tostring(high)
        if db[hudKey]~=msg then db[hudKey]=msg end
    end
    -- Store only changes of phase. A request, a state transition and a
    -- complete HP ramp are three different observations.
    function history.pair(p,outcome)
        if not db or not state.debug or not controls.history:Get() then return end
        local function since(t)
            return t and math.floor((t-p.offOrder)*1000+.5) or -1
        end
        local key="better_armlet.pair01"
        local row=string.format("id=%d life=%d at=%.3f item=%s state=%s sent=%d off_ms=%d on_ms=%d first_ms=%d proof=%s repair=%d fallback=%s",
            p.id,p.life,p.offOrder,p.form,outcome,p.paired and 2 or 1,
            since(p.seenOff),p.proof=="ramp" and -1 or since(p.seenOn),since(p.first),p.proof or "-",
            p.tries>=2 and 1 or 0,tostring(drive.noPair==true))
        local times=drive.times and drive.times.pair
        local first=times and times.first
        row=row..string.format(" trained=%s skip=%s n=%d median_ms=%d p90_ms=%d",
            tostring(p.trained==true),p.reject or "-",first and #first or 0,
            planner.ms(first and first.mid),planner.ms(first and first.high))
        if db[key]~=row then db[key]=row end
    end
    local function unitName(unit)
        if not unit or not valid(unit) or not Entity.IsNPC(unit) then return "-" end
        local name=NPC.GetUnitName(unit)
        return type(name)=="string" and name:match("^npc_dota_[%w_]+$") and name:sub(1,64) or "-"
    end
    function history.loaded()
        if not db or not state.debug or not controls.history:Get() then return end
        local stamp=string.format("unified=1 enabled=%s badge=%s",tostring(controls.enable:Get()),tostring(controls.badge:Get()))
        if db[stampKey]~=stamp then db[stampKey]=stamp end
        history.hud()
    end
    local function persist(hero,t,prev,choice,hits,damage,gap,p,done)
        if not db or not state.debug or not controls.history:Get() or not prev then return end
        local ms=planner.ms
        local age=choice and ms(t-choice.t) or -1
        local series,trail,bands={},{},{}
        local nextSlot=1
        for j=0,n-1 do
            local r=buffer[(head-j-1)%maxRows+1]
            local elapsed=t-r.t
            if elapsed>2 or (#series>=6 and nextSlot>3) then break end
            if r.epoch==state.epoch then
                if r.kind=="H" and #series<6 then
                    series[#series+1]=string.format("%d/%d/%s",ms(elapsed),math.floor(r.damage+.5),r.unit or "-")
                elseif r.kind=="F" and r.action and nextSlot<=3 then
                    -- Pick real decisions near three earlier instants. Leave
                    -- empty slots empty when an order or a pause blocked work.
                    while nextSlot<=3 and elapsed>nextSlot*.3+.14 do nextSlot=nextSlot+1 end
                    if nextSlot<=3 and elapsed>=nextSlot*.3-.04 then
                        bands[#bands+1]=tostring(r.thr or "-")
                        trail[#trail+1]=string.format("%d/%d/%.0f/%.0f/%d/%d/%s",
                            ms(elapsed),r.hp,r.need or 0,r.pulseAmount or 0,
                            ms(r.firstGain),ms(r.slowGain),r.reason or "-")
                        nextSlot=nextSlot+1
                    end
                end
            end
        end
        local s=string.format("v1 life=%d t=%.3f hero=%s item=%s state=%s hp=%s max=%s T=%s on=%s frame_age_ms=%d gap_ms=%d ping_ms=%d frame_ms=%d hits=%d dmg=%.1f",
            state.life,t,unitName(hero),prev.form or "-",prev.state or "-",tostring(prev.hp),tostring(prev.cap),tostring(prev.thr),
            tostring(prev.on),ms(t-prev.t),ms(gap),ms(prev.ping),ms(prev.frame),hits,damage)
        if choice then
            s=s..string.format(" plan=%s/%s age_ms=%d partial=%s need=%.1f dot=%.1f stacks=%d hold=%.1f best=%.1f hp_extra=%.1f",
                choice.action or "-",choice.reason or "-",age,tostring(choice.partial),choice.need or -1,
                choice.dot or -1,choice.stack or 0,choice.hold or -1,choice.best or -1,choice.hpExtra or 0)
            s=s..string.format(" pulse_hp=%.1f pulse_ms=%d first_ms=%d slow_ms=%d clock_n=%d adaptive=%s",
                choice.pulseAmount or 0,ms(choice.pulseAt),ms(choice.firstGain),ms(choice.slowGain),
                choice.clockN or 0,tostring(choice.adaptive==true))
        end
        if p and p.firstReturn then
            s=s..string.format(" return=%s order_gap_ms=%d tries=%d proof=%s",p.paired and "pair" or p.early and "ready" or "timer",
                ms(p.firstReturn-p.offOrder),p.tries,p.proof or "-")
        end
        s=s..string.format(" phase=%s verdict=%s cmd_ms=%d off_ack_ms=%d on_ack_ms=%d prev_full=%s ago_ms=%d last_hits=%s",
            p and p.phase or "-",p and "pending" or drive.verdict or "-",ms(p and t-p.issued),
            ms(p and p.seenOff and p.seenOff-p.offOrder),ms(p and p.proof~="ramp" and p.seenOn and p.seenOn-p.onOrder),
            done and done.action or "-",ms(done and t-done.t),table.concat(series,","))
        s=s.." mode="..(prev.manual and "custom" or "auto")
        -- Leave room for two late hit callbacks under the 1400-byte record cap.
        if #trail>0 then
            local suffix=" trail="..table.concat(trail,",").." bands="..table.concat(bands,",")
            if #s+#suffix<=1220 then s=s..suffix end
        end
        if #s>1400 then return end
        local old=db[cacheKey]
        if old~=nil and type(old)~="string" then return end
        local out={s}
        if old then
            for line in old:gmatch("[^\n]+") do
                if #out>=8 then break end
                if #line<=1400 and line:sub(1,3)=="v1 " then out[#out+1]=line end
            end
        end
        db[cacheKey]=table.concat(out,"\n")
        return s
    end
    -- Some clients deliver the killing hit after the first dead frame.
    -- Keep it separate from the pre-death totals and never touch a newer record.
    local function lateHit(h,t)
        if not db or not state.debug or not controls.history:Get() or not late.row
           or Entity.IsAlive(h.target) or late.count>=2 then return end
        local old=db[cacheKey]
        if type(old)~="string" or old:match("^[^\n]+")~=late.row then return end
        local nextRow=late.row..string.format(" late=%d/%d/%s",planner.ms(t-late.t),
            math.floor(h.damage+.5),unitName(h.source))
        if #nextRow>1400 then return end
        db[cacheKey]=nextRow..old:sub(#late.row+1)
        late.row,late.count=nextRow,late.count+1
    end
    local function out(tag,life,fmt,...)
        if Log and Log.Write then
            local line=("[Better Armlet "..BUILD.."] event="..tag.." life="..tostring(life).." ")..string.format(fmt,...)
            pcall(Log.Write,line)
        end
    end
    local function add(kind,t)
        head=head%maxRows+1
        local r=buffer[head]
        if not r then r={} buffer[head]=r end
        if n==maxRows then overwritten=r.t end
        n=math.min(n+1,maxRows)
        r.kind,r.t,r.seq,r.epoch=kind,t,state.seq,state.epoch
        return r
    end
    function history.reset()
        guard("flush window",history.flushRisk,true)
        head,n,overwritten,current,last,late=0,0,nil,nil,nil,nil
        history.clearPlans()
        if not controls.history:Get() then frozen=nil end
    end
    function history.frame(t,hp,cap,tick)
        late=nil
        local r=current
        if not r or r~=buffer[head] or r.tick~=tick or r.epoch~=state.epoch then
            r=add("F",t)
            r.dt=last and (t-last) or 0
            r.need,r.eta,r.partial,r.origin,r.count,r.loss,r.dot,r.bonus,r.net,r.stack=nil,nil,nil,nil,nil,nil,nil,nil,nil,nil
            r.hold,r.now,r.best,r.action,r.reason,r.wait=nil,nil,nil,nil,nil,nil
            r.pulseAmount,r.pulseAt,r.firstGain,r.slowGain,r.clockN,r.adaptive=nil,nil,nil,nil,nil,nil
            r.dispatch,r.cast,r.watch,r.sent=nil,nil,nil,nil
        end
        current,last=r,t
        r.t,r.seq,r.tick,r.hp,r.cap=t,state.seq,tick,hp,cap
        r.on,r.form,r.state,r.thr=view.itemOn,view.itemName,view.status,view.thr
        r.manual=controls.limits:Get()==1
        r.pad,r.radius,r.lower=state.margin(),state.radius(),state.hold()
        r.relaxed,r.elapsedHit,r.matchedNet,r.idleAttacks,r.exchange=nil,nil,nil,nil,nil
        r.pending=drive.pending and drive.pending.id
        r.phase=drive.pending and drive.pending.phase
        r.ping,r.frame=state.lastPing,number(GlobalVars.GetAbsFrameTime(),0)
        r.ramp=state.cycle and state.cycle.ramp and state.cycle.ramp.stage
        r.sourceCount,r.h1,r.h2,r.h3=0,nil,nil,nil
    end
    function history.finish()
        local r=current
        if r and r.seq==state.seq and r.epoch==state.epoch then
            r.state,r.thr,r.phase,r.pending=view.status,view.thr,drive.pending and drive.pending.phase,drive.pending and drive.pending.id
        end
    end
    function history.forecast(c)
        local r=current
        if not r or r.seq~=c.seq or r.epoch~=state.epoch then return end
        r.need,r.eta,r.partial,r.origin,r.count=c.need,c.first,c.incomplete or c.dotPartial or c.uncertainTime or false,c.leader,#c.rows
        r.dot,r.bonus,r.net,r.stack=c.dotDamage,c.bonusDamage,c.rate,c.spears
        r.hpExtra=c.hpExtra
        local d=c.choice
        r.action,r.reason,r.wait=d and d.action,d and d.reason,d and d.delay
        r.pad,r.radius,r.lower=state.margin(),state.radius(),state.hold()
        r.relaxed,r.elapsedHit=d and d.idleReview or false,c.spent~=nil
        r.matchedNet,r.idleAttacks,r.exchange=c.matchedNet,d and d.idleAttacks,d and d.exchange
        r.dispatch,r.cast,r.watch,r.sent=d and d.dispatch,d and d.castSource,d and d.watch,d and d.order
        if not r.cast and (c.castRisk or c.castTail) then
            for _,e in ipairs(c.rows) do if e.windup or e.lingering then r.cast=e.src break end end
        end
        r.hold,r.now,r.best=d and d.hold,d and d.now,d and d.floor
        r.pulseAmount,r.pulseAt=d and d.pulseAmount,d and d.pulseAt
        r.firstGain,r.slowGain,r.clockN,r.adaptive=d and d.first,d and d.slowFirst,d and d.clockN,d and d.calibrated
        if d and d.partial then r.partial=true end
        r.sourceCount=math.min(4,#c.rows)
        history.capturePlan(c,r)
        for i=1,r.sourceCount do
            local src=c.rows[i]
            local h=r[i] or {}
            r[i]=h
            h.from,h.src,h.at,h.hp,h.sure=src.name,src.src,src.eta,src.window,src.flight or src.dotCertain
        end
    end
    function history.hurt(h)
        if not finite(h.damage) or h.damage<=0 then return end
        local t=GameRules.GetGameTime()
        if not finite(t) then return end
        if state.debug then history.riskContact(h,t) end
        if late then
            if t-late.t>=0 and t-late.t<=.20 then
                out("BA_LATE_HIT",late.life,"t=%.3f damage=%.1f",t,h.damage)
                guard("late hit summary",lateHit,h,t)
            end
            return
        end
        local r=add("H",t)
        r.damage,r.actor=h.damage,h.source and index(h.source)
        r.unit=state.debug and unitName(h.source) or nil
        r.spell=nil
        if h.ability and valid(h.ability) and Entity.IsAbility(h.ability) then
            local name=Ability.GetName(h.ability)
            if type(name)=="string" and name:match("^[%w_]+$") then r.spell=name:sub(1,44) end
        end
    end
    local ms=planner.ms
    function history.flush(limit)
        history.flushRisk(limit>=384)
        local q=frozen
        if not q then return end
        if not controls.history:Get() then frozen=nil return end
        local lines=0
        while q.i<=q.n and lines<limit do
            local r=q.buffer[(q.head-q.n+q.i-1)%maxRows+1]
            q.i=q.i+1
            if r.t>=q.start and r.t<=q.stop+.001 then
                if r.kind=="H" then
                    out("BA_HIT",q.life,"epoch=%d t=%.4f source=%s damage=%.1f spell=%s",r.epoch,r.t,tostring(r.actor),r.damage,r.spell or "-")
                else
                    local detail=""
                    for i=1,r.sourceCount do
                        local h=r[i]
                        detail=detail..string.format(" %s/%s=%.1f@%d%s",h.from or "-",h.src or "-",h.hp,ms(h.at),h.sure and "*" or "")
                    end
                    out("BA_FRAME",q.life,
                      "seq=%d epoch=%d t=%.4f tick=%d delta_ms=%d frame_ms=%d net_ms=%d item=%s on=%s hp=%s max=%s T=%s status=%s id=%s phase=%s ramp=%s hits=%d dmg=%.1f first_ms=%d dot=%.1f bonus=%.1f stacks=%d loss_rate=%.1f partial=%s decision=%s reason=%s delay_ms=%d hold=%.1f immediate=%.1f best=%.1f pulse_hp=%.1f pulse_ms=%d gain_ms=%d slow_ms=%d clock_n=%d adaptive=%s%s",
                      r.seq,r.epoch,r.t,r.tick,ms(r.dt),ms(r.frame),ms(r.ping),r.form or "-",tostring(r.on),
                      tostring(r.hp),tostring(r.cap),tostring(r.thr),r.state or "-",tostring(r.pending),r.phase or "-",
                      tostring(r.ramp),r.count or -1,r.need or -1,ms(r.eta),r.dot or -1,r.bonus or -1,r.stack or -1,
                      r.net or -1,tostring(r.partial),r.action or "-",r.reason or "-",ms(r.wait),r.hold or -1,r.now or -1,r.best or -1,
                      r.pulseAmount or 0,ms(r.pulseAt),ms(r.firstGain),ms(r.slowGain),r.clockN or 0,tostring(r.adaptive==true),detail)
                end
                lines=lines+1
            end
        end
        if q.i>q.n then
            out("BA_END_HISTORY",q.life,"t=%.4f",q.stop)
            spare,frozen=q.buffer,nil
        end
    end
    function history.death(hero,t)
        if not controls.history:Get() or n==0 then return false end
        local frames,hits,damage,gap=0,0,0,0
        local earliest,lastFrame,latest,latestHit,latestCast,latestCommand
        for j=1,n do
            local r=buffer[(head-n+j-1)%maxRows+1]
            if r.t>=t-2 and r.t<=t+.001 then
                earliest=earliest or r.t
                if r.kind=="F" then
                    frames=frames+1
                    gap=math.max(gap,r.dt)
                    if r.epoch==state.epoch then
                        lastFrame=r
                        if r.action then latest=r end
                        if r.cast then latestCast=r end
                        if r.dispatch then latestCommand=r end
                    end
                else
                    hits,damage=hits+1,damage+r.damage
                    if r.epoch==state.epoch then latestHit=r end
                end
            end
        end
        if not earliest then return false end
        if frozen then
            out("BA_TRUNCATED",frozen.life,"reason=%s","next_death")
            spare=frozen.buffer
        end
        local p,done=drive.pending,drive.completed
        local ack=p and p.proof~="ramp" and (p.seenOn or p.seenOff)
        local stage=p and (p.proof=="ramp" and "growth" or p.seenOn and "on" or p.seenOff and "off" or "waiting") or "-"
        out("BA_DEATH",state.life,
            "t=%.4f epoch=%d span_ms=%d frames=%d hits=%d damage_seen=%.1f gap_ms=%d last_age_ms=%d last_hp=%s last_phase=%s action=%s reason=%s plan_age_ms=%d id=%s verdict=%s truncated=%s cmd_age_ms=%d observed=%s ack_age_ms=%d last_full_id=%d last_full=%s full_age_ms=%d first_ms=%d full_ms=%d item=%s panel=%s link=%s return_block=%s",
            t,state.epoch,ms(t-earliest),frames,hits,damage,ms(gap),ms(lastFrame and t-lastFrame.t),
            tostring(lastFrame and lastFrame.hp),p and p.phase or "-",latest and latest.action or "-",
            latest and latest.reason or "-",ms(latest and t-latest.t),tostring(p and p.id),p and "pending" or drive.verdict or "-",
            tostring(overwritten~=nil and overwritten>=t-2),ms(p and t-p.issued),stage,ms(ack and t-ack),
            done and done.id or 0,done and done.action or "-",ms(done and t-done.t),ms(done and done.first),ms(done and done.span),
            lastFrame and lastFrame.form or view.itemName or "-",lastFrame and lastFrame.state or "-",
            view.block or "-",p and p.controlKind or "-")
        -- Facts only. Neither a button request nor a missing callback proves
        -- what happened on the server. Keep this line useful without debug.
        out("BA_CHECK",state.life,
            "rev=auto1 epoch=%d unit=%s item=%s on=%s hp=%s threshold=%s range=%s ping_ms=%d frame_ms=%d panel=%s link=%s decision=%s reason=%s watch=%s cast=%s cast_age_ms=%d request=%s order=%s request_age_ms=%d ack=%s hits_seen=%d last_spell=%s last_damage=%.1f estimate_age_ms=%d auto_rev=1 pad_hp=%d radius=%d lower_ms=%d idle_review=%s hp_match=%s net_tick=%.1f idle_swings=%d pool_guard=2 exchange_rev=3 exchange=%s mix_rev=2",
            state.epoch,unitName(hero),lastFrame and lastFrame.form or view.itemName or "-",
            tostring(lastFrame and lastFrame.on),tostring(lastFrame and lastFrame.hp),
            tostring(lastFrame and lastFrame.thr),lastFrame and (lastFrame.manual and "custom" or "auto") or "-",
            ms(lastFrame and lastFrame.ping),ms(lastFrame and lastFrame.frame),
            lastFrame and lastFrame.state or "-",view.block or "-",
            latest and latest.action or "-",latest and latest.reason or "-",latest and latest.watch or "-",
            latestCast and latestCast.cast or "-",ms(latestCast and t-latestCast.t),
            latestCommand and latestCommand.dispatch or "-",tostring(latestCommand and latestCommand.sent),
            ms(latestCommand and t-latestCommand.t),stage,hits,latestHit and latestHit.spell or "-",
            latestHit and latestHit.damage or 0,ms(cadence.inferredAt and t-cadence.inferredAt),
            latest and latest.pad or -1,latest and latest.radius or -1,ms(latest and latest.lower),
            tostring(latest and latest.relaxed==true),tostring(latest and latest.elapsedHit==true),
            latest and latest.matchedNet or 0,latest and latest.idleAttacks or 0,latest and latest.exchange or "-")
        local saved,row=guard("death summary",persist,hero,t,lastFrame,latest,hits,damage,gap,p,done)
        if state.debug and db then
            local actual={}
            for j=0,n-1 do
                local h=buffer[(head-j-1)%maxRows+1]
                if t-h.t>2 or #actual>=6 then break end
                if h.kind=="H" and h.epoch==state.epoch then
                    actual[#actual+1]=string.format("%d/%s/%.1f/%s",ms(t-h.t),tostring(h.actor or "-"),h.damage,h.spell or "-")
                end
            end
            guard("window summary",history.endWindow,t)
            guard("plan summary",history.savePlans,t,actual)
        end
        frozen={buffer=buffer,head=head,n=n,i=1,life=state.life,start=t-2,stop=t}
        buffer,spare,head,n,current=spare or {},nil,0,0,nil
        history.flush(6)
        return saved and row or true
    end
    function history.afterDeath(t,token)
        late={t=t,life=state.life-1,row=type(token)=="string" and token or nil,count=0}
    end
end
-- Keep distinct decisions even when several callbacks share a server tick.
-- No entity handles in snapshots. Persist only a bounded summary when
-- a risk is observed, separately from the decision to issue commands.
do
    local recent,cursor,used={},0,0
    local recordRisk,risk,writeAt
    local windowStep,windows
    local ms,fmt=planner.ms,string.format
    local key="better_armlet.decisions_v3"
    local function safe(name)
        return type(name)=="string" and name:match("^[%w_]+$") and name:sub(1,54) or "-"
    end
    function history.clearPlans()
        cursor,used=0,0
        risk,writeAt,windows=nil,nil,nil
    end
    local function insert(r,e)
        local at=e.eta or math.huge
        local pos=r.n+1
        while pos>1 and (r[pos-1].eta or math.huge)>at do pos=pos-1 end
        if pos>6 then return end
        r.n=math.min(r.n+1,6)
        local o,h=e.origin,r[r.n] or {}
        for j=r.n,pos+1,-1 do r[j]=r[j-1] end
        r[pos]=h
        h.eta,h.amount,h.spread,h.confirmed=e.eta,e.damage,e.spread,e.confirmed
        h.id=o and o.sourceID
        h.actor=o and (o.owner or (o.kind~="dot" and o.clock~="phase" and o.sourceID))
        h.name=o and o.src
        h.kind=o and (o.clock or (o.flight and "flight") or o.kind)
        h.period,h.n=o and (o.period or o.step),o and o.samples
        h.phaseTrace=o and o.phaseTrace
        local q=e.scale
        h.priced=q and q.live
        h.fixed,h.lost,h.perHP,h.perMax=q and q.fixed,q and q.lost,q and q.perHP,q and q.perMax
    end
    function history.capturePlan(c,frame)
        if not c.planRows or not c.choice or not state.debug or not controls.history:Get() then return end
        cursor=cursor%64+1
        used=math.min(used+1,64)
        local r=recent[cursor] or {}
        recent[cursor]=r
        r.at,r.seq,r.epoch,r.hp,r.cap=c.now,c.seq,c.epoch,frame.hp,frame.cap
        r.decision,r.n,r.total=c.choice,0,#c.planRows
        r.arrival,r.cause,r.rivals=c.newSource,c.newReason,c.rivals
        r.ping,r.frame,r.tick=state.lastPing,frame.frame,c.tick
        r.learned,r.dots=c.syncedAttacks,c.syncedDots
        r.kind,r.on,r.t=state.form,frame.on,view.resetT
        r.partial,r.step=c.choice.partial,math.max(c.tick,frame.frame)
        r.barrier=(c.poolP or 0)+(c.poolM or 0)+(c.poolA or 0)
        for i=1,#c.planRows do insert(r,c.planRows[i]) end
        recordRisk(r)
        windowStep(c,r)
    end
    local function minima(p)
        if not p then return "-" end
        return fmt("%.1f/%.1f/%.1f/%.1f%s",p.normal,p.wide,p.likely,p.worst,p.veto and ("/"..p.veto) or "")
    end
    local function describe(r)
        local hit=fmt("%s/%s/%s/%s/%s/%.1f/%d/%d/%s/%d/%d",
            r.confirmed and "C" or "P",tostring(r.actor or "-"),tostring(r.id or "-"),
            safe(r.name),safe(r.kind),r.amount,ms(r.eta),ms(r.spread),
            r.priced and "live" or r.fixed and "floor" or "fixed",ms(r.period),r.n or 0)
        if r.fixed then hit=hit..fmt("/%.2f/%.2f/%.6f/%.6f",r.fixed,r.lost,r.perMax,r.perHP) end
        return hit
    end
    local function attack(r,actor)
        if not r then return end
        for i=1,r.n do
            local h=r[i]
            if h.name=="attack" and (not actor or h.actor==actor) then return h end
        end
    end
    local function compact(h)
        if not h then return "-" end
        local text=fmt("%s/%s/%s/%d/%d",h.confirmed and "C" or "P",tostring(h.actor or "-"),
            safe(h.kind),ms(h.eta),ms(h.spread))
        local a=h.phaseTrace
        if a then
            text=text..fmt("/%s/%d/%d/%d/%d/%d/%d/%s",safe(a.reason),a.n or 0,ms(a.age),
                ms(a.mid),ms(a.period),ms(a.travel),ms(a.ready),safe(a.closed))
        end
        return text
    end
    -- Capture a transition, not just the last 33 ms. The 64-slot ring can
    -- wrap before death. Keep only scalar copies of the interesting steps.
    local windowKey="better_armlet.window_v1"
    local function verdict(path)
        if not path then return "-" end
        return path.veto or (path.floor>0 and "safe" or "risk")
    end
    local function stepData(r)
        if not r then return end
        local d=r.decision
        local shot=attack(r)
        local text=fmt("%d/%d/%.0f/%s/%s/%s/%d/%d/%d/%d/%d/%.0f/%s/%d/%d/%s/%d/%d/%d",
             r.hp,r.t,r.need,safe(d.reason),safe(r.nowVerdict),safe(r.nextVerdict),
             ms(d.first),ms(d.slowFirst),d.clockN or 0,d.seedN or 0,
             ms(r.burn),r.burnHP or 0,safe(r.check),ms(r.lastSafe),ms(shot and shot.eta),safe(d.dispatch),
             ms(r.burnPad),d.trigger or r.t,r.total)
        return {at=r.at,text=text}
    end
    local function nearDeath(t,s)
        if not s then return "-" end
        return ms(t-s.at).."/"..s.text
    end
    local function persistWindow(t,stage,w)
        if not db or not w or w.epoch~=state.epoch or not state.debug or not controls.history:Get() then return end
        local row=fmt("v1 build=PAIR-03c life=%d epoch=%d t=%.3f item=%s stage=%s losses=%d advances=%d first_kind=%s last_kind=%s before=%s first=%s latest=%s lead=%s",
            state.life,w.epoch,t,w.item,stage,w.n,w.orders,w.kind or "-",w.lastKind or "-",
            nearDeath(t,w.before),nearDeath(t,w.first),nearDeath(t,w.latest),nearDeath(t,w.lead))
        local function append(k,value)
            if value and #row+#k+#value+2<=1400 then row=row.." "..k.."="..value end
        end
        if w.n>1 then append("last_before",nearDeath(t,w.lastBefore)) end
        append("final",nearDeath(t,w.final))
        append("first_dot",w.dot)
        append("first_base",w.compare)
        append("source",w.source)
        append("prior",w.prior)
        append("lead_source",w.leadSource)
        if #row>1400 then return end
        local old=db[windowKey]
        if old~=nil and type(old)~="string" then return end
        local out={row}
        local first=true
        for line in (old or ""):gmatch("[^\n]+") do
            if #out>=8 then break end
            if not (first and line==w.written) and line:sub(1,3)=="v1 " and #line<=1400 then
                out[#out+1]=line
            end
            first=false
        end
        w.written,w.lastWrite=row,t
        db[windowKey]=table.concat(out,"\n")
        trace("event=BA_WINDOW %s",row)
    end
    function history.endWindow(death)
        if not windows then return end
        windows.final=stepData(recent[cursor])
        persistWindow(death,"death",windows)
    end
    windowStep=function(c,r)
        local a,d=c.future,r.decision
        r.need,r.check,r.lastSafe=c.need,a and a.why,a and a.lastSafe
        local paths=a and a.test or d
        r.nowVerdict,r.nextVerdict=verdict(paths.instant),verdict(paths.nextTick)
        r.burn,r.burnPad,r.burnHP=c.traceAt,c.tracePad,c.traceHP
        local lost
        if d.reason=="no_window" then lost="near"
        elseif a and a.test and a.recheck and not a.lastSafe then lost="far" end
        if not windows and not lost and not d.extended then return end
        local w=windows or {epoch=r.epoch,item=r.kind,n=0,orders=0}
        windows=w
        local changed=false
        if lost and lost~=w.active then
            local prev=used>1 and recent[(cursor-2)%64+1] or nil
            if prev and (prev.epoch~=r.epoch or r.at-prev.at>.5) then prev=nil end
            w.n=w.n+1
            w.lastBefore,w.latest,w.lastKind=stepData(prev),stepData(r),lost
            if not w.first then
                w.first,w.before,w.kind=w.latest,w.lastBefore,lost
                w.source=safe((lost=="far" and a and a.source) or c.source)
                w.dot=safe(c.traceName)
                if a and a.test then
                    w.compare=fmt("%s/%s/%s",safe(a.base),safe(a.baseNow),safe(a.baseNext))
                end
            end
            changed=true
        end
        w.active=lost
        if d.extended then
            if d.dispatch=="sent" then w.orders=w.orders+1 end
            w.lead=stepData(r)
            w.leadSource=safe(a.source)
            w.prior=fmt("%s/%s/%s",safe(a.base),safe(a.baseNow),safe(a.baseNext))
            changed=true
        end
        if changed and (not w.lastWrite or r.at-w.lastWrite>=.5) then
            persistWindow(r.at,"live",w)
        end
    end
    recordRisk=function(r)
        local d=r.decision
        if not d.watch then
            if risk and risk.open then
                risk.open,risk.pending=false,true
                risk.after=d.action.."/"..d.reason
                risk.afterMs=ms(r.at-risk.start)
            end
            return
        end
        if not risk then risk={count=0} end
        if risk.open and risk.actor==d.actor and not risk.hitMs then
            if risk.stage~=d.watch then risk.stage,risk.pending=d.watch,true end
            return
        end
        local prev=used>1 and recent[(cursor-2)%64+1]
        risk.actor,risk.stage,risk.start,risk.count=d.actor,d.watch,r.at,risk.count+1
        risk.open,risk.pending,risk.after,risk.afterMs,risk.hitMs=true,true,nil,nil,nil
        risk.detail=fmt("v1 build=PAIR-03c life=%d epoch=%d t=%.3f item=%s hp=%d T=%d n=%d src=%s cause=%s lo=%d hi=%d first=%d slow=%d prev=%s current=%s",
            state.life,r.epoch,r.at,r.kind,r.hp,r.t,risk.count,tostring(d.actor),safe(d.watch),
            ms(d.early),ms(d.late),ms(d.first),ms(d.slowFirst),
            compact(attack(prev,d.actor)),compact(attack(r,d.actor)))
        trace("event=BA_ATTACK_WINDOW %s",risk.detail)
    end
    function history.riskContact(h,t)
        if risk and not risk.hitMs and t>=risk.start and t-risk.start<=settings.ABUSE_RECOVER
           and not h.ability and not (type(h)=="table" and h.isAttack==false)
           and h.source and index(h.source)==risk.actor then
            risk.hitMs,risk.pending=ms(t-risk.start),true
        end
    end
    function history.flushRisk(force)
        if not risk or not risk.pending or not db or not state.debug or not controls.history:Get() then return end
        if not force and writeAt and view.now<writeAt then return end
        local row=risk.detail..fmt(" stage=%s contact_ms=%d after=%s after_ms=%d",
            safe(risk.stage),risk.hitMs or -1,risk.after or "-",risk.afterMs or -1)
        local k="better_armlet.attack_v1"
        if db[k]==nil or type(db[k])=="string" then db[k]=row end
        risk.pending,writeAt=false,view.now+1
    end
    function history.savePlans(death,hits)
        if not db or not state.debug or not controls.history:Get() then return end
        local last,prior,previous
        for offset=0,used-1 do
            local r=recent[(cursor-offset-1)%64+1]
            if r.epoch==state.epoch and r.at<=death+.001 and death-r.at<=2 then
                if not last then last=r
                else
                    previous=previous or r
                    if r.decision.reason~=last.decision.reason or r.decision.order
                       or r.decision.delay~=last.decision.delay or last.at-r.at>=.09 then
                        prior=r
                        break
                    end
                end
            end
        end
        if not last then return end
        local d=last.decision
        local line=fmt("v3 life=%d t=%.3f item=%s age_ms=%d seq=%d hp=%s cap=%s on=%s T=%s trigger=%s action=%s/%s delay_ms=%d dispatch=%s id=%s partial=%s",
            state.life,death,last.kind,ms(death-last.at),last.seq,tostring(last.hp),tostring(last.cap),tostring(last.on),
            tostring(last.t),tostring(d.trigger),d.action,d.reason,ms(d.delay),safe(d.dispatch),tostring(d.order or "-"),tostring(last.partial))
        line=line..fmt(" tick=%d frame=%d ping=%d step=%d pulse=%.1f/%d first=%d/%d shields=%.1f foes=%d arrival=%s/%s clocks=%d/%d",
            ms(last.tick),ms(last.frame),ms(last.ping),ms(last.step),d.pulseAmount or 0,ms(d.pulseAt),ms(d.first),ms(d.slowFirst),
            last.barrier,last.rivals or 0,tostring(last.arrival or "-"),safe(last.cause),last.learned,last.dots)
        line=line.." hold="..minima(d.waitPath).." now="..minima(d.instant).." next="..minima(d.nextTick).." picked="..minima(d.selected)
        if prior then
            local p=prior.decision
            line=line..fmt(" prior=%d/%s/%s/%s/%d",ms(death-prior.at),tostring(prior.hp),p.action,p.reason,ms(p.delay))
        end
        line=line.." actual="..table.concat(hits,",").." predicted="..last.total
        for j=1,last.n do
            local part=" h"..j.."="..describe(last[j])
            if #line+#part>1370 then line=line.." cut="..(last.total-j+1) break end
            line=line..part
            if j==6 and last.total>j then line=line.." cut="..(last.total-j) end
        end
        -- Optional suffix only. Never displace the existing event list.
        local h=attack(last)
        local old=attack(previous,h and h.actor) or attack(previous)
        if d.watch then
            local w=fmt(" watch=%s/%s/%d/%d",safe(d.watch),tostring(d.actor),ms(d.early),ms(d.late))
            if #line+#w<=1400 then line=line..w end
        end
        if h or old then
            local extra=fmt(" prev_ms=%d prev_attack=%s last_attack=%s",
                previous and ms(death-previous.at) or -1,compact(old),compact(h))
            if #line+#extra<=1400 then line=line..extra end
        end
        local extra=fmt(" seed=%d/%d long_ms=%d",d.seedN or 0,ms(d.seedAge),ms(d.lookTime))
        if #line+#extra<=1400 then line=line..extra end
        if #line>1400 then return end
        trace("event=BA_PATHS %s",line)
        local old=db[key]
        if old~=nil and type(old)~="string" then return end
        local rows={line}
        for entry in (old or ""):gmatch("[^\n]+") do
            if #rows>=8 then break end
            if #entry<=1400 and entry:sub(1,3)=="v3 " then rows[#rows+1]=entry end
        end
        db[key]=table.concat(rows,"\n")
    end
end

local function installHud()
	local rect, top, pool, images = {}, {}, {}, {}
	local version, groups_version, hover, missing_up, mouse_outside
	local font, bold, icons, col, p1, p2, p3, uv0, uv1
	local scale, count, width, full, wanted, drawn, shrink_from, shrink_t
	local theme_at, blur, focus, opacity, shade = 0, 1, 0, 0, 184
	local last_ru, last_mask, last_timer, last_screen, last_notice
	local detail, detailW, detailH, detailColor
	local cells, columns, rows, cellW, cellH, gridW, gridH = {}, 0, 0, 0, 0, 0, 0
	local gap, last_height, last_zoom, isMini, grid, meter, expanded, bodyH, panelH
	local phase, gradientOK, blurOK = 0, true, true
	local example={version=-1,visible=true,status="ok",itemOn=true,drive=true,
		ctx={need=287,single=255,horizon=.726,window=.126,first=.22,nextGroup=.46,packet=255,byHit=562,rows={
			{name="tower",kind="tower",sourceID=-1,window=255,eta=.22},
			{name="creep",kind="creep",sourceID=-2,window=32,eta=.46}
		}}}
	local palette = {
		{17,17,25, 249,100,159, 133,149,240},
		{17,17,40, 190,133,255, 66,232,223},
		{34,19,24, 255,113,102, 255,198,84},
		{10,25,40, 93,192,255, 149,255,229},
		{24,18,41, 255,104,181, 125,149,255},
	}
	local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max
	local glyph = {heart="", warn="", skull="", up="", down="", tower="", creep=""}
	local status_text = {
        manual = {"Ручное нажатие","Manual input"},
        retry = {"Нет ответа · включи вручную","No response · turn on manually"},
        duplicate = {"Уже загружен Better Armlet","Duplicate Better Armlet"},
        legacy = {"Выключи старый фикс","Disable legacy fix"},
		waiting = {"Ожидание предмета", "Waiting for item"},
		paused = {"Пауза", "Paused"},
		dead = {"Герой мёртв", "Dead"},
        missing = {"Неизвестен интервал предмета","Unknown cooldown"},
        preview = {"Sabatons отключены","Sabatons disabled"},

        stunned={"Оглушение","Stunned"}, channel={"Идёт канал","Channeling"},
        teleport={"Телепортация","Teleporting"}, ice_blast={"Под Ice Blast","Ice Blast"},
        unavailable={"Нельзя использовать","Item unavailable"},
		stale = {"Устарело", "Stale estimate"},
        conflict = {"Выключи штатный Abuse в Umbrella","Turn off native Abuse in Umbrella"},
		muted = {"Предметы недоступны", "Items muted"},
		swap = {"Смена предмета", "Swapping items"},
		ambiguous = {"Два предмета", "Two items"},

        unknown = {"Проверь \"Абуз Армлета\" в Umbrella","Check Armlet Abuse in Umbrella"},
		invalid = {"Проверь границы HP", "Check HP limits"},

	}

	local function round(x)
		return floor(x + 0.5)
	end

	local function allowed(v)
		return v and v.visible and controls.enable:Get() and controls.pill:Get()
			and (not Menu.VisualsIsEnabled or Menu.VisualsIsEnabled())
	end

	local function precedes(a, b)
		if a.dmg ~= b.dmg then return a.dmg > b.dmg end
		if a.eta ~= b.eta then return a.eta < b.eta end
		if a.id ~= b.id then return a.id < b.id end
		return a.key < b.key
	end

	local function prepare(v)
		if not allowed(v) or not controls.pill_cause:Get() or not v.ctx or not v.ctx.rows then
			groups_version = nil
			return
		end
		if groups_version == v.version then return end
		groups_version = v.version
		for i = #top, 1, -1 do top[i] = nil end
		local groups = {}
		for _, row in ipairs(v.ctx.rows) do
			if row.kind~="dot" and finite(row.window) and row.window > 0 then
				local flight = row.flight or row.kind == "projectile"
				local key = tostring(row.sourceID or row.name) .. "/" .. row.kind .. (flight and "/f" or "/a")
				local g = groups[key]
				if not g then
					g = {name = row.name, kind = row.kind, flight = flight, key = key,
						id = tonumber(row.sourceID) or math.huge, dmg = 0, eta = math.huge}
					groups[key] = g
				end
				g.dmg = g.dmg + row.window
				g.hidden = g.hidden or row.hidden or row.dormant
				if finite(row.eta) then g.eta = min(g.eta, row.eta) end
			end
		end
		for _, g in pairs(groups) do
			local n = #top + 1
			while n > 1 and precedes(g, top[n-1]) do n = n - 1 end
			if n <= settings.CAUSE_MAX then
				table.insert(top, n, g)
				top[settings.CAUSE_MAX + 1] = nil
			end
		end
	end

	function hud.invalidate()
		hud.refresh,hud.anchor,hud.combatUntil,hud.lastAlarm,hud.alarmUntil=nil,nil,nil,nil,nil
		hud.infoUntil,hud.info,hud.infoAt=nil,nil,nil
		hud.rowWidth=nil
		version, theme_at, groups_version = nil, 0, nil
	end

	local function cancel()
		local d = state.drag
		if d then
			state.pos.x, state.pos.y = d.x, d.y
			state.drag = nil
		end
	end

	function hud.reset(game_end)
		hud.invalidate()
		cancel()
		if game_end then state.swallow = false end
		rect.visible, hover, missing_up, mouse_outside, hud.hoverFor = false, false, nil, false, 0
		version, groups_version, drawn, wanted = nil, nil, nil, nil
		theme_at, focus, opacity, shade = 0, 0, .45, 184
	end

	local function unlocked()
		return not GameRules.IsPaused() and not Menu.Opened() and not Input.IsInputCaptured()
			and not (Input.IsPopupOpen and Input.IsPopupOpen())
	end

	local function fresh(v)
		if controls.lock:Get() or not rect.visible or not allowed(v) or not unlocked() or v.life ~= rect.life
			or v.itemName ~= rect.item or v.status == "dead" then return false end
		local age = GlobalVars.GetFrameCount() - rect.frame
		if age < 0 or age > 1 then return false end
		local me = Heroes.GetLocal()
		if not me or not Entity.IsEntity(me) or not Entity.IsAlive(me) or not rect.item
			or not NPC.HasItem(me, rect.item, true) then return false end
		local sz = Render.ScreenSize()
		return sz.x == rect.sw and sz.y == rect.sh
	end

	local function drag(mx, my)
		local d = state.drag
		state.pos.x = clamp(mx - d.dx, rect.w / 2, rect.sw - rect.w / 2) / rect.sw
		state.pos.y = clamp(my - d.dy, 0, rect.sh - rect.h) / rect.sh
	end

	function hud.key(e)
		if e.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
		if e.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
			if state.swallow then return false end
			if mouse_outside then return true end
			cancel()
			state.swallow, missing_up = false, nil
			if not fresh(state.view) then
				mouse_outside = true
				return true
			end
			local x, y = Input.GetCursorPos()
			if x < rect.x or x >= rect.x + rect.w or y < rect.y or y >= rect.y + rect.h then
				mouse_outside = true
				return true
			end
			state.drag = {x = state.pos.x, y = state.pos.y, dx = x - rect.cx, dy = y - rect.y}
			state.swallow = true
			return false
		elseif e.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
			mouse_outside = false
			if not state.swallow then return true end
			state.swallow, missing_up = false, nil
			if state.drag and fresh(state.view) then
				drag(Input.GetCursorPos())
				state.drag = nil
				local xSaved=hud.saveNumber("better_armlet","pill_x",state.pos.x)
				local ySaved=hud.saveNumber("better_armlet","pill_y",state.pos.y)
				if not xSaved or not ySaved then report("position","storage unavailable") end
			else
				cancel()
			end
			return false
		end
		return true
	end

	local function resources()
		if col then return true end
		local flag = Enum.FontCreate.FONTFLAG_ANTIALIAS
		font = Render.LoadFont("Inter", flag, Enum.FontWeight.NORMAL)
		if not font or font==0 then font = Render.LoadFont("Segoe UI", flag, 400) end
		bold = Render.LoadFont("Inter", flag, Enum.FontWeight.BOLD)
		if not bold or bold==0 then bold = Render.LoadFont("Segoe UI", flag, 700) end
		if not bold or bold==0 then bold = font end
		if not font or font==0 or not bold or bold==0 then return false end
		local ok, id = pcall(Render.LoadFont, "FontAwesomeEx", flag, 400)
		if ok and id and id ~= 0 then icons = id end
		col = {
			ink = Color(249,249,254), dim = Color(189,190,207), green = Color(98,222,170),
			gold = Color(247,202,99), red = Color(255,131,125), accent = Color(239,59,59),
			bg = Color(22,22,22,184), line = Color(38,38,38), sep = Color(44,44,48),
			white = Color(255,255,255), hint = Color(207,209,215), rating = Color(111,214,111),
			right = Color(22,22,22), tip = Color(255,255,255), track = Color(255,255,255,36),
			shadow = Color(0,0,9,65), glass = Color(255,255,255,18), signal = Color(255,255,255,20),
		}
		p1, p2, p3, uv0, uv1 = Vec2(0,0), Vec2(0,0), Vec2(0,0), Vec2(0,0), Vec2(1,1)
		return true
	end

	local function theme()
		if state.clock < theme_at then return end
		theme_at = state.clock + 0.5
		if controls.theme:Get()==0 then
			local primary = Menu.Style("primary")
			if primary then
				local p=palette[1]
				p[4],p[5],p[6]=primary.r,primary.g,primary.b
			end
		end
		if controls.pill_blur:Get() then
			local w = Menu.Find("SettingsHidden", "", "", "", "Visual", "Menu Blur Factor")
			local b = w and w.Get and w:Get()
			blur = finite(b) and clamp(b, 0, 2.5) or 1
		end
	end

	local function segment(t, color, strong, sep, gap, kind, image, gray)
		count = count + 1
		local s = pool[count]
		if not s then s = {} pool[count] = s end
		local f = (kind=="icon" or kind=="small") and icons or (strong and bold or font)
		local size = (kind=="icon" and 14 or kind=="small" and 11 or kind=="info" and 12 or kind=="value" and 14 or 13)*scale
		if s.text ~= t or s.size ~= size or s.font ~= f or s.image ~= image or s.kind ~= kind then
			s.text, s.size, s.font, s.image, s.kind = t, size, f, image, kind
			s.offset = 0
			if image then
				s.w = round(18 * scale)
				s.h = s.w
			else
				local box = Render.TextSize(f, size, t)
				s.w, s.h = ceil(box.x), round(box.y)
				if kind=="icon" then
					s.w = max(s.w,round(18*scale))
					s.offset = round((s.w-box.x)/2)
				end
			end
		end
		s.color, s.gray = color, gray
		local pad=round(controls.space:Get()*scale)
		if count > 1 then width = width + (sep and 1+2*pad or round((gap or 5)*scale)) end
		s.x, s.sep = width, sep and width - pad - 1 or nil
		width = width + s.w
	end

	local function icon(name, color, sep, small, fallback, gap)
		if icons then segment(glyph[name], color, false, sep, gap, small and "small" or "icon")
		elseif fallback then segment(fallback, color, true, sep, gap) end
	end

	local function portrait(g)
		if g.hidden or not g.name or not Render.LoadImage or not Render.Image
			or not g.name:find("^npc_dota_hero_[%w_]+$") then return end
		local id = images[g.name]
		if id == nil then
			local ok, loaded = pcall(Render.LoadImage,"panorama/images/heroes/icons/" .. g.name .. "_png.vtex_c")
			id = ok and finite(loaded) and loaded > 0 and loaded or false
			images[g.name] = id
		end
		return id
	end

	local function hp(value)
		return value>0 and value<1 and "<1" or tostring(round(value))
	end

	-- Never read damage from a retained snapshot while waiting for the next scan.
	local function forecast(v)
		if v.status=="ok" or v.status=="preview" then return v.ctx end
	end

	local function phaseUnknown(c)
		return c and ((finite(c.dotExtra) and c.dotExtra>0) or c.dotUnknown or (c.dotActive and c.uncertainTime))
	end

	local function resetRelevant(c)
		return c.resetUnknown and finite(c.packet) and c.packet>0 and finite(c.first)
			and finite(c.window) and c.first>c.window
	end

	local function uncertain(c)
		return c.incomplete or c.dotPartial or phaseUnknown(c) or c.uncertainTime or c.barrierUncertain
			or c.contactUncertain or resetRelevant(c)
	end

	local function danger(c)
		return c and (c.risk=="hit" or c.risk=="reset")
	end

	local function uncertainLabel(c,ru)
		if c.barrierUncertain then return ru and "Поглощение щитом неизвестно" or "Barrier absorption unknown" end
		if c.contactUncertain then return ru and "Попадание не подтверждено" or "Impact unconfirmed" end
		if resetRelevant(c) then return ru and "Уточняю HP после переключения" or "Rechecking toggle HP" end
		return ru and "Расчёт неполный" or "Incomplete estimate"
	end

	local function ticks(c,ru)
		local a,b=c.dotMinTicks,c.dotMaxTicks
		if not finite(a) or not finite(b) or b<=a then return end
		local ending=" ticks"
		if ru then
			local n=b%10
			ending=b%100>=11 and b%100<=14 and " тиков"
				or n==1 and " тик" or n>=2 and n<=4 and " тика" or " тиков"
		end
		return hp(a).."-"..hp(b)..ending
	end

	local function ms(t,ru)
		return round(max(0,t)*1000)..(ru and " мс" or " ms")
	end

	-- Put the warning first, including on narrow screens. A later lethal group
	-- must use its own pre-impact HP, damage and time together.
	local function alert(c,ru,limit,mini,prefix)
		local hit=c.risk=="hit"
		local before,amount,eta=c.hpAtRisk,c.damageAtRisk,c.firstLethalAt
		if not finite(eta) then before,amount,eta=c.byHit,c.packet,c.first end
		local label=ru and "! Сброс опасен" or "! Reset risk"
		if hit then
			label=ru and "! Риск смерти" or "! Lethal risk"
			if finite(before) and finite(amount) and amount>=before then
				local deficit=amount-before
                label=(ru and "Не хватит " or "Short by ")..(floor(deficit)+1).." HP"

			end
		end
		segment(label,col.red,true,prefix,nil,mini and c.dotActive and "info" or nil)
		local timedCount,timedWidth=count,width
		if mini then
			if hit and not c.dotActive and finite(eta) and not phaseUnknown(c) and not c.uncertainTime then
				segment(ms(eta,ru),col.ink,true,true)
			end
			return timedCount,timedWidth
		end
		local extra
		if hit and finite(eta) and not phaseUnknown(c) and not c.uncertainTime then
			local arrival=ru and "Удар через " or "Hit in "
			if c.evidence=="dot" then arrival=ru and "Тик через " or "Tick in "
			elseif c.evidence=="mixed" then arrival=ru and "Удар и тик через " or "Hit + tick in "
			elseif finite(c.first) and eta>c.first+.001 then arrival=ru and "Опасный удар через " or "Lethal hit in " end
			extra=arrival..ms(eta,ru)
		elseif not hit and not c.resetUnknown and finite(c.resetHP) then
			extra=(ru and "После сброса ~" or "After reset ~")..hp(c.resetHP).." HP"
		end
		if extra then
			local n,w=count,width
			segment(extra,col.ink,true,true)
			if not grid and width+round(14*scale)>limit then
				count,width=n,w
				segment(hit and ("~"..ms(eta,ru)) or ("~"..hp(c.resetHP).." HP"),col.ink,true,true)
			end
		elseif phaseUnknown(c) then
			segment(ticks(c,ru) or (ru and "Время тика неизвестно" or "Tick time unknown"),col.gold,true,true)
		elseif uncertain(c) then
			segment(uncertainLabel(c,ru),col.gold,true,true)
		end
		if mini and extra and uncertain(c) then
			local n,w=count,width
			segment(uncertainLabel(c,ru),col.gold,true,true)
			if width+round(10*scale)>limit then
				count,width=n,w
				segment(ru and "Неточно" or "Partial",col.gold,true,true)
			end
		elseif hit and finite(before) and finite(amount) and amount>=before and not grid then
			local n,w=count,width
			segment(mini and (ru and "Мало HP" or "Low HP") or (ru and "Риск смерти" or "Lethal risk"),col.red,true,true)
			if width+round(14*scale)>limit then count,width=n,w end
		end
	end

	local function cause(g, ru, first)
		local img = portrait(g)
		if img then
			segment(nil, col.white, false, first, 10, nil, img, g.kind == "illusion")
			pool[count].name=g.name
		elseif not g.hidden and (g.kind=="tower" or g.kind=="creep") then
			local text=g.kind=="tower" and (ru and "Вышка" or "Tower") or (ru and "Крип" or "Creep")
			icon(g.kind,col.dim,first,false,text,10)
		else
			local name = not g.hidden and (g.name or ""):match("^npc_dota_hero_([%w_]+)$")
			segment(name or (ru and "Снаряд" or "Shot"), col.dim, false, first, 10)
		end
		local mark = g.flight and "↗ " or g.kind == "illusion" and (ru and "ил. " or "ill. ") or ""
		segment(mark .. "-" .. hp(g.dmg), col.ink, true, false, 6)
	end

	local function seconds(s, ru)
		local t = string.format("%.1f", s)
		return ru and t:gsub("%.", ",") .. " с" or t .. " s"
	end

	local ratingColor, rr, rg, rb
	local function score(c,t,ru,short)
		local value=classicRating(c,t)
		if not value then return end
		ratingColor=value<25 and col.red or value<60 and col.gold or col.green
		segment(ru and "Оценка" or "Rating",col.dim,false,true,nil,short and "info" or nil)
		segment(value.."%",col.rating,true,false)
		if value<25 then icon(value==0 and "skull" or "warn",col.red,false,true,"!") end
	end

	local function headroom(c,t,ru,short)
		local d=t-c.need
		local text=d==0 and "0" or (d<0 and "-" or "+")..hp(math.abs(d))
		segment(d<0 and (ru and "Не хватает" or "Shortfall") or translate("at_txt_chance"),col.dim,false,true)
		if d<0 then text=hp(-d) end
		local color=d<=0 and col.red or d<state.margin() and col.gold or col.green
		segment(text..(short and "" or " HP"),color,true)
	end

	local function periodicBadge(c,t,ru,mini)
		if not c or not c.dotActive then return end
		local spears=c.spears or 0
		local label=spears>0 and ((ru and "Копья ×" or "Spears ×")..spears) or (ru and "Период. урон" or "DoT")
		local range=ticks(c,ru)
		if c.dotUnknown then
			label=label..(ru and " · нет оценки" or " · unknown")
		elseif range then
			label=(spears>0 and label.." · " or "")..range
		elseif phaseUnknown(c) then
			label=label..(ru and " · время тика неизвестно" or " · tick time unknown")
		elseif finite(c.dotDamage) and c.dotDamage>0 and (not mini or spears==0) then
			label=label.." ~"..hp(c.dotDamage)
		end
		local over=finite(t) and finite(c.need) and c.need>=t
		segment(label,over and col.red or col.gold,true,true)
		if over then icon("warn",col.red,false,true,"!") end
	end

	-- The presentation clock never delays calculations, commands or a new
	-- lethal alert. For a cleared reset warning retain just its label, never
	-- an old damage, countdown or HP estimate.
	local function stableHUD(v,now)
		local ctx=forecast(v)
		local busy=v~=example and ctx and (ctx.need>0 or ctx.dotActive or danger(ctx))
		if busy then hud.combatUntil=now+1.25 end
		hud.combat=ctx~=nil and v~=example and now<(hud.combatUntil or 0)
		if not hud.combat then
			hud.lastAlarm,hud.alarmUntil,hud.anchor=nil,nil,nil
		elseif danger(ctx) then
			hud.lastAlarm,hud.alarmUntil=ctx.risk,now+((ctx.risk=="hit" or ctx.dotActive) and .80 or .30)
		elseif now>=(hud.alarmUntil or 0) then
			hud.lastAlarm=nil
		end
		hud.recent=hud.lastAlarm and not danger(ctx)
		return hud.lastAlarm
	end
	local function tag(v,notice,live)
		if v~=example and v.drive==true and v.status=="ok" and isMini then
			local start=v.itemOn==false and not (drive.pending and drive.pending.action=="reset")
			icon("heart",col.accent,false,false,"♥")
			segment(start and (isRU() and "Старт" or "Start") or (isRU() and "Порог" or "Limit"),col.dim,false,false,5,"info")
		else
			local change=notice and live
			local symbol=change and (v.thr>v.before and "up" or "down") or "heart"
			icon(symbol,col.accent,false,false,change and (v.thr>v.before and "↑" or "↓") or "♥")
		end
	end
	local function warning(v,c,ru,limit,mini,tight)
        if v~=example and v.status~="ok" then return false end
        local choice=c and c.choice
        if mini and v.stage then return false end
        if c and c.risk=="hit" and choice and choice.holdNoShield~=nil and choice.hold>0
            and choice.holdNoShield<choice.hold then
            tag(v,false,false)
            segment(hp(v.thr).." HP",col.ink,true,false,5)
            segment((ru and "Со щитом ~" or "Shielded ~")..hp(choice.hold).." HP",col.hint,true,true)
            if not mini then segment((ru and "Без щита ~" or "Without shield ~")..hp(choice.holdNoShield).." HP",col.gold,true,true) end
            return true
        end
		if not danger(c) and not hud.recent then return false end
		local prefix=not tight and finite(v.thr) and (grid or mini or limit>=round(380*scale))
		if prefix then
			tag(v,false,false)
			segment(hp(v.thr).." HP",col.ink,true,false,5)
		end
		local timedCount,timedWidth
		if mini and hud.lastAlarm=="reset" then
			segment(ru and "Риск сброса" or "Reset risk",hud.recent and col.gold or col.red,true,prefix,nil,"info")
		elseif hud.recent then
			segment(mini and (ru and "Была угроза" or "Recent risk") or hud.lastAlarm=="reset" and (ru and "Риск сброса" or "Reset risk") or
				(ru and "Недавний риск" or "Recent danger"),col.gold,true,prefix,nil,mini and "info" or nil)
		else
			timedCount,timedWidth=alert(c,ru,limit,mini,prefix)
		end

		return true
	end
	local function quiet(v,ru)
		if v~=example and drive.lossTime and v.now and v.now>=drive.lossTime and v.now-drive.lossTime<.85 then
			local loss=controls.damage:Get() and drive.lastLoss
			if loss and loss>=1 then
				segment((ru and "Получено " or "Took ")..hp(loss),col.gold,true,true)
			else segment(ru and "Был удар" or "Recent hit",col.gold,true,true) end
		else
			segment(ru and "Угроз нет" or "No threats",col.hint,false,true)
		end
	end
	local function compose(v,ru,short,tight,notice,preview,live,complete,limit)
		count,width,ratingColor=0,round(12*scale),nil
		local c,actual=forecast(v),finite(v.thr)
		local change=notice and actual and live
		if v==example then segment(ru and "Пример" or "Demo",col.gold,true) end
		if warning(v,c,ru,limit,false,tight) then return end
		tag(v,notice,live)
		local caption=preview or (not short and not hud.combat) or not actual
		if caption and not tight then
			segment(preview and (ru and "В меню" or "In menu") or translate("at_txt_thr"),col.dim,false,false,8)
		end
		segment(actual and (hp(v.thr).." HP") or (ru and "нет данных" or "unavailable"),col.ink,true,false,caption and not tight and 5 or 8)
		if preview and complete and finite(v.target) then
			segment(ru and "Совет" or "Suggested",col.dim,false,true)
			segment(hp(v.target).." HP",col.ink,true)
		elseif live and complete and c.need==0 and not c.dotActive then
			quiet(v,ru)
		elseif live and complete and not c.dotActive and not tight and controls.score:Get() then
			score(c,v.thr,ru,short and not grid)
		elseif live and complete and not c.dotActive and c.need>=v.thr then
			icon("warn",col.red,true,true,"!")
		end
		periodicBadge(c,v.thr,ru,tight)
		if not tight and c and finite(c.need) and controls.damage:Get() then
			local label=ru and "Урон" or "Damage"
			if not short and finite(c.horizon) then
				label=label..(ru and " за " or " in ")..seconds(c.horizon,ru)
			end
			segment(label, col.dim, false, true)
			local amount=hp(c.need)
			if finite(c.dotExtra) and c.dotExtra>0 then amount=amount.."-"..hp(c.need+c.dotExtra)
			elseif c.dotUnknown or c.incomplete then amount="≥"..amount
			elseif c.dotActive or not complete then amount="~"..amount end
			segment(amount,col.ink,true)
		end
		if not tight and live and complete and not c.dotUnknown and controls.chance:Get() and c.need>0 then
			headroom(c,v.thr,ru,short)
		end
	end

	local function addDetail(text, color, limit, required)
		if not text or text=="" then return end
		if grid then
			segment(text,color or col.hint,false,true,nil,"info")
			return true
		end
		local nextText=detail and (detail.."   ·   "..text) or text
		local box=Render.TextSize(font,12*scale,nextText)
		if box.x+round(24*scale)>limit and not required then return false end
		detail,detailW,detailH=nextText,ceil(box.x),round(box.y)
		if not detailColor then detailColor=color or col.hint end
		return true
	end

	local function details(v,ru,short,preview,timer,limit)
		local c,st=forecast(v),v.status
		local explain=expanded and not state.drag
		local text=status_text[st]
		detail,detailW,detailH,detailColor=nil,nil,nil,nil
		if text then
			local tone=(st=="preview" or st=="manual" or st=="paused" or st=="pending") and col.hint or col.gold
			local info=text[ru and 1 or 2]
			if st=="preview" and explain and not grid then
            info=ru and 'Включи "Использовать Sabatons"' or "Enable Use Sabatons"
			end
			if st=="preview" and not addDetail(info,tone,limit) then
            addDetail(ru and "Sabatons выкл" or "Sabatons off",tone,limit,true)
			elseif st~="preview" then
				addDetail(info,tone,limit,true)
			end
		end

		local timeline=controls.timeline:Get() or explain
		if c and (timeline or danger(c)) and not state.drag then
			local lethal=c.risk=="hit" and finite(c.firstLethalAt)
			local before,amount=c.byHit,c.packet
			if lethal then before,amount=c.hpAtRisk,c.damageAtRisk end
			if finite(before) and finite(amount) then
				local label=(ru and "К удару ~" or "Before hit ~")..hp(before).." HP"
				local damage=(ru and "Урон ~" or "Damage ~")..hp(amount)
				if uncertain(c) then damage=(ru and "Известный урон ~" or "Known damage ~")..hp(amount) end
				if not addDetail(label.."   ·   "..damage,col.hint,limit) then
					addDetail(hp(before).." HP − "..hp(amount),col.hint,limit)
				end
			end
            if explain and c.risk=="hit" and c.barrierTotal and c.barrierTotal>0
                and not (c.choice and c.choice.holdNoShield) then
                addDetail(ru and "Тип щита не подтверждён" or "Barrier type uncertain",col.hint,limit)
            end

            if explain and c and c.choice and not state.drag then
                local p=c.choice
                if p.reason=="defer" then
                    addDetail(ru and "Ждём после удара" or "Wait until after hit",col.gold,limit)
                elseif p.reason=="no_window" or p.reason=="wait_hit" then
                    addDetail(ru and "Опасно снимать силу" or "Unsafe to drop strength",col.gold,limit)
                elseif p.reason=="past_peak" then
                    addDetail(ru and "Порог после прошлого удара" or "Previous hit holds threshold",col.hint,limit)
                elseif p.reason=="keep_pool" then
                    addDetail(ru and "Сохраняем текущие HP" or "Keeping current HP",col.hint,limit)
                elseif p.reason=="keep_reserve" then
                    addDetail(ru and "Выгоднее сохранить HP" or "Safer to keep HP",col.hint,limit)
                elseif p.reason=="contact_gap" then
                    addDetail(ru and "Удары идут подряд" or "Hits in quick succession",col.hint,limit)
                elseif p.reason=="uncommitted" then
                    addDetail(ru and "Жду начала атаки" or "Waiting for attack",col.hint,limit)
                elseif p.reason=="cast_cancelled" then
                    addDetail(ru and "Враг отменил каст" or "Enemy cast cancelled",col.hint,limit)
                elseif p.reason=="await_contact" or p.reason=="await_impact" then
                    addDetail(ru and "Проверяю второй удар" or "Checking next hit",col.hint,limit)
                end
            end

			if timeline and finite(c.first) and not c.uncertainTime and not phaseUnknown(c) then
				local later=lethal and c.firstLethalAt>c.first+.001
				if c.risk~="hit" or later then
					addDetail((later and (ru and "Первый ~" or "First ~") or (ru and "До удара ~" or "Impact ~"))..ms(c.first,ru),col.hint,limit)
				end
				if finite(c.nextGroup) and c.nextGroup>c.first+.001 and (not later or math.abs(c.nextGroup-c.firstLethalAt)>.001) then
					addDetail((ru and "Следующий ~" or "Next ~")..ms(c.nextGroup,ru),col.hint,limit)
				end
			end
		end
		if c and phaseUnknown(c) then
			if ticks(c,ru) then addDetail(ru and "Время тика неизвестно" or "Tick time unknown",col.gold,limit) end
			if finite(c.dotExtra) and c.dotExtra>0 and finite(c.dotLower) and finite(c.dotUpper) and c.dotUpper>c.dotLower then
				addDetail((ru and "Порог " or "Threshold ")..hp(c.dotLower).."-"..hp(c.dotUpper).." HP",col.gold,limit)
			end
		end
		if c and uncertain(c) and (not phaseUnknown(c) or resetRelevant(c) or c.barrierUncertain or c.contactUncertain) then
			addDetail(uncertainLabel(c,ru),col.gold,limit)
		end
		if c and timeline and finite(c.brickDamage) and c.brickDamage>0 then
			addDetail("Brick ~"..hp(c.brickDamage).." HP"..(ru and " в сумме" or " included"),col.hint,limit)
			if finite(c.barrierDamage) and c.barrierDamage>0 then
				addDetail((ru and "Урон щиту " or "Barrier damage ")..hp(c.barrierDamage),col.hint,limit)
			end
			if finite(c.barrierNow) then addDetail((ru and "Щит " or "Barrier ")..hp(c.barrierNow),col.hint,limit) end
		end
        if v.stage and drive.pending then
            local verb=drive.pending.action=="start" and (ru and "Включение" or "Starting") or (ru and "Сброс" or "Reset")
            addDetail(verb,col.accent,limit)
        end
		if st=="ok" and v.boots and short and not explain and not grid and controls.show_item_state:Get() then addDetail("Sabatons",col.dim,limit) end
        if st=="ok" and timer>0 and finite(v.target) and not danger(c) and v.thr==v.resetT then
			addDetail((ru and "Снижение до " or "Lower to ")..hp(v.target).." HP"..(ru and " через " or " in ")..seconds(timer/10,ru),col.dim,limit)
		end
		if (not short or explain or grid) and st~="ambiguous" and controls.show_item_state:Get() then
			if not preview and type(v.itemOn)=="boolean" then
				local item=v.boots and "Sabatons" or "Armlet"
				local prefix=grid and short and "" or (ru and "Эффект " or "Effect of ")
				local action=v.itemOn and (ru and " активен" or " active") or (ru and " снят" or " inactive")
				if ru and v.boots and prefix=="" then action=v.itemOn and " активны" or " неактивны" end
				addDetail(prefix..item..action,col.dim,limit)
			end
            if v.drive==true and st=="ok" then addDetail(ru and "Авто" or "Auto",col.dim,limit) end
		end
	end

	local function fixed(v,ru,limit)
		if v==example or v.status~="ok" then return end
		local n,w=count,width
		local low,high=state.range()
		local c=forecast(v)
        if v.itemOn==false and (controls.limits:Get()==0 or state.splitStart()) and not (drive.pending and drive.pending.action=="reset") then
            if expanded and finite(v.resetT) then
                segment((ru and "Порог сброса " or "Reset threshold ")..hp(v.resetT).." HP",col.dim,false,true)
            end
		elseif v.drive==true and high and v.thr==high and (v.why=="CLAMPED"
            or (v.target==high and c and finite(c.need) and (c.pressure or c.need)+state.margin()>high)) then
			segment(ru and "Достигнут максимум" or "Maximum reached",col.gold,true,true)
		elseif low and low==high then
            segment((ru and "Один порог " or "Fixed HP ")..hp(low),col.gold,true,true)

		elseif low and expanded then
			segment(hp(low).."-"..hp(high).." HP",col.dim,false,true)
		end
		if not grid and width+round(14*scale)>limit then count,width=n,w end
	end

	-- The optional label has its own clock. Never cache HP, stack counts,
	-- mode, estimates, or a previous warning as current information.
	local function miniInfo(v,c,ru,complete)
		local now=v.now or 0
		local key
		if c.dotActive then
			key=(c.spears or 0)>0 and "spears" or "dot"
		elseif not complete then key="partial"
		elseif c.need==0 then key="quiet"
		elseif controls.damage:Get() then key="damage"
		elseif controls.score:Get() then key="score"
		else key="active" end
		if hud.infoAt and now<hud.infoAt then hud.infoUntil=nil end
		hud.infoAt=now
		if now<(hud.infoUntil or 0) and not resetRelevant(c) then
			-- A brief change of confidence must not flash the score for one
			-- frame. Never retain a number or "no threats" across a change.
			if hud.info=="partial" and (key=="quiet" or ((key=="score" or key=="damage") and not c.dotActive and c.need<v.thr)) then
				key="partial"
			elseif hud.info=="dot" and key=="spears" then key="dot" end
		end
		if key~=hud.info then
			hud.info,hud.infoUntil=key,now+.80
		end
		if key=="spears" then
			segment((ru and "Копья ×" or "Spears ×")..c.spears,c.need>=v.thr and col.red or col.gold,true,true)
		elseif key=="dot" then
			local value=complete and controls.damage:Get() and finite(c.dotDamage) and c.dotDamage>0
			segment((ru and "Период. урон" or "DoT")..(value and " ≈"..hp(c.dotDamage) or ""),c.need>=v.thr and col.red or col.gold,true,true,nil,"info")
		elseif key=="partial" then
			segment(resetRelevant(c) and uncertainLabel(c,ru) or (ru and "Уточняю" or "Checking"),col.gold,true,true)
		elseif key=="damage" then
			segment(ru and "Урон" or "Damage",col.dim,false,true,nil,"info")
			segment("≈"..hp(c.need),c.need>=v.thr and col.red or col.hint,true,false,4)
		elseif key=="score" then score(c,v.thr,ru,true)
		elseif key=="quiet" then quiet(v,ru)
		elseif c.need>=v.thr then icon("warn",col.red,true,true,"!") end
	end
	function hud.miniRow(v,ru,notice,live,complete,limit)
		count,width,ratingColor=0,round(8*scale),nil
		detail,detailW,detailH,detailColor=nil,nil,nil,nil
		local c,st=forecast(v),v.status
		local change=notice and live
		if v==example then segment(ru and "Пример" or "Demo",col.gold,true) end
		if warning(v,c,ru,limit,true,false) then
			full=2*ceil((width+round(10*scale))/2)
			return
		end
		if st=="stale" or st=="swap" or st=="dead" or st=="ambiguous" or st=="waiting" then
			segment(status_text[st][ru and 1 or 2],col.gold,true)
			full=2*ceil((width+round(10*scale))/2)
			return
		end
		tag(v,notice,live)
		if finite(v.thr) then
			local arrow=change and (v.thr>v.before and " ↑" or " ↓") or ""
			segment(hp(v.thr).." HP"..arrow,col.ink,true,false,5,"value")
		end
        if live and v.stage and drive.pending then
            local cold=drive.pending.action=="start"
            local label=cold and (ru and "Включение" or "Starting") or (ru and "Сброс" or "Reset")
            if drive.pending.uncertain then label=ru and "Нет ответа" or "No reply" end
            segment(label,drive.pending.uncertain and col.gold or col.accent,true,true)
            if c and (c.spears or 0)>0 then segment((ru and "Копья ×" or "Spears ×")..c.spears,col.gold,true,true) end
        elseif live and c then
			local low,high=state.range()
			if low and low==high and not c.dotActive and st=="ok" then fixed(v,ru,limit)
			else miniInfo(v,c,ru,complete) end
		else
			local label,tone=nil,col.gold
            if status_text[st] then label=status_text[st][ru and 1 or 2]
            elseif c then label=uncertainLabel(c,ru)
            else label=ru and "Уточняю" or "Checking" end

			segment(label,tone,true,count>1)

		end
		full=2*ceil((width+round(10*scale))/2)
	end

	local function arrange(limit)
		local n,maxW=0,0
		for i=1,count do
			local s=pool[i]
			if i==1 or s.sep then
				n=n+1
				local cell=cells[n]
				if not cell then cell={} cells[n]=cell end
				cell.x=s.x
			end
			local cell=cells[n]
			cell.w=s.x+s.w-cell.x
			maxW=max(maxW,cell.w)
			s.cell=n
		end
		local inset=round(4*scale)
		cellW=maxW+gap*2
		cellH=2*ceil((12+controls.space:Get()*.32)*scale)
		columns=max(1,min(n,controls.layout:Get(),floor((limit-2*inset)/cellW)))
		rows=ceil(n/columns)
		gridW=cellW*columns+2*inset
		gridH=cellH*rows+2*inset
		full=gridW
		for i=1,count do
			local s=pool[i]
			local j=s.cell-1
			local cell=cells[s.cell]
			local row=floor(j/columns)
			local slots=min(columns,n-row*columns)
			local cw=columns*cellW/slots
			local left=inset+(j%columns)*cw
			s.gx=round(left+(cw-cell.w)*.5+s.x-cell.x)
			s.gy=inset+row*cellH+cellH*.5
			s.rule=(i>1 and s.sep and j%columns~=0) and round(left) or nil
		end
	end

	local function layout(v,ru,compact,notice,timer,limit,mini)
		local c,st=forecast(v),v.status
		local pad=round(14*scale)
		gap=round(controls.space:Get()*scale)
		grid=not mini and controls.layout:Get()~=0
        local preview=false
		local live=finite(v.thr) and st=="ok" and v.drive==true
		local complete=c and finite(c.need) and not uncertain(c) and not danger(c)
		if mini or st~="ok" or st=="stale" or st=="swap" or st=="dead" or st=="ambiguous" or st=="waiting" then
			grid=false
			hud.miniRow(v,ru,notice,live,complete,limit)
			return
		end
		local brief=compact and (not expanded or state.drag~=nil)
		compose(v,ru,brief,false,notice,preview,live,complete,limit)
		if not grid and width+pad>limit and not brief then compose(v,ru,true,false,notice,preview,live,complete,limit) end
		if not grid and width+pad>limit then compose(v,ru,true,true,false,preview,live,complete,limit) end
		fixed(v,ru,limit)
		if c and controls.pill_cause:Get() and not state.drag then
			prepare(v)
			if c.hint and c.hint~="" and c.hint~="?" then
				local n,w=count,width
				segment((ru and "Каст " or "Cast ")..c.hint,col.gold,false,true)
				if not grid and width+pad>limit then count,width=n,w end
			end
			if groups_version==v.version then
				for i=1,min(#top,controls.sources:Get()) do
					local n,w=count,width
					cause(top[i],ru,grid or i==1)
					if not grid and width+pad>limit then count,width=n,w break end
				end
			end
		end
		details(v,ru,compact,preview,timer,limit)
		if grid then arrange(limit) return end
		full=max(width+pad,detail and detailW+round(24*scale) or 0)
		if full<limit then full=2*ceil(full/2) end
	end

	local function fit(v,ru,compact,notice,timer,limit,height,mini,zoom)
		isMini=mini
		scale=zoom
		for attempt=1,5 do
			layout(v,ru,compact,notice,timer,limit,isMini)
			local body=grid and gridH or 2*round((isMini and 14 or 17)*scale)
			local h=body+(detail and round(24*scale) or 0)+(meter and ceil(5*scale) or 0)
			if full<=limit and h<=height then return body,h end
			local fitScale=scale*min(limit/full,height/h)*.96
			if fitScale<.65 and not isMini then
				isMini,scale=true,zoom
			else
				scale=max(.52,min(scale-.01,fitScale))
			end
		end
		return nil,nil
	end

	local function animate(dt, limit)
		if not drawn or full >= drawn then
			drawn, wanted = full, full
		elseif wanted ~= full then
			shrink_from, shrink_t, wanted = drawn, 0, full
		end
		if drawn > wanted then
			shrink_t = min(1, shrink_t + dt / settings.WIDTH_TIME)
			drawn = wanted + (shrink_from - wanted) * (1 - shrink_t)^3
		end
		return min(limit, max(full,2 * round(drawn / 2)))
	end

	local function mix(a,b,t) return round(a+(b-a)*t) end
	local function tint(c,p,i,j,t)
		c:Set(mix(p[i],p[j],t),mix(p[i+1],p[j+1],t),mix(p[i+2],p[j+2],t),255)
	end
	local function rainbow(c,angle)
		c:Set(round(172+78*math.sin(angle)),round(172+78*math.sin(angle+2.0944)),round(172+78*math.sin(angle+4.1888)),255)
	end
	local function colors(dt,v)
		local style,effect=controls.theme:Get(),controls.fx:Get()
		local p=palette[style+1] or palette[1]
		if style==4 then
			local a,b,c=controls.accent1:Get(),controls.accent2:Get(),controls.backdrop:Get()
			local k=min(1,63/max(1,.21*c.r+.72*c.g+.07*c.b))
			p[1],p[2],p[3]=round(c.r*k),round(c.g*k),round(c.b*k)
			p[4],p[5],p[6],p[7],p[8],p[9]=a.r,a.g,a.b,b.r,b.g,b.b
		end
		local intensity=style==0 and .065 or .13
		if effect~=0 and (v==example or not GameRules.IsPaused()) then phase=(phase+dt/max(2,controls.speed:Get()))%1 end
		if effect==3 then
			rainbow(col.accent,phase*6.2832)
			rainbow(col.tip,phase*6.2832+1.85)
			intensity=.135
		else
			local t=effect==1 and .5-.5*math.cos(phase*6.2832) or 0
			if effect==2 then intensity=.11-.06*math.cos(phase*6.2832)
			elseif effect==1 then intensity=.14 end
			tint(col.accent,p,4,7,t)
			tint(col.tip,p,7,4,t)
		end
		local a,b=col.accent,col.tip
		local alpha=round(shade*opacity)
		col.bg:Set(mix(p[1],a.r,intensity),mix(p[2],a.g,intensity),mix(p[3],a.b,intensity),alpha)
		col.right:Set(mix(p[1],b.r,intensity),mix(p[2],b.g,intensity),mix(p[3],b.b,intensity),alpha)
		if danger(forecast(v)) then
			col.bg:Set(24,16,20,245)
			col.right:Set(24,16,20,245)
		end
		local edge=(style==0 and .19 or .35)+.16*focus
		col.line:Set(mix(46,a.r,edge),mix(46,a.g,edge),mix(50,a.b,edge),round(255*opacity))
		col.sep:Set(220,225,249,39)
		col.signal:Set(a.r,a.g,a.b,round(38*opacity))
		return intensity>0
	end
	local function fill(a,b,left,right,r,flags)
		if right and gradientOK and Render.Gradient then
			gradientOK=pcall(Render.Gradient,a,b,left,right,left,right,r,flags)
			if gradientOK then return end
		end
		Render.FilledRect(a,b,left,r,flags)
	end
	local function rule(x1,y1,x2,y2)
		p1:Set(x1,y1)
		p2:Set(x2,y2)
		Render.FilledRect(p1,p2,col.sep)
	end
	local function paint(x,y,w,h,body,dt,notice,mini,v)
		local r=min(round(controls.corners:Get()*scale),floor(h/2))
		local flags=Enum.DrawFlags.RoundCornersAll
		local cy=y+body/2
		local pad=hover and 6 or 0
		hover=not Menu.Opened() and Input.IsCursorInRect(x-pad,y-pad,w+2*pad,h+2*pad)
		focus=focus+((hover or state.drag) and 1-focus or -focus)*(1-math.exp(-dt*20))
		local a=1-math.exp(-dt*12)
		opacity=opacity+(1-opacity)*(1-math.exp(-dt*18))
		local alpha=controls.alpha:Get()*2.55
		shade=shade+(min(255,alpha+(notice and 36 or 0))-shade)*a
		if ratingColor then
			if not rr or ratingColor==col.red then
				rr,rg,rb=ratingColor.r,ratingColor.g,ratingColor.b
			else
				rr=rr+(ratingColor.r-rr)*a
				rg=rg+(ratingColor.g-rg)*a
				rb=rb+(ratingColor.b-rb)*a
			end
			col.rating:Set(round(rr),round(rg),round(rb),255)
		else rr=nil end
		local decorated=colors(dt,v)
		if r>0 and y+h+2<=rect.sh then
			p1:Set(x,y+2)
			p2:Set(x+w,y+h+2)
			Render.FilledRect(p1,p2,col.shadow,r,flags)
		end
		p1:Set(x,y)
		p2:Set(x+w,y+h)
		if blurOK and controls.pill_blur:Get() and blur>0.02 and Render.Blur then
			blurOK=pcall(Render.Blur,p1,p2,blur,opacity*opacity,r,flags)
		end
		fill(p1,p2,col.bg,decorated and col.right,r,flags)
		Render.Rect(p1,p2,col.line,r,flags,1)
		local inset=round(4*scale)
		if mini and count>1 and pool[1].kind=="icon" and pool[1].text==glyph.heart then
			local size=math.min(body-4,round(20*scale))
			local left=x+pool[1].x+round((pool[1].w-size)*.5)
			p1:Set(left,round(cy-size*.5))
			p2:Set(left+size,p1.y+size)
			Render.FilledRect(p1,p2,col.signal,round(5*scale),flags)
		end
		if controls.theme:Get()==0 and controls.fx:Get()==0 then
			local inner=max(r,round(7*scale))
			p1:Set(x+inner,y+1)
			p2:Set(x+w-inner,y+2)
			Render.FilledRect(p1,p2,col.glass)
		elseif decorated then
			local inner=max(r,round(10*scale))
			p1:Set(x+inner,y+1)
			p2:Set(x+w-inner,y+1+max(1,round(2*scale)))
			fill(p1,p2,col.accent,col.tip,scale,flags)
		else
			local ypad=min(floor(body/2)-1,max(r,round(8*scale)))
			p1:Set(x,y+ypad)
			p2:Set(x+2.5*scale,y+body-ypad)
			Render.FilledRect(p1,p2,col.accent,scale,flags)
		end
		local div=controls.dividers:Get()
		local gx=x+floor((w-gridW)/2)
		if grid and div then
			for j=1,rows-1 do
				local yy=y+inset+cellH*j
				rule(gx+inset+gap/2,yy,gx+gridW-inset-gap/2,yy+1)
			end
		end
		local start=(hud.combat or mini) and x or x+floor((w-width-round(14*scale))/2)
		for i=1,count do
			local s=pool[i]
			if grid then
				local center=y+s.gy
				if div and s.rule then
					rule(gx+s.rule,center-cellH*.29,gx+s.rule+1,center+cellH*.29)
				end
				p3:Set(gx+s.gx+s.offset,round(center-s.h/2))
			elseif s.sep and div then
				p1:Set(start+s.sep,cy-round(8*scale))
				p2:Set(start+s.sep+1,cy+round(8*scale))
				Render.FilledRect(p1,p2,col.sep)
			end
			if not grid then p3:Set(start+s.x+s.offset,round(cy-s.h/2)) end
			if s.image then
				p1:Set(s.w,s.h)
				if not pcall(Render.Image,s.image,p3,p1,col.white,round(4*scale),flags,uv0,uv1,s.gray and 1 or 0) then
					images[s.name]=false
					version=nil
					Render.Text(bold,13*scale,"•",p3,col.dim)
				end
			else
				Render.Text(s.font,s.size,s.text,p3,s.color)
			end
		end
		local bottom=h-(meter and ceil(5*scale) or 0)
		if detail then
			if div then rule(x+round(12*scale),y+body,x+w-round(12*scale),y+body+1) end
			p3:Set(x+floor((w-detailW)/2),y+body+floor((bottom-body-detailH)/2))
			Render.Text(font,12*scale,detail,p3,detailColor)
		end
		if meter then
			local inner=max(r,round(10*scale))
			local len=w-2*inner
			local f=v.ctx.need/v.thr
			p1:Set(x+inner,y+bottom-1)
			p2:Set(x+w-inner,y+bottom+max(1,round(2*scale)))
			Render.FilledRect(p1,p2,col.track,scale,flags)
			if f>0 and len>0 then
				p2:Set(x+inner+max(1,round(min(1,f)*len)),p2.y)
				if f>=1 then fill(p1,p2,col.red,nil,scale,flags)
				else fill(p1,p2,col.accent,decorated and col.tip,scale,flags) end
			end
		end
	end

	function hud.draw(dt,lobby)
		if mouse_outside and not Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
			mouse_outside = false
		end
		if not lobby and state.swallow then
			if Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
				missing_up = nil
			elseif missing_up then
				cancel()
				state.swallow, missing_up = false, nil
			else
				missing_up = true
			end
		end
		local v = lobby and example or state.view
		if not v.visible and controls.example:Get() and Menu.Opened() then v=example end
		if not allowed(v) then
			if rect.visible or state.drag then hud.reset() end
			return
		end
		if v==example then
			local low,high=state.range()
			local value=threshold(v.ctx.need)
			if low then value=clamp(value,low,high) end
			if value~=v.thr then
				v.thr,v.target,v.version=value,value,v.version-1
			end
		end
		if state.drag and not lobby then
			if fresh(v) then drag(Input.GetCursorPos()) else cancel() end
		end
		rect.visible = false
		local screen = Render.ScreenSize()
		if not screen or screen.x < 1 or screen.y < 1 or not resources() then return end
		theme()
		local ru, compact = isRU(), controls.pill_compact:Get()
		expanded=v~=example and controls.expand:Get() and hover and unlocked() and not state.drag
		if expanded then hud.hoverFor=(hud.hoverFor or 0)+dt else hud.hoverFor=0 end
		local mini=controls.layout:Get()==0 and controls.mini:Get() and hud.hoverFor<0.18
		meter=controls.meter:Get() and v.status=="ok" and v.drive==true and finite(v.thr) and v.thr>0
			and v.ctx and finite(v.ctx.need) and not uncertain(v.ctx) and not danger(v.ctx)
		local mask = (compact and 1 or 0) + (controls.pill_cause:Get() and 2 or 0)
			+ (controls.timeline:Get() and 4 or 0) + (controls.chance:Get() and 8 or 0)
			+ (state.drag and 16 or 0) + (controls.score:Get() and 32 or 0) + (mini and 256 or 0)
			+ (controls.damage:Get() and 64 or 0) + (expanded and 128 or 0) + (meter and 512 or 0)
		local zoom = clamp(controls.pill_scale:Get(),65,180) / 100
		local notice = controls.notify:Get() and finite(v.notifyUntil) and v.notifyUntil > state.clock
			and finite(v.before) and finite(v.thr) and v.thr ~= v.before and v.status=="ok"
		local timer = controls.timer:Get() and not mini and v.why == "HOLD" and finite(v.holdLeft) and max(0, ceil(v.holdLeft * 10)) or 0
		local limit = floor(screen.x)
		local now=v~=example and v.now or state.clock
		local alarm=stableHUD(v,now)
		local ctx=forecast(v)
		local sync=ctx and resetRelevant(ctx) or false
		local fatal=ctx and not ctx.dotActive and finite(v.thr) and ctx.single and ctx.single>=v.thr or false
		local dots=ctx and ctx.dotActive or false
		local partial=ctx and uncertain(ctx) or false
		local spears=ctx and ctx.spears or 0
		local nativeState=v.drive
		local style=last_zoom~=zoom or last_screen~=limit or last_height~=screen.y or last_mask~=mask or last_ru~=ru
		if style or state.drag then hud.anchor,hud.rowWidth=nil,nil end
		if hud.mode~=v.status or not mini then hud.infoUntil,hud.info=nil,nil end
		local priority=hud.stage~=v.stage or style or hud.mode~=v.status or hud.alarm~=alarm or version==nil
			or hud.shownT~=v.thr or hud.busy~=hud.combat or hud.sync~=sync or hud.fatal~=fatal or hud.dots~=dots
			or hud.partial~=partial or hud.spears~=spears or hud.native~=nativeState
		local due=not hud.combat or now>=(hud.refresh or 0) or alarm=="hit" or state.drag
		if priority or (due and (version~=v.version or last_timer~=timer or last_notice~=notice or hud.wasRecent~=hud.recent)) then
			bodyH,panelH=fit(v,ru,compact,notice,timer,limit,floor(screen.y),mini,zoom)
			if not hud.refresh or now>=hud.refresh or style then hud.refresh=now+.2 end
            hud.stage=v.stage
			hud.sync,hud.fatal,hud.dots=sync,fatal,dots
			hud.partial,hud.spears,hud.native=partial,spears,nativeState
			hud.busy,hud.mode,hud.alarm,hud.shownT,hud.wasRecent=hud.combat,v.status,alarm,v.thr,hud.recent
			last_zoom,last_height=zoom,screen.y
			version, last_mask, last_timer = v.version, mask, timer
			last_screen, last_ru, last_notice = limit, ru, notice
		end
		local body,h=bodyH,panelH
		if not h or full>limit or h>screen.y then cancel() return end
		-- Let a short row reclaim its space even during continuous combat.
		local w
		if isMini and hud.combat then
			-- Absorb small changes such as one extra digit without retaining
			-- space from an earlier long warning or the expanded panel.
			local prev=hud.rowWidth or 0
			w=prev>=full and prev<=full+12 and prev or full
			hud.rowWidth,drawn,wanted=w,w,w
		else
			hud.rowWidth=nil
			w=animate(dt,limit)
		end
		local x = clamp(round(screen.x * (v==example and .5 or state.pos.x) - w / 2), 0, limit - w)
		if hud.combat and isMini and not state.drag then
			hud.anchor=hud.anchor or x
			x=clamp(hud.anchor,0,limit-w)
		end
		local y = clamp(round(screen.y * (v==example and .045 or state.pos.y)), 0, floor(screen.y) - h)
		rect.sw, rect.sh = screen.x, screen.y
		paint(x, y, w, h, body, dt, notice, isMini,v)
		if v==example then return end
		rect.x, rect.y, rect.w, rect.h, rect.cx = x, y, w, h, x + w / 2
		rect.frame, rect.life, rect.item, rect.visible = GlobalVars.GetFrameCount(), v.life, v.itemName, true
	end

	-- OnFrame also runs in the lobby. Render the sample only, without looking up
	-- a hero, changing the threshold, saving a position or publishing a hitbox.
	function hud.drawPreview()
		if not controls.example:Get() or not Engine or type(Engine.IsInGame)~="function" or Engine.IsInGame()
			or not Menu.Opened() or not allowed(example)
			or state.view.visible or state.drag or state.swallow or (state.upd and state.upd.card_open) then return end
		local dt=clamp(number(GlobalVars.GetAbsFrameTime(),0),0,0.1)
		hud.draw(dt,true)
	end
end
installHud()
do
    local slot,itemRef,sw,sh,nextBounds,frameSeen
    local x,y,w,h,method
    local font,bg,fg,p1,p2,caption,size,labelW,labelH,labelArea,labelHeight
    local lastInfo,probeAt,native,hidden
    local hit,press={},{}
    local function equivalent(a,b)
        if a==b then return true end
        if not a or not b then return false end
        local n=index(a)
        return n~=nil and n==index(b)
    end
    local function clear()
        hit.frame=nil
        slot,itemRef,x,y,w,h,nextBounds,method=nil,nil,nil,nil,nil,nil,nil,nil
    end
    function hud.slotChanged()
        clear()
        probeAt,lastInfo,frameSeen=nil,nil,nil
    end
    local function measure(a,b,key)
        if not a or not finite(a.x) or not finite(a.y) then return end
        local width,height
        if b and finite(b.x) and finite(b.y) then
            if b.x>a.x and b.y>a.y then width,height=b.x-a.x,b.y-a.y
            else width,height=b.x,b.y end
        elseif type(a)=="table" then
            width,height=a.w or a.width,a.h or a.height
        end
        if not finite(width) or not finite(height) or width<25 or height<18
           or width>sh*.14 or height>sh*.115 or width<height*.82 or width>height*2.15
           or a.x<0 or a.y<sh*.5 or a.x+width>sw+1 or a.y+height>sh+1 then return end
        x,y,w,h,method=a.x,a.y,width,height,key
        return true
    end
    local function panelBounds(panel,key)
        if not panel or (panel.IsValid and not panel:IsValid()) or not panel.GetBounds then return end
        if panel.IsVisible and not panel:IsVisible() then hidden=true return end
        local a,b=panel:GetBounds(true)
        if measure(a,b,key) then return true end
        -- Some builds provide local coordinates even with useJsFunc.
        if not panel.GetParent then return end
        local r=panel:GetBounds(false)
        if not r or not finite(r.x) or not finite(r.y) or not finite(r.w) or not finite(r.h) then return end
        local px,py=r.x,r.y
        for depth=1,32 do
            local parent=panel:GetParent()
            if not parent then return measure({x=px,y=py,w=r.w,h=r.h},nil,key) end
            if parent==panel then hidden=true return end
            if (parent.IsValid and not parent:IsValid()) or not parent.GetBounds then return end
            if parent.IsVisible and not parent:IsVisible() then hidden=true return end
            local anchor=parent:GetBounds(false)
            if not anchor or not finite(anchor.x) or not finite(anchor.y) then return end
            px,py=px+anchor.x,py+anchor.y
            panel=parent
        end
    end
    local function fromManager(manager,i)
        local a,b=manager:GetInventorySlotBounds(i,true)
        return measure(a,b,"hud")
    end
    local function fromPanel(manager,i)
        return panelBounds(manager:GetInventorySlotPanel(i),"panel")
    end
    local function fromPanorama(i)
        local id="inventory_slot_"..i
        local p=Panorama.GetPanelByName(id,false)
        if not p then
            local root=Panorama.GetPanelByName("Hud",false)
            if root and root.FindChildTraverse then p=root:FindChildTraverse(id) end
        end
        return panelBounds(p,"panorama")
    end
    local function fromInfo(i)
        local id="inventory_slot_"..i
        local a=Panorama.GetPanelInfo({"Hud",id},false,true)
        if not measure(a,nil,"info") then
            measure(Panorama.GetPanelInfo({id},false,true),nil,"info")
        end
    end
    local function calibrated(i)
        -- Fallback only for a confirmed inventory slot on a normal HUD. The
        -- standard 1080p grid is centred horizontally and anchored below.
        local scale=math.min(sh/1080,sw/1920)
        if scale<.5 then return end
        return measure({x=sw*.5+(181+66*(i%3))*scale,
            y=sh-(137-48*math.floor(i/3))*scale,w=62*scale,h=45*scale},nil,"grid")
    end
    local function locate(i)
        local m=HudOverlayManager
        x,y,w,h,method,hidden=nil,nil,nil,nil,nil,false
        if m then
            pcall(fromManager,m,i)
            if not x then pcall(fromPanel,m,i) end
        end
        if not x and not hidden and Panorama then
            if Panorama.GetPanelByName then pcall(fromPanorama,i) end
            if not x and not hidden and Panorama.GetPanelInfo then pcall(fromInfo,i) end
        end
        if not x and not hidden then calibrated(i) end
    end
    local function selected(hero)
        if not Player or not Players or not Player.GetSelectedUnits or not Players.GetLocal then return true end
        local player=Players.GetLocal()
        if not player then return false end
        local list=Player.GetSelectedUnits(player)
        if not list then return true end
        local u=list[0] or list[1]
        return not u or equivalent(u,hero)
    end
    local function scan(hero,it)
        if it==itemRef and slot and equivalent(NPC.GetItemByIndex(hero,slot),it) then return slot end
        for i=0,5 do if equivalent(NPC.GetItemByIndex(hero,i),it) then return i end end
    end
    local function findSlot(hero,it)
        if NPC.GetItemByIndex then
            local ok,i=pcall(scan,hero,it)
            if ok then return i end
        end
        if XHelpers and XHelpers.XItem and XHelpers.XItem.GetSlotCached then
            local i=XHelpers.XItem:GetSlotCached(it,hero)
            if finite(i) and i>=0 and i<=5 and i%1==0 then return i end
        end
    end
    local function describe(info)
        if state.debug and info~=lastInfo then
            lastInfo=info
            pcall(history.hud,info.."/"..tostring(slot))
            trace("event=BA_BADGE place=%s slot=%s width=%d height=%d",info,tostring(slot),
                math.floor((w or 0)+.5),math.floor((h or 0)+.5))
        end
    end
    local function paintBadge(ready,pause,hero,frame)
        if not font then
            font=Render.LoadFont("Inter",Enum.FontCreate.FONTFLAG_ANTIALIAS,Enum.FontWeight.BOLD)
            if not font or font==0 then font=Render.LoadFont("Segoe UI",Enum.FontCreate.FONTFLAG_ANTIALIAS,700) end
            if not font or font==0 then font=nil return end
            bg,fg,p1,p2=Color(9,8,15,222),Color(255,255,255),Vec2(0,0),Vec2(0,0)
        end
        local nextText=ready and "Abuse On" or pause and "Pause" or "Abuse Off"
        if caption~=nextText or labelArea~=w or labelHeight~=h or not size then
            caption,labelArea,labelHeight=nextText,w,h
            size=math.min(19,math.max(7,math.floor(h*.24+.5)))
            local box=Render.TextSize(font,size,caption)
            if box.x>w-4 and box.x>0 then
                size=size*(w-4)/box.x
                box=Render.TextSize(font,size,caption)
            end
            labelW,labelH=math.ceil(box.x),math.ceil(box.y)
        end
        if labelW>w-2 or labelH>h*.45 then return end
        if ready then
            local a=Menu.Style and Menu.Style("primary")
            if a then fg:Set(math.max(118,a.r),math.max(108,a.g),math.max(120,a.b),255)
            else fg:Set(255,109,187,255) end
        elseif pause then fg:Set(255,205,116,255)
        else fg:Set(225,226,236,255) end
        local left,base=math.floor(x+.5)+1,math.floor(y+h+.5)-1
        p1:Set(left,base-labelH-2)
        p2:Set(math.min(x+w-1,left+labelW+4),base)
        Render.FilledRect(p1,p2,bg,2,Enum.DrawFlags.RoundCornersAll)
        hit.left,hit.top,hit.right,hit.bottom=p1.x,p1.y,p2.x,p2.y
        p1:Set(left+1,base-labelH-1)
        Render.Text(font,size,caption,p1,fg)
        hit.hero,hit.life,hit.frame=hero,state.life,frame
    end
    local function inside()
        if not hit.frame or not controls.badge:Get() or not widgets.badge:Get() or not itemRef
           or state.swallow or not ownsBetterArmlet() or state.life~=hit.life or Menu.Opened()
           or Input.IsInputCaptured() or (Input.IsPopupOpen and Input.IsPopupOpen())
           or (Menu.VisualsIsEnabled and not Menu.VisualsIsEnabled()) then return false end
        local age=GlobalVars.GetFrameCount()-hit.frame
        if age<0 or age>1 then return false end
        local mx,my=Input.GetCursorPos()
        if not finite(mx) or not finite(my) or mx<hit.left or mx>=hit.right or my<hit.top or my>=hit.bottom then return false end
        local hero,sz=Heroes.GetLocal(),Render.ScreenSize()
        local owner=nativeState()
        return (owner=="ok" or owner=="absent") and sz and sz.x==sw and sz.y==sh and equivalent(hero,hit.hero) and readyHero(hero)
            and selected(hero) and itemEnabled(itemRef) and equivalent(readForm(hero),itemRef)
            and findSlot(hero,itemRef)==slot
    end
    function hud.badgeKey(e)
        if e.key~=Enum.ButtonCode.KEY_MOUSE1 then return true end
        if e.event==Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
            if state.badgeDown then return false end
            if not inside() then return true end
            state.badgeDown=true
            press.item,press.slot,press.life,press.enabled=itemRef,slot,state.life,controls.enable:Get()
            press.x,press.y,press.lost=hit.left,hit.bottom,nil
            return false
        end
        if e.event~=Enum.EKeyEvent.EKeyEvent_KEY_UP or not state.badgeDown then return true end
        state.badgeDown=nil
        if press.item==itemRef and press.slot==slot and press.life==state.life
           and press.x==hit.left and press.y==hit.bottom and press.enabled==controls.enable:Get() then
            local ok,over=pcall(inside)
            if ok and over then guard("badge toggle",hud.requestToggle) end
        end
        press.item=nil
        return false
    end
    function hud.drawBadge()
        hit.frame=nil
        if state.badgeDown then
            if Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1,true) then press.lost=nil
            elseif press.lost then state.badgeDown,press.item=nil,nil
            else press.lost=true end
        end
        if not controls.badge:Get() or (Menu.VisualsIsEnabled and not Menu.VisualsIsEnabled()) then return end
        local hero=Heroes.GetLocal()
        if not readyHero(hero) then clear() return end
        local enabled=controls.enable:Get()
        local it=state.itemRef
        if not enabled or not it then it=readForm(hero) end
        if not it or not itemEnabled(it) or not selected(hero) then clear() return end
        local frame=GlobalVars.GetFrameCount()
        if not frameSeen or frame<frameSeen then clear() probeAt=nil end
        frameSeen=frame
        if not enabled and (not probeAt or frame>=probeAt) then
            local ok,link=pcall(nativeState)
            native=ok and link or "unknown"
            probeAt=frame+8
        elseif enabled then
            native=view.block
            probeAt=nil
        end
        if native=="conflict" or native=="legacy" then return end
        local i=findSlot(hero,it)
        if i==nil then clear() describe("no_slot") return end
        local screen=Render.ScreenSize()
        if not screen or not finite(screen.x) or not finite(screen.y) then return end
        if slot~=i or itemRef~=it or sw~=screen.x or sh~=screen.y or not nextBounds or frame>=nextBounds then
            slot,itemRef,sw,sh=i,it,screen.x,screen.y
            locate(i)
            nextBounds=frame+(x and 12 or 6)
            describe(method or "no_bounds")
        end
        if not x then return end
        local ready=enabled and view.visible and view.drive==true and view.status=="ok" and not state.stopAfter
        local pause=enabled and view.status~="preview" and view.status~="invalid" and view.status~="missing"
        paintBadge(ready,pause,hero,frame)
    end
end
drive.guard=(function()
-- Readiness only. The caller owns identity, active slot, input, and order lifetime.
local guard = {}
local active = {
    item_armlet = "modifier_item_armlet_unholy_strength",
    item_berserkers_sabatons = "modifier_item_berserkers_sabatons_active"
}
local heals = {"item_magic_wand", "item_magic_stick", "item_faerie_fire"}
local blocks = {
    "MUTED", "STUNNED", "HEXED", "OUT_OF_GAME", "COMMAND_RESTRICTED",
    "NIGHTMARED", "FROZEN", "FEARED", "TAUNTED"
}
local banish = {
    "modifier_obsidian_destroyer_astral_imprisonment_prison",
    "modifier_shadow_demon_disruption", "modifier_eul_cyclone", "modifier_wind_waker"
}
local function number(n)
    return type(n) == "number" and n == n and math.abs(n) < math.huge
end
local function read(fn, ...)
    if not fn then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return value end
    return nil
end
local function has(hero, name)
    local flag = Enum.ModifierState and Enum.ModifierState["MODIFIER_STATE_" .. name]
    if flag ~= nil then return read(NPC.HasState, hero, flag) end
end
local function modifier(hero, name)
    local present = read(NPC.HasModifier, hero, name)
    if type(present) == "boolean" then return present end
    return read(NPC.GetModifier, hero, name) ~= nil
end
local function channel(hero)
    if modifier(hero, "modifier_teleporting") then return "teleport" end
    if read(NPC.IsChannellingAbility, hero) then return "channel" end
    -- Some builds omit item channels from IsChannellingAbility.
    if not Ability.IsChannelling then return end
    local ability = read(NPC.GetChannellingAbility, hero)
    if ability and read(Ability.IsChannelling, ability) then return "channel" end
    if NPC.GetItemByIndex then
        for i = 0, 6 do
            local item = read(NPC.GetItemByIndex, hero, i)
            if item and read(Ability.IsChannelling, item) then return "channel" end
        end
    end
    local tp = read(NPC.GetItem, hero, "item_tpscroll", false)
    if tp and read(Ability.IsChannelling, tp) then return "teleport" end
end
local function behavior(item)
    local bits = read(Ability.GetBehavior, item)
    if number(bits) and bits >= 0 and bits % 1 == 0 then return bits end
    return 0
end
-- Enum.AbilityBehavior fallbacks for clients with only part of the enum exposed.
local function bit(bits, name, fallback)
    local enum = Enum.AbilityBehavior
    local flag = enum and enum["DOTA_ABILITY_BEHAVIOR_" .. name]
    if not number(flag) or flag <= 0 then flag = fallback end
    return math.floor(bits / flag) % 2 == 1
end
local function gate(hero, item, kind)
    if not hero or not item then return "missing" end
    -- Silence, roots and disarms are not an item mute.
    for i = 1, #blocks do
        local key = blocks[i]
        if has(hero, key) then return string.lower(key) end
    end
    if read(NPC.IsStunned, hero) then return "stunned" end
    for i = 1, #banish do
        if modifier(hero, banish[i]) then return "banished" end
    end
    if kind ~= "on" then
        if has(hero, "INVULNERABLE") then return "invulnerable" end
        if modifier(hero, "modifier_ice_blast") or modifier(hero, "modifier_ancient_apparition_ice_blast") then
            return "ice_blast"
        end
    end
    local busy = channel(hero)
    -- Only finish an already observed OFF with a channel-compatible toggle.
    if busy and (kind ~= "on" or not bit(behavior(item), "IGNORE_CHANNEL", 4194304)) then return busy end
end
local function readiness(hero, item, requireSlot,strict)
    local enabled = read(Item.IsItemEnabled, item)
    if enabled == false or (requireSlot and enabled ~= true) then return "slot_delay" end
    if read(Ability.IsActivated, item) == false then return "inactive" end
    local cd = read(Ability.GetCooldown, item)
    if (number(cd) and cd > 0) or read(Ability.IsInIndefinateCooldown, item) == true then return "cooldown" end
    local ready = read(Ability.IsReady, item)
    if ready == false then return "not_ready" end
    local mana = read(NPC.GetMana, hero)
    local cost = read(Ability.GetManaCost, item)
    if number(cost) and cost > 0 and (not number(mana) or mana < cost) then return "mana" end
    local castable = read(Ability.IsCastable, item, number(mana) and mana or 0)
    if castable == false then return "uncastable" end
    -- Enum.AbilityCastResult.READY is -1. Positive error codes are truthy too.
    local result = read(Ability.CanBeExecuted, item)
    if result ~= nil and result ~= -1 then return "execute_denied" end
    if strict and (enabled~=true or cd~=0 or ready~=true or result~=-1 or castable~=true) then
        return "wait_ready"
    end
    if result ~= -1 and ready ~= true and castable ~= true and cd ~= 0 then return "readiness_unknown" end
end
local function property(hero, key)
    local field = Enum.ModifierFunction and Enum.ModifierFunction["MODIFIER_PROPERTY_" .. key]
    if field ~= nil then return read(NPC.GetModifierProperty, hero, field) end
    return nil
end
function guard.pulseAllowed(hero)
    return hero~=nil and property(hero,"DISABLE_HEALING")==0
end
local function healBudget(hero)
    local hp, cap = read(Entity.GetHealth, hero), read(Entity.GetMaxHealth, hero)
    if not number(hp) or not number(cap) or hp <= 0 or hp >= cap then return end
    if property(hero, "DISABLE_HEALING") ~= 0 then return end
    local target = property(hero, "HEAL_AMPLIFY_PERCENTAGE_TARGET")
    local source = property(hero, "HEAL_AMPLIFY_PERCENTAGE_SOURCE")
    if not number(target) or not number(source) then return end
    -- Ignore positive amplification in the estimate. Never credit this to observed HP.
    local scale = 1 + (math.min(0, target) + math.min(0, source)) / 100
    if scale > 0 then return cap - hp, scale end
end
local function healValue(hero, item, name, scale)
    if readiness(hero, item, true) then return end
    local flags = behavior(item)
    if not bit(flags, "NO_TARGET", 4) or not bit(flags, "IMMEDIATE", 2048)
        or bit(flags, "CHANNELLED", 128) or bit(flags, "UNIT_TARGET", 8)
        or bit(flags, "POINT", 16) or bit(flags, "TOGGLE", 512) then return end
    local point = read(Ability.GetCastPoint, item)
    if point ~= nil and point ~= 0 then return end
    local charges = read(Item.GetCurrentCharges, item)
    if not number(charges) or charges < 1 or charges % 1 ~= 0 then return end
    local key = "hp_restore"
    if name == "item_faerie_fire" then
        charges = 1
    elseif name == "item_magic_wand" or name == "item_magic_stick" then
        key = "restore_per_charge"
        local cap = read(Ability.GetLevelSpecialValueFor, item, "max_charges", -1)
        if not number(cap) or cap < charges then return end
    else return end
    local base = read(Ability.GetLevelSpecialValueFor, item, key, -1)
    if not number(base) or base <= 0 then return end
    local value = base * charges * scale
    if number(value) and value >= 1 then return math.floor(value) end
end
function guard.can(hero, item, kind,strict)
    if kind ~= "start" and kind ~= "off" and kind ~= "on" and kind ~= "heal" then
        return false, "bad_kind"
    end
    local name = item and read(Ability.GetName, item)
    if kind ~= "heal" and not active[name] then return false, "wrong_item" end
    local reason = gate(hero, item, kind)
    if reason then return false, reason end
    if kind == "heal" then
        local _, scale = healBudget(hero)
        if not scale or not name or read(NPC.GetItem, hero, name, true) ~= item
            or not healValue(hero, item, name, scale) then return false, "heal_unavailable" end
    else
        reason = readiness(hero, item, false,strict)
        if reason then return false, reason end
    end
    return true, "ready"
end
function guard.heal(hero, now)
    if not hero or not number(now) then return nil end
    local missing, scale = healBudget(hero)
    if not missing then return nil end
    local checked, best, raw
    for i = 1, #heals do
        local name = heals[i]
        local item = read(NPC.GetItem, hero, name, true)
        if item and read(Ability.GetName, item) == name then
            if not checked and gate(hero, item, "heal") then return nil end
            checked = true
            local value = healValue(hero, item, name, scale)
            if value then
                local amount = math.min(value, missing)
                if not best or amount > best.amount or (amount == best.amount and value < raw) then
                    best, raw = {item = item, name = name, amount = amount}, value
                end
            end
        end
    end
    return best
end
function guard.isEffect(item,mod)
    if not item or not mod then return false end
    local key=active[read(Ability.GetName,item)]
    if not key or read(Modifier.GetName,mod)~=key then return false end
    local source=read(Modifier.GetAbility,mod)
    return not source or source==item
end
function guard.effectStamp(hero,item)
    if not Modifier then return nil end
    local name=active[read(Ability.GetName,item)]
    local mod=name and read(NPC.GetModifier,hero,name)
    if not mod or read(Modifier.GetAbility,mod)~=item or read(NPC.HasModifier,hero,name)==false then return nil end
    local t=read(Modifier.GetCreationTime,mod)
    if number(t) then return t end
end
function guard.effect(hero, item)
    local key = item and active[read(Ability.GetName, item)]
    if not key or not hero then return nil end
    local mod = read(NPC.GetModifier, hero, key)
    local present = read(NPC.HasModifier, hero, key)
    if mod then
        local source = Modifier and read(Modifier.GetAbility, mod)
        if present == false or (source and source ~= item) then return nil end
        return true
    end
    if type(present) == "boolean" then return present end
    return nil
end
return guard
end)()
drive.solver=(function()
-- One decision, one immutable observation. No commands, timers or game handles.
-- Times are seconds relative to the observation. HP costs and damage are net.
local min, max, floor, ceil = math.min, math.max, math.floor, math.ceil
local infinity, eps = math.huge, 1e-6
local function finite(n)
    return type(n) == "number" and n > -infinity and n < infinity
end
local function positive(n, fallback)
    if not finite(n) then return fallback or 0 end
    return max(0, n)
end
local function result(action, reason, hp)
    return {action=action, reason=reason, delay=0, floor=hp, hold=hp, useHeal=false}
end

-- Six observed cumulative steps. Use the smaller prefix on Armlet when the
-- position of its larger step is unknown. Never infer a partial ramp from HP.
local ramp = {
    [500]={80,160,240,320,400,500},
    [600]={100,200,300,400,500,600}
}
local function earlier(a,b)
    if a.at~=b.at then return a.at<b.at end
    return (a.scale and a.scale.lost or 0)<(b.scale and b.scale.lost or 0)
end
-- The input amount already includes any bonus at the time of the scan.
-- Compare with a fresh total, never stack a second copy on a provider value.
local function damageAt(amount,q,hp,cap,reprice)
    if not q or cap<=0 then return amount end
    local v=q.fixed+q.lost*max(0,1-hp/cap)+q.perMax*cap+q.perHP*hp
    if not finite(v) or v<0 then return amount end
    -- Only a fully explained, live formula may reduce a nominal impact.
    -- The slow path and opaque provider totals retain their initial floor.
    if reprice and q.live then return v end
    if v<=amount+eps then return amount end
    return v
end
local function timeline(x, span)
    local events = x.events or {}
    if type(events) ~= "table" or #events > 64 then return nil end
    local known, early, likely = {}, {}, nil
    local invalid, uncertain, possible, scaled = false, false, false, false
    for i=1,#events do
        local e=events[i]
        if type(e) ~= "table" or not finite(e.damage) or e.damage < 0 then
            invalid=true
        elseif e.damage > 0 then
            if not finite(e.eta) then
                invalid=true
            else
                local spread=positive(e.spread)
                local at=max(0,e.eta-spread)
                if e.eta+spread >= -eps and at <= span then
                    local confirmed=e.confirmed==true
                    if e.scale then scaled=true end
                    if e.eta<=span then
                        local row={at=max(0,e.eta),damage=e.damage,kind=e.kind,scale=e.scale}
                        if not confirmed and not likely then
                            likely={}
                            for j=1,#known do likely[j]=known[j] end
                        end
                        if confirmed then known[#known+1]=row end
                        if likely then likely[#likely+1]=row end
                    end
                    early[#early+1]={at=at,latest=e.eta+spread,damage=e.damage,kind=e.kind,
                        confirmed=confirmed,scale=e.scale}
                    uncertain=uncertain or spread>0
                    possible=possible or not confirmed
                end
            end
        end
    end
    table.sort(known,earlier)
    table.sort(early,earlier)
    if likely then table.sort(likely,earlier) end
    return known,early,invalid,possible,uncertain,scaled,likely
end

local function timing(x,dt,frame,wide,sequential,invalid)
    -- OFF can land early while its acknowledgement and the next order lag.
    -- For the wide case, move the two edges apart instead of shifting them
    -- together, which would miss hits inside the newly exposed interval.
    local link=positive(x.ping)*.5
    local jitter=positive(x.jitter)
    local cadence=max(dt,frame)
    local cd=positive(x.cd,.036)
    local gap=ceil((max(dt,cd,positive(x.returnDelay))-eps)/cadence)*cadence
    local dispatch=link+(wide and cadence+jitter or dt*.5)
    local off=wide and max(0,link-jitter) or dispatch
    local observed=dispatch+link+(wide and cadence or 0)
    local on=(x.active and max(observed,gap) or 0)+dispatch
    -- A pair has one outbound trip. The item lock still consumes server
    -- ticks and the wide timeline allows another dispatch interval.
    local serverGap
    if x.active and x.pair and not sequential then
        serverGap=ceil((max(dt,cd,positive(x.returnDelay))-eps)/dt)*dt
        on=dispatch+serverGap+(wide and cadence or 0)
    end
    local heal=max(dispatch,positive(x.healDelay))+(wide and jitter or 0)
    local after=max(heal,observed+positive(x.healAfterOff)+dispatch)
    -- The controller spends no charge on a cold ON until it is visible.
    local startHeal=max(heal,observed+dispatch)
    local measured,upper=x.measured,x.upper
    if sequential then measured,upper=x.singleMeasured,x.singleUpper end
    local observedFirst=max(positive(measured),wide and positive(upper) or 0)
    local first=max(on+.1,observedFirst)
    local uncalibrated=first
    -- Only a validated paired reset can shorten the prediction. Keep the
    -- rounded item lock, travel, first HP pulse and the slow path's margin.
    -- The dispatch and the actual OFF boundary are never advanced here.
    if serverGap and x.pairTimed and not x.partial and not invalid and
       finite(measured) and measured>.1 and finite(upper) and upper>=measured and
       cadence<=dt*1.5 and jitter<=dt*1.5 then
        local earliest=max(off+max(cd,positive(x.returnDelay)),link+serverGap+(wide and max(cadence,jitter) or 0))+.1
        first=max(earliest,on+.1-dt,observedFirst)
        on=min(on,first-.1)
    end
    return {off=off,on=on,first=first,heal=heal,startHeal=startHeal,after=after,wide=wide,
        fallback=first<uncalibrated-eps and uncalibrated or nil}
end

-- The floor is HP after actual incoming damage, excluding the deliberate
-- one-HP dip in empty space. Ties are hostile: removal, damage, then gains.
local function run(m, rows, clock, onlyKnown, action, delay, heal, noShield)
    local reset = action=="reset"
    local off = reset and delay+clock.off or infinity
    local on = action~="hold" and delay+clock.on or infinity
    local dose = heal and delay+(reset and clock.after or (action=="start" and clock.startHeal or clock.heal)) or infinity
    local hp,cap,active,t=m.hp,m.cap,m.active,0
    local phys,magic,all=m.phys,m.magic,m.all
    local shielded=not noShield and phys+magic+all>0
    local low,spent=infinity,0
    local stage,previous=1,0
    local pulse=action~="hold" and delay+clock.first or infinity
    -- Up to three observed net pulses. Keep the stress path independent
    -- of them. A reset loses any pulse before the first returned HP stage.
    local regenAt=not clock.wide and m.pulseAt or infinity
    local credits=3
    local change=min(off,on,dose,regenAt)
    local passive=m.regen>0 or m.loss>0
    local function advance(to)
        local net=active and m.regen-m.loss or (reset and 0 or m.regen)
        hp=min(cap,max(1,hp+net*max(0,to-t)))
        t=to
    end
    local function before(at)
        while true do
            local nextAt=change
            if nextAt>at+eps or (nextAt>=at-eps and nextAt~=off) then break end
            advance(nextAt)
            if nextAt==off then
                hp,cap=max(1,hp-m.bonus),cap-m.bonus
                active,off=false,infinity
                -- Restart no earlier than the first HP step. Never accumulate
                -- a backlog while the item is disabled or still returning.
                regenAt=max(regenAt,pulse+.001)
            elseif nextAt==on then
                active,on=true,infinity
            elseif nextAt==dose then
                hp,dose=min(cap,hp+m.heal),infinity
            elseif nextAt==regenAt then
                if active then hp=min(cap,hp+m.pulseAmount) end
                credits=credits-1
                regenAt=credits>0 and regenAt+.1 or infinity
            else
                local value=m.ramp[stage]
                local gain=value-previous
                cap,hp=cap+gain,hp+gain
                previous,stage=value,stage+1
                pulse=stage<=6 and pulse+.1 or infinity
            end
            change=min(off,on,dose,pulse,regenAt)
        end
        advance(at)
    end
    -- If a time interval straddles OFF, its dangerous placement is just
    -- after removal. Keep definite pre-OFF hits in the old HP pool.
    local edge=off
    local split=reset and clock.wide and m.uncertain
    for pass=1,(split and 2 or 1) do
        for i=1,#rows do
            local e=rows[i]
            if (not onlyKnown or e.confirmed) and
               (not split or ((e.latest<edge-eps)==(pass==1))) then
                local at=pass==2 and max(edge,e.at) or e.at
                if at>m.span then break end
                if change<=at+eps then before(at) elseif passive then advance(at) end
                local d=e.scale and damageAt(e.damage,e.scale,hp,cap,m.reprice and not clock.wide) or e.damage
                if shielded then
                    if e.kind=="phys" then
                        local v=min(d,phys)
                        d,phys=d-v,phys-v
                    elseif e.kind=="magic" then
                        local v=min(d,magic)
                        d,magic=d-v,magic-v
                    end
                    if e.kind=="phys" or e.kind=="magic" or e.kind=="pure" then
                        local v=min(d,all)
                        d,all=d-v,all-v
                    end
                    shielded=phys+magic+all>0
                end
                if d>0 then
                    spent=spent+d
                    hp=hp-d
                    if hp<=0 then return 0,0,at,spent end
                    low=min(low,hp)
                end
            end
        end
    end
    before(m.span)
    return min(low,hp),hp,infinity,spent
end

local function inspect(m, action, delay, heal, noShield, screen)
    -- Only screen candidates for which offer() already has a strict veto.
    -- If holding survives both confirmed paths, a reset dying on the
    -- possible path cannot win. Return nil for a known zero floor only.
    local c,finish,possible
    if screen and screen.normal>0 and screen.wide>0 and m.possible then
        c,finish,possible=run(m,m.early,m.wide,false,action,delay,heal,noShield)
        if c<=0 then return end
    end
    local a,final,dead=run(m,m.known,m.normal,false,action,delay,heal,noShield)
    -- An earlier confirmed death is a veto even in a last-chance search.
    if screen and dead<screen.death-eps then return end
    local b,last,late,spent=run(m,m.early,m.wide,true,action,delay,heal,noShield)
    if screen and (late<screen.lateDeath-eps or a<=0 and b<=0) then return end
    if not m.possible then c,finish,possible=b,last,late
    elseif not c then c,finish,possible=run(m,m.early,m.wide,false,action,delay,heal,noShield) end
    -- Same events as the potential slow path at their nominal times. A
    -- pair may make it past hit one yet die before the next HP increment.
    local d,tail,follow=a,final,dead
    if m.likely then d,tail,follow=run(m,m.likely,m.normal,false,action,delay,heal,noShield) end
    return {action=action, delay=delay, useHeal=heal, normal=a, wide=b, floor=min(a,b,c,d),
        likely=d, worst=c, followDeath=follow, ending=min(final,last,finish,tail),
        death=dead, lateDeath=late, possibleDeath=possible,
        spent=spent}
end

-- With fixed post-resistance impacts, earlier expiry cannot improve HP.
-- Endpoint tests bracket a barrier vanishing between any two impacts.
-- Only confirmed contacts may justify acting on this extra exposure.
local function unshielded(m,p)
    if p.normal<=0 or p.wide<=0 then return 0 end
    local fast=run(m,m.known,m.normal,false,p.action,p.delay,p.useHeal,true)
    if fast<=0 then return 0 end
    local slow=run(m,m.early,m.wide,true,p.action,p.delay,p.useHeal,true)
    return min(fast,slow)
end

-- A cold ON removes no strength. Let a confirmed burst raise only its
-- threshold. Measure the loss on the hold path, after barriers and regen.
-- A possible contact or a threshold held over from an older burst cannot
-- pay for an early start. A nil reserve means custom bounds or active item.
local function activationThreshold(m,x,hold,partial)
    if m.active or partial or not finite(x.startReserve) or x.startReserve<0
        or not finite(x.thresholdStep) or x.thresholdStep<1 or #m.known==0
        or hold.spent<=0 then return x.threshold end
    local loss=min(hold.spent,max(0,m.hp-hold.normal))
    if loss<=0 then return x.threshold end
    local step=x.thresholdStep
    local trigger=ceil((loss+x.startReserve)/step)*step
    return max(x.threshold,min(floor(m.cap/step)*step,trigger)),loss
end

local function choose(x)
    if type(x)~="table" or not finite(x.hp) or x.hp<=0 or not finite(x.cap)
       or x.hp>x.cap or type(x.active)~="boolean" or not ramp[x.size]
       or not finite(x.threshold) then
        return result("hold","invalid",0)
    end
    local dt=max(.005,positive(x.tick,1/30))
    local frame=max(.001,positive(x.frame,dt))
    local span=min(3,max(dt,positive(x.horizon,1)))
    local known,early,invalid,possible,uncertain,scaled,likely=timeline(x,span)
    if not known then return result("hold","coverage",x.hp) end
    local m={hp=x.hp,cap=x.cap,active=x.active,ramp=ramp[x.size],bonus=positive(x.bonus),
        phys=positive(x.shieldP),magic=positive(x.shieldM),all=positive(x.shieldA),
        loss=positive(x.loss),regen=positive(x.regen),heal=positive(x.heal),
        known=known,early=early,possible=possible,uncertain=uncertain,span=span,likely=likely,
        reprice=scaled and not invalid and not x.partial,
        normal=timing(x,dt,frame,false,false,invalid),wide=timing(x,dt,frame,true,false,invalid)}
    if x.pulseAmount~=nil then
        m.regen=0
        if x.active and not x.partial and not invalid and m.loss==0
           and finite(x.pulseAmount) and x.pulseAmount>0
           and finite(x.pulseAt) and x.pulseAt>=dt-eps and x.pulseAt<=.101+dt then
            m.pulseAmount,m.pulseAt=x.pulseAmount,x.pulseAt+.001
        end
    end
    local hold=inspect(m,"hold",0,false)
    local out=result("hold","quiet",hold.floor)
    if x.audit then out.waitPath=hold end
    out.holdFinal=hold.ending
    out.partial=invalid or x.partial==true
    local missing=invalid or (out.partial and not x.startWithPhases)
    out.trigger,out.startLoss=activationThreshold(m,x,hold,missing)
    out.first=m.normal.first
    out.slowFirst=m.wide.first
    out.clockN,out.calibrated=x.clockN or 0,(m.normal.fallback or m.wide.fallback)~=nil
    out.pulseAmount,out.pulseAt=m.pulseAmount,m.pulseAmount and x.pulseAt
    local danger=hold.normal<=0 or hold.wide<=0
    local shield=m.phys+m.magic+m.all>0 and #known>0
    if shield then out.holdNoShield=unshielded(m,hold) end
    local expiry=shield and not danger and out.holdNoShield<=0
    local pressure=x.pressured==true
    local low=x.hp<=out.trigger
    local actual=hold.spent>0
    -- A confirmed incoming projectile can set pressured even when the
    -- current pools absorb it all and expiry would not threaten survival.
    if not danger and not expiry and not actual and
       (not pressure or (#known>0 and not possible)) then return out end
    if not danger and not expiry and not low and (x.active or not actual or hold.normal>out.trigger) then
        out.reason="above"
        return out
    end
    local action=x.active and "reset" or "start"
    local canSwitch=not x.active or (m.bonus==x.size and m.cap>m.bonus)
    -- Missing impact times are not evidence of an empty OFF window.
    if x.active and (invalid or m.wide.on>span+eps or
        max(positive(x.cd),positive(x.returnDelay))>max(.80,positive(x.ping)+.60)) then canSwitch=false end
    if not danger and not expiry and x.active and x.hp>=m.bonus and not actual then canSwitch=false end
    if not canSwitch then out.reason=invalid and "untimed" or "recovering" end
    if #early==0 then
        if canSwitch and low and pressure then
            out.action,out.reason=action,"pressure"
        end
        return out
    end

    -- Maximise the weakest post-impact reserve. Prefer an earlier equally
    -- useful attempt. Never trade a surviving case for an earlier death.
    -- If holding survives the slow path, an earlier learned estimate alone
    -- must never justify a lethal reset. Replay that path at the old bound
    -- without relying on natural pulses, including when a barrier may expire.
    local fallback
    if hold.wide>0 and m.wide.fallback then
        local first=m.wide.fallback
        fallback={off=m.wide.off,on=first-.1,first=first,wide=true}
    end
    local best,bestScore=nil,-infinity
    local bareHold
    local function veto(p,what)
        if x.audit then p.veto=what end
    end
    local function offer(p)
        if p.action=="reset" and p.delay+m.wide.on>span+eps then return end
        if p.death<hold.death-eps or p.lateDeath<hold.lateDeath-eps then return veto(p,"earlier_death") end
        if p.normal<=0 and p.wide<=0 then return veto(p,"no_gain_time") end
        -- An unsynchronised tick can overlap every OFF. Keep its veto while
        -- either confirmed hold survives. If both die, allow a last chance
        -- that saves at least one and shortens neither confirmed timeline.
        if hold.normal>0 or hold.wide>0 then
            if p.followDeath<hold.followDeath-eps then return veto(p,"follow_hit") end
            if p.possibleDeath<hold.possibleDeath-eps then return veto(p,"early_hit") end
        end
        -- With no timed confirmation, a broad possible tick can already
        -- kill at zero in both traces. A cold start removes no strength.
        -- Never extend this exception to OFF, healing or a known impact.
        if not danger and p.floor<=0 and not (p.action=="start" and low
            and pressure and #known==0 and not p.useHeal) then return veto(p,"risk") end
        if danger and p.action=="reset" and p.normal<=hold.normal+eps and p.wide<=hold.wide+eps
           and p.likely<=hold.likely+eps and p.worst<=hold.worst+eps then
            -- When the slow path dies either way, a bigger final HP pool
            -- after the dangerous contacts is not itself a reason to go OFF.
            return veto(p,"no_improvement")
        end
        if danger and p.action=="reset" and m.likely and hold.normal>0 and hold.wide==0
           and p.wide==0 and p.likely==0 and hold.likely==0 and p.worst==0
           and p.followDeath<=hold.followDeath+eps and p.possibleDeath<=hold.possibleDeath+eps then
            -- A smaller percentage hit alone can look profitable. If neither
            -- path with the next contact buys time, keep the current effect.
            return veto(p,"same_follow_loss")
        end
        if not danger and not expiry and p.action=="reset" then
            if p.ending<=hold.ending+1 and p.floor<=hold.floor then return veto(p,"no_improvement") end
            if out.partial and p.floor<hold.floor then return veto(p,"partial") end
        end
        if shield then
            if x.outlook and danger and p.floor>0 then
                -- A barrier that expires before OFF can expose a minor hit.
                -- Still allow a shield to save the final, otherwise lethal tick
                -- if losing the shield cannot move death forward.
                bareHold=bareHold or inspect(m,"hold",0,false,true)
                local bare=inspect(m,p.action,p.delay,p.useHeal,true)
                if bare.death<bareHold.death-eps or bare.lateDeath<bareHold.lateDeath-eps
                    or bare.followDeath<bareHold.followDeath-eps
                    or bare.possibleDeath<bareHold.possibleDeath-eps then
                    return veto(p,"barrier_gap")
                end
                p.noShield=min(bare.normal,bare.wide)
            else
                p.noShield=unshielded(m,p)
            end
            if not danger and p.noShield<=0 then return veto(p,"barrier") end
        end
        if fallback and p.action=="reset" and not p.useHeal then
            local safe=run(m,m.early,fallback,false,p.action,p.delay,false,shield and not danger)
            if safe<=0 then return veto(p,"uncalibrated") end
        end
        local reserve=expiry and min(p.floor,p.noShield) or p.floor
        local score=(p.floor>0 and 1e6 or 0)+(min(p.normal,p.wide)>0 and 1e5 or 0)
            +(danger and shield and p.noShield>0 and 1e4 or 0)
            +(m.likely and p.likely>0 and 1000 or 0)
            +min(300,reserve)+.15*min(x.size,p.ending)-p.delay*60
        if danger and p.floor<=0 then
            -- A zero minimum can hide a one-tick wait that saves a second
            -- impact. Rank the surviving profiles before breaking ties by time.
            score=score+.1*min(x.size,p.normal)+.1*min(x.size,p.likely)
        end
        if x.outlook and p.action=="reset" and not p.useHeal and p.floor>0 then
            out.lastSafe=p.delay
        end
        if score>bestScore then best,bestScore=p,score end
    end
    local stride=max(dt,frame)
    local count=x.active and min(12,floor(min(span,.50)/stride)) or 0
    -- If every OFF still falls to 1 HP and net growth is nonnegative,
    -- waiting before the very first impact only shifts all gains later.
    -- Retain the one- and two-tick checks and all post-impact candidates.
    local first=max(m.normal.off,m.wide.off)
    local dominated=not x.outlook and not scaled and not m.pulseAmount and m.regen>=m.loss and x.hp+m.regen*(count*stride+first)<=m.bonus+1
    if canSwitch then
        for i=0,count do
            if i<=2 or not dominated or i*stride+first>=early[1].at-eps then
                local screen=x.active and (not x.audit or i>1) and hold
                local p=inspect(m,action,i*stride,false,false,screen)
                if i==0 then out.now=p and p.floor or 0 end
                if x.audit then
                    if i==0 then out.instant=p elseif i==1 then out.nextTick=p end
                end
                if p then offer(p) end
            end
        end
    end
    -- A consumable must change a lethal outcome. Never spend one to raise
    -- the score of an already surviving path or on speculative damage alone.
    if danger and m.heal>0 and (not best or min(best.normal,best.wide)<=0) then
        -- A heal between OFF and ON cannot share a paired dispatch. All
        -- non-healing options have already been evaluated with their clock.
        if x.pair and x.active then
            m.normal=timing(x,dt,frame,false,true)
            m.wide=timing(x,dt,frame,true,true)
        end
        local function rescue(p)
            if p.normal>0 and p.wide>0 and p.floor>0 then offer(p) end
        end
        rescue(inspect(m,"hold",0,true))
        if not best or best.floor<=0 then
            if canSwitch then
                for i=0,count do rescue(inspect(m,action,i*stride,true)) end
            end
        end
    end
    if not best then
        if canSwitch then out.reason=danger and "no_window" or (expiry and "barrier" or "wait_hit") end
        return out
    end
    out.floor,out.ending=expiry and min(best.floor,best.noShield) or best.floor,best.ending
    if best.useHeal then
        out.first,out.slowFirst=m.normal.first,m.wide.first
        if x.pair then out.calibrated,out.clockN=false,0 end
    end
    out.noShield=best.noShield
    out.delay=best.delay
    out.planned=best.action
    if x.audit then out.selected=best end
    if best.delay>0 then
        out.reason="defer"
    else
        out.action,out.useHeal=best.action,best.useHeal
        out.reason=best.useHeal and "rescue" or (expiry and "barrier_expiry")
            or (best.floor<=0 and "last_chance") or (danger and "lethal" or "pressure")
    end
    return out
end
return {choose=choose,damageAt=damageAt}
end)()
-- The first max-HP step is a separate observation from the ON and OFF flags.
-- Pool first-step observations by item, life, path and comparable conditions.
do
    local D=drive
    local abs,max=math.abs,math.max
    local function ms(x) return x and math.floor(1000*x+.5) or -1 end
    local function add(a,v)
        local pos=(a.pos or 0)%16+1
        a[pos],a.pos=v,pos
        local sorted=a.sorted or {}
        a.sorted=sorted
        for i=1,#a do sorted[i]=a[i] end
        table.sort(sorted)
        a.mid=sorted[math.ceil(#a*.5)]
        a.high=sorted[math.ceil(#a*.9)]
        a.peak=sorted[#a]
    end
    function D.forgetTiming(keepDeath)
        D.times,D.warm=nil,nil
        if not keepDeath then D.carry=nil end
        if D.pending then D.pending.unfit=true end
    end
    function D.forgetPair()
        if D.warm and D.warm.band=="pair" then D.warm=nil end
        local st=D.times
        if st then
            st.pair=nil
            if not st.reset and not st.start then D.times=nil end
        end
    end
    local function compatible(s,dt,ping,level)
        return s and s.level==level and abs(s.tick-dt)<.00001
            and abs(s.ping-ping)<=max(.025,dt)
    end
    local function fresh(row,now,cd)
        return row and (not row.at or (now>=row.at and now-row.at<=12))
            and (not row.cd or not cd or abs(row.cd-cd)<=.00001)
    end
    local function pairedProof(p,s,now)
        if not p.pairAttempt or not p.seenDrop or p.onOrder~=p.offOrder
           or p.offOrder~=p.begin or p.tries~=1 or p.heal or not p.seenOn
           or s.item~=p.item or s.provedAt~=now or s.provedBase~=p.base
           or not s.provedFirst or not s.provedStart or abs(p.first-s.provedFirst)>.001
           or s.provedStart<p.offOrder or s.provedStart>=p.first
           or abs(now-p.first-.5)>p.tick+.003
           or not state.freshLock or state.invalidWindow or not finite(state.toggle)
           or abs(p.cd-state.toggle)>.00001 then return false end
        if p.seenOff then
            return p.proof=="visible" and s.provedKind=="visible"
                and p.seenOff>=p.offOrder and p.seenOff<=p.seenOn
        end
        -- A missing OFF can only train the command-to-gain interval after
        -- the exact cap drop, the first step, and an uninterrupted full ramp.
        if s.provedKind~="inferred" or s.provedSteps<5 or
           abs(p.first-s.provedStart-.1)>p.tick+.003 then return false end
        if p.proof=="ramp" then
            if s.provedSteps<6 or p.beforeStamp then return false end
        elseif p.proof~="modifier" or not p.freshStamp or not p.beforeStamp
            or p.freshStamp<=p.beforeStamp or p.freshStamp<p.offOrder-.00001 then
            return false
        end
        return true
    end
    function D.sample(p,s,now)
        local duration=p.first-p.begin
        D.completed={id=p.id,t=now,action=p.action,first=duration,span=now-p.begin}
        if p.unfit or p.uncertain or p.tries~=1 then p.reject=p.reject or "interrupted" return end
        if not s.trainingOK or not p.seenOn or p.level~=s.level or p.first<p.seenOn
           or duration<=.1 or duration>.75 then p.reject="steps" return end
        if p.paired then
            if not pairedProof(p,s,now) then p.reject="proof" return end
        elseif p.action=="reset" and (not p.seenOff or not p.seenDrop or p.seenOff<p.offOrder) then return end
        if p.proof~="ramp" and abs(p.first-p.seenOn-.1)>2*p.tick+.002 then p.reject="on_gap" return end
        local nowPing=state.lastPing
        if not finite(nowPing) or abs(nowPing-p.ping)>max(.025,p.tick) then p.reject="latency" return end
        local store=D.times
        if not compatible(store,p.tick,p.ping,p.level) then
            store={level=p.level,tick=p.tick,ping=p.ping}
            D.times=store
        end
        local band=p.paired and "pair" or p.action
        local row=store[band]
        if not fresh(row,now,p.cd) then
            row={off={},on={},first={},gain={}}
            store[band]=row
        end
        row.at,row.cd=now,p.cd
        if p.seenOff then add(row.off,p.seenOff-p.offOrder) end
        if p.proof~="ramp" then add(row.on,p.seenOn-p.onOrder) end
        add(row.gain,p.first-p.onOrder)
        add(row.first,duration)
        p.trained=true
        trace("event=BA_TIMING id=%d life=%d epoch=%d kind=%s n=%d off_ack_ms=%d on_ack_ms=%d on_gain_ms=%d first_ms=%d p90_ms=%d proof=%s",
            p.id,p.life,p.epoch,band,#row.first,ms(row.off.mid),ms(row.on.mid),ms(row.gain.mid),ms(row.first.mid),ms(row.first.high),p.proof or "visible")
    end
    -- Only a real death can pass a timing summary to the next life. Never
    -- retain item commands, targets, event queues, HP estimates or a ramp.
    function D.deathClock(hero,now)
        local st,s=D.times,state.cycle
        if not st or not s or D.pending or D.holdOff or view.drive~=true
           or s.badFrame or s.ramp or s.profileUnknown or not s.on or not state.freshLock
           or D.hero~=hero or s.item~=state.itemRef or not state.heroId or not state.formId
           or not finite(s.level) or not finite(st.tick) or not finite(state.lastPing)
           or not compatible(st,st.tick,state.lastPing,s.level)
           or not D.lastAt or now<D.lastAt or now-D.lastAt>max(.15,3*st.tick) then return end
        local band=controls.pair:Get() and "pair" or "reset"
        local r=st[band]
        if not fresh(r,now,state.toggle) or not r.at or not r.cd or r.cd<=0 then return end
        local a=r.first
        if #a<5 or not a.peak or a.peak-a.sorted[1]>st.tick+.002
           or abs(st.ping-state.lastPing)>st.tick*.5 then return end
        return {life=state.life+1,unit=state.heroId,hero=hero,item=state.itemRef,id=state.formId,
            form=state.form,purchase=state.purchase,level=s.level,base=s.cap-s.profile[6],
            died=now,band=band,ping=st.ping,tick=st.tick,cd=r.cd,peak=a.peak,count=#a}
    end
    function D.resumeClock(hero,now,dt)
        local h=D.carry
        D.carry,D.warm=nil,nil
        if not h or state.life~=h.life or h.hero~=hero or state.heroId~=h.unit
           or h.item~=state.itemRef or h.id~=state.formId or h.form~=state.form
           or not state.sameStamp(h.purchase,state.purchase)
           or now<h.died or now-h.died>120 or abs(dt-h.tick)>.00001 then return end
        h.item,h.hero,h.since=nil,nil,now
        D.warm=h
    end
    -- Borrow a conservative bound for a short bootstrap, never a fast median.
    -- The ordinary live count stays independent. A second death cannot chain
    -- this estimate into another life without five new proof-backed samples.
    local function bootstrap(x,s,st,now)
        local h=D.warm
        if not h then return end
        local band=controls.pair:Get() and "pair" or "reset"
        local r=st and st[band]
        if not s or s.badFrame or s.profileUnknown or s.level~=h.level or (x.partial and not x.waitForPhase)
           or state.life~=h.life or h.band~=band or not state.freshLock
           or now<h.since or now-h.since>12 or abs(h.cd-x.cd)>.00001
           or abs(h.tick-x.tick)>.00001 or abs(h.ping-x.ping)>x.tick*.5
           or x.frame>x.tick*1.5 or x.jitter>x.tick*1.5
           or (r and (#r.first>=5 or r.first.peak>h.peak+.002 or not fresh(r,now,x.cd))) then
            D.warm=nil
            return
        end
        if s.ramp then return end
        if abs(s.cap-(s.on and s.profile[6] or 0)-h.base)>1 or
           (x.active and ((band=="pair")~=(x.pair==true))) then
            D.warm=nil
            return
        end
        -- A known but unphased periodic effect says nothing about the item
        -- clock. Keep it dormant and keep enforcing its original deadline.
        if x.partial or not x.active or x.bonus~=x.size then return end
        local bound=h.peak+max(0,x.ping-h.ping)
        if x.pair then
            -- A fresh life can use one extra tick even on the same connection.
            local ticks=math.ceil((max(x.cd,x.tick)-.000001)/x.tick)
            bound=max(bound,.1+(ticks+1)*x.tick+x.ping*.5)
            x.pairTimed=true
        end
        x.measured,x.upper=bound,bound+x.tick
        x.seedN,x.seedAge=h.count,now-h.died
    end
    function D.correctClock(x,s)
        x.measured,x.upper,x.pairTimed,x.clockN=nil,nil,nil,0
        x.singleMeasured,x.singleUpper=nil,nil
        x.seedN,x.seedAge=nil,nil
        local st=D.times
        if st and not compatible(st,x.tick,x.ping,s.level) then D.forgetTiming() return end
        local now=view.now
        bootstrap(x,s,st,now)
        if not st or x.partial then return end
        if x.active and x.pair and fresh(st.reset,now,x.cd) and #st.reset.first>=5 then
            x.singleMeasured,x.singleUpper=st.reset.first.mid,st.reset.first.high+x.tick
        end
        local key=x.active and (x.pair and "pair" or "reset") or "start"
        local r=st[key]
        if not r then return end
        if not fresh(r,now,x.cd) then st[key]=nil return end
        local a=r.first
        x.clockN=#a
        if #a<5 then return end
        x.measured,x.upper=a.mid,a.high+x.tick
        if key~="pair" or not a.peak then return end
        local extra=max(0,x.ping-st.ping)
        x.measured=a.mid+extra
        x.upper=max(a.high+x.tick,a.peak)+extra
        -- A late outlier, stale feedback, frame hitch or a changed connection
        -- prevents an earlier forecast. A later observed bound is still useful.
        if not finite(x.frame) or x.frame<=0 or x.frame>1.5*x.tick or
           not finite(x.jitter) or x.jitter>1.5*x.tick or abs(x.ping-st.ping)>.5*x.tick or
           a.peak-a.mid>x.tick+.002 or a.high-a.sorted[1]>2*x.tick+.002 or
           not finite(x.cd) or x.cd<=0 or x.cd>.10001 then return end
        x.pairTimed=true
    end
end
-- Better Armlet: order ownership and acknowledgements. All times are game seconds.
-- This block is compiled inside the forecast module. It never writes to the
-- native controller and never returns false from a game order callback.
do
    local max,min,abs=math.max,math.min,math.abs
    local D=drive
    local input={events={}}
    local eventPool={}
    local serial=0
    local function ms(n) return finite(n) and math.floor(n*1000+.5) or -1 end
    local function event(tag,reason,p)
        if not state.debug and not controls.history:Get() then return end
        p=p or D.pending or {}
        local u=Heroes.GetLocal()
        local alive=readyHero(u)
        local hp,cap=0,0
        if alive then hp,cap=Entity.GetHealth(u),Entity.GetMaxHealth(u) end
        local now=number(view.now,0)
        local line=string.format("event=BA_%s id=%d life=%d epoch=%d seq=%d tick=%d t=%.4f item=%s stage=%s why=%s hp=%s max=%s T=%s on=%s dt_ms=%d tries=%s",
            tag,p.id or 0,state.life,state.epoch,state.seq,tickAt(now,tickInterval()),now,
            view.itemName or "-",p.phase or "-",reason or "-",tostring(hp),tostring(cap),
            tostring(p.trigger or view.thr),tostring(view.itemOn),ms(p.begin and (now-p.begin)),tostring(p.tries or 0))
        if Log and Log.Write then pcall(Log.Write,"[Better Armlet "..BUILD.."] "..line) end
    end
    local function mark(code)
        if view.stage~=code then
            view.stage=code
            view.version=view.version+1
        end
    end
    local function pairRecord(p,reason)
        if p and p.pairAttempt and state.debug and controls.history:Get() then
            pcall(history.pair,p,reason)
        end
    end
    function D.close(reason,wait)
        local p=D.pending
        D.pending=nil
        if p and p.pairAttempt then
            if reason~="complete" or not p.trained then D.forgetPair() end
            if reason=="gain_unconfirmed" or reason=="lost_after_on" or reason=="cap_only"
               or reason=="clock_gap" or reason=="max_hp_changed" then D.noPair=true end
            pairRecord(p,reason)
        end
        if p then event("END",reason,p) end
        if wait and wait>0 then D.lock=view.now+wait end
        D.verdict=reason
        mark(nil)
    end
    local function clearBurst()
        D.hitAmount,D.confirmedAt,D.confirmedLoss,D.burstLoss,D.confirmedTick=nil,nil,nil,nil,nil
        D.lastLoss,D.lossTime=nil,nil
    end
    function D.reset(reason)
        cadence.clearIntent()
        clearBurst()
        D.close(reason or "changed")
        D.lastOrder,D.lastDecision,D.result,D.lastCap,D.revisitFull=nil,nil,nil,nil,nil
        D.lastHP,D.lastAt,D.pauseUntil,D.lock=nil,nil,nil,nil
        D.holdOff,D.lastTrace,D.block,D.blockAt,D.skipUntil=nil,nil,nil,nil,nil
        D.recent,D.wasActive,D.prevHitAt,D.lastHitAt,D.hitAt=nil,nil,nil,nil,nil
        D.observedLoss,D.missingAt=nil,nil
        D.ref,D.hero,D.epoch,D.life=nil,nil,nil,nil
        D.manual=nil
        D.pendingHeal=nil
        D.verdict,D.blockUntil,D.nextTrace=nil,nil,nil
        D.times,D.completed,D.noFast,D.noPair,D.warm=nil,nil,nil,nil,nil
        if reason~="identity" then D.carry=nil end
    end
    local function same(p,hero)
        return p and p.actor==hero and p.item==state.itemRef and p.life==state.life
            and p.epoch==state.epoch and p.form==state.form and p.index==state.formId
    end
    -- Revalidate on the actual order boundary even on a same-frame callback.
    local function verify(hero,kind,early)
        if not D.owner() or not controls.enable:Get() or not widgets.enable:Get() then return false,"disabled" end
        if not readyHero(hero) or hero~=Heroes.GetLocal() or index(hero)~=state.heroId
            or GameRules.IsPaused() or not sameForm(hero) then return false,"changed" end
        local now=GameRules.GetGameTime()
        if not finite(now) or abs(now-view.now)>tickInterval()+.002 then return false,"stale" end
        if view.boots and not widgets.boots:Get() then return false,"boots_disabled" end
        local link=D.checkLink()
        if link~="ok" then return false,link end
        if D.pauseUntil and now<D.pauseUntil then return false,"manual" end
        local item=state.itemRef
        local owner=Ability.GetOwner and Ability.GetOwner(item)
        if owner and owner~=hero then return false,"wrong_owner" end
        local expected=kind=="off"
        if kind~="heal" and Ability.GetToggleState(item)~=expected then return false,"state_changed" end
        if kind=="off" and (not state.cycle or state.cycle.ramp or state.cycle.profileUnknown
             or state.cycle.badFrame or state.cycle.hp~=Entity.GetHealth(hero)
             or state.cycle.cap~=Entity.GetMaxHealth(hero)) then return false,"hp_changed" end
        if kind=="heal" then return true,"ready" end
        return D.guard.can(hero,item,kind,early)
    end
    -- One guarded reset can own two consecutive toggle requests. Nothing
    -- else can use this exception, including recovery, healing or a cold ON.
    local function stillOwned(p)
        if D.pending~=p or not same(p,p.actor) or not D.owner() or not controls.enable:Get()
           or not widgets.enable:Get() or not widgets.pair:Get() or GameRules.IsPaused()
           or not readyHero(p.actor) or Heroes.GetLocal()~=p.actor or not sameForm(p.actor)
           or (view.boots and not widgets.boots:Get()) or D.checkLink()~="ok" then return false end
        local owner=Ability.GetOwner and Ability.GetOwner(p.item)
        return (not owner or owner==p.actor) and D.pending==p and D.sending==p.item
    end
    local controlBlocks={stunned=true,hexed=true,muted=true,taunted=true,feared=true,
        command_restricted=true,frozen=true,nightmared=true}
    -- Only a blocked, unissued ON may borrow time after its normal deadline.
    -- Renew on each actual denial. Losing proof, a frame gap or an external
    -- order must not leave a delayed toggle behind when control returns.
    local function heldOffByControl(p,now,cap,dt)
        if not p.controlAt or not p.seenOff or p.uncertain or not p.seenDrop
           or now<p.controlAt or now-p.controlAt>max(.055,1.55*dt)
           or now-p.seenOff>settings.CONTROL_RETURN_MAX
           or abs(dt-p.tick)>.00001 or not state.freshLock or state.invalidWindow
           or abs(state.toggle-p.cd)>.00001 or abs(cap-p.base)>1
           or p.level and NPC.GetCurrentLevel and p.level~=NPC.GetCurrentLevel(p.actor) then return false end
        return Ability.GetToggleState(p.item)==false and D.guard.effect(p.actor,p.item)==false
    end
    local function send(p,kind,early)
        local hero=p.actor
        if D.sending or not same(p,hero) or (p.phase=="prepare" and D.pending~=nil)
            or (p.phase~="prepare" and p~=D.pending) then return false,"changed" end
        local validNow,why=verify(hero,kind,early)
        if not validNow then
            if kind=="on" and p.seenOff and p.seenDrop and not p.uncertain
               and controlBlocks[why] and D.pending==p then
                p.controlAt,p.controlKind,p.unfit=view.now,why,true
            end
            return false,why
        end
        local tick=tickAt(view.now,tickInterval())
        if D.lastOrder==tick then return false,"same_tick" end
        if type(Ability.Toggle)~="function" then return false,"no_toggle" end
        local pair=kind=="off" and p.action=="reset" and p.phase=="prepare" and p.pairAllowed
            and not p.heal and not D.noPair and controls.pair:Get() and widgets.pair:Get()
        if pair then
            p.beforeStamp=D.guard.effectStamp(hero,p.item)
            p.pairAttempt=true
        end
        if p.paired and kind=="on" then
            -- A corrective toggle requires a new, uncontested OFF snapshot
            -- even if readiness queries fired other callbacks on this frame.
            local cap=Entity.GetMaxHealth(hero)
            if not finite(cap) or abs(cap-p.base)>1 or D.guard.effect(hero,p.item)~=false
               or D.pending~=p or not same(p,hero) or p.tries~=1
               or not p.stillOff or not p.seenOff then return false,"repair_stale" end
        end
        -- The API toggles, it does not set an absolute state.
        if Ability.GetToggleState(p.item)~=(kind=="off") then return false,"state_changed" end
        if p.controlAt then
            p.releasedFrom=p.controlKind
            p.controlAt,p.controlKind=nil,nil
        end
        p.issued=view.now
        p.deadline=view.now+max(.24,(state.lastPing or 0)+4*tickInterval()+.10)
        if kind=="off" then
            p.phase="wait_off"
            p.offOrder=view.now
            mark("off")
        else
            p.phase="wait_on"
            p.tries=p.tries+1
            p.onOrder=view.now
            if p.seenOff then
                p.firstReturn=p.firstReturn or view.now
                if early then p.early=true end
            end
            mark("on")
        end
        D.pending=p
        D.verdict=nil
        D.lastOrder=tick
        D.block,D.blockAt=nil,nil
        D.sending=p.item
        clearBurst()
        D.hitAt=nil
        -- No logging, forecasting, healing or asynchronous wait between calls.
        -- These are two identical toggles, not absolute OFF and ON setters.
        local ok,value=pcall(Ability.Toggle,p.item,false,false,true,"BetterArmlet")
        local firstOK=ok and value~=false
        local secondOK
        if pair and firstOK then
            local checked,allowed=pcall(stillOwned,p)
            if checked and allowed then
                p.paired,p.phase,p.tries=true,"pair",1
                p.firstReturn,p.onOrder=p.offOrder,p.offOrder
                local sent,result=pcall(Ability.Toggle,p.item,false,false,true,"BetterArmlet")
                secondOK=sent and result~=false
            end
        end
        D.sending=nil
        if D.pending~=p then return true,"cancelled" end
        if p.releasedFrom and kind=="on" then
            event(firstOK and "CONTROL_RETURN" or "CONTROL_UNCERTAIN",p.releasedFrom,p)
            p.releasedFrom=nil
        end
        -- A throwing wrapper can already have forwarded the command.
        -- Never toggle a third time on a return value or an unchanged ON.
        p.uncertain=not firstOK or secondOK==false
        if p.uncertain then p.unfit=true end
        if p.early and p.uncertain then D.noFast=true end
        if pair and not secondOK then D.noPair=true end
        event(firstOK and "SEND" or "UNCERTAIN",kind,p)
        if p.paired and pair then
            event(secondOK and "SEND" or "UNCERTAIN","on",p)
            event("PAIR",secondOK and "same_update" or "second_uncertain",p)
            pairRecord(p,secondOK and "sent" or "second_uncertain")
        elseif pair then
            event("PAIR_SKIP",firstOK and "context_changed" or "first_uncertain",p)
            pairRecord(p,firstOK and "context_changed" or "first_uncertain")
        end
        return true,"issued"
    end
    local function useHeal(hero,candidate,p)
        if not candidate or not controls.rescue:Get() or not widgets.rescue:Get()
            or view.now<(D.skipUntil or -1e9) or type(Ability.CastNoTarget)~="function" then return false end
        local tick=tickAt(view.now,tickInterval())
        if D.lastOrder==tick or not verify(hero,"heal") then return false end
        local h=D.guard.heal(hero,view.now)
        if not h or h.item~=candidate.item or h.name~=candidate.name or h.amount+.01<candidate.amount then return false end
        local owner=Ability.GetOwner and Ability.GetOwner(h.item)
        if owner and owner~=hero then return false end
        if not D.guard.can(hero,h.item,"heal") then return false end
        if p and p.phase=="restore" and Ability.GetToggleState(p.item)~=false then return false end
        local hp=Entity.GetHealth(hero)
        local charges=Item.GetCurrentCharges and Item.GetCurrentCharges(h.item)
        D.lastOrder=tick
        D.sending=h.item
        local ok,res=pcall(Ability.CastNoTarget,h.item,false,false,true,"BetterArmlet")
        D.sending=nil
        D.skipUntil=view.now+max(.45,(state.lastPing or 0)+.20)
        D.pendingHeal={item=h.item,actor=hero,name=h.name,charges=charges,at=view.now,hp=hp,id=p and p.id}
        event(ok and res~=false and "HEAL_SENT" or "HEAL_UNCERTAIN",h.name,p)
        return true
    end
    local function inspectHeal(hero,now)
        local h=D.pendingHeal
        if not h then return end
        local item=NPC.GetItem(hero,h.name,true)
        local ok=item==h.item and valid(item)
        local n=ok and Item.GetCurrentCharges and Item.GetCurrentCharges(item)
        if ok and finite(n) and finite(h.charges) and n<h.charges then
            event("HEAL_USED","charge_down",h)
        elseif not ok then
            event("HEAL_CHECK","consumable_missing",h)
        elseif now-h.at>.5+(state.lastPing or 0) then
            event("HEAL_CHECK","no_charge_ack",h)
        else return end
        D.pendingHeal=nil
    end
    function D.external(data)
        if not data or not data.ability or D.sending or not controls.enable:Get() or not D.owner() then return end
        local ping=Enum.UnitOrder and Enum.UnitOrder.DOTA_UNIT_ORDER_PING_ABILITY
        if ping~=nil and data.order==ping then return end
        local hero=Heroes.GetLocal()
        if not readyHero(hero) or (data.npc and data.npc~=hero) then return end
        local a=readForm(hero)
        if not a or data.ability~=a then return end
        local now=GameRules.GetGameTime()
        if not finite(now) then return end
        D.close("manual")
        D.forgetTiming()
        clearBurst()
        D.hitAt=nil
        D.pauseUntil=now+max(.80,(state.lastPing or 0)+.55)
        D.manual={hero=hero,item=a,life=state.life,t=now,untilAt=D.pauseUntil}
        D.holdOff=nil
        D.recent=nil
        state.dirty=true
        event("YIELD","manual_order")
    end
    function script.OnPrepareUnitOrders(data)
        guard("order observer",D.external,data)
        return true
    end
    local function rescueTick(p,hero,now,dt)
        if not p.heal or p.triedHeal or not same(p,hero) then return end
        if Entity.GetHealth(hero)>=(p.lossBudget or 0)+1 or (p.onlyShots and not events.hasShots()) then
            p.triedHeal=true
            event("HEAL_SKIP","threat_changed",p)
            return
        end
        if p.action=="start" and view.itemOn~=true then return end
        if p.action=="reset" and view.itemOn~=true and not p.seenDrop then return end
        if p.healUntil and now>=p.healUntil then
            p.triedHeal=true
            event("HEAL_SKIP","expired",p)
            return
        end
        if D.lastOrder==tickAt(now,dt) then return end
        p.triedHeal=true
        local ok,res=pcall(useHeal,hero,p.heal,p)
        if not ok or not res then event("HEAL_SKIP",ok and "changed" or "unavailable",p) end
    end
    local function onAck(p,now,hp,cap)
        p.phase="gain"
        p.seenOn=now
        p.finishBy=now+settings.ABUSE_RECOVER+max(.24,(state.lastPing or 0)+3*tickInterval())
        if now<p.onOrder then p.unfit=true end
        mark("gain")
        event("ACK","on",p)
        if p.firstReturn then
            local path=p.paired and "pair" or p.early and "ready" or "timer"
            local gap,wait=ms(p.firstReturn-p.offOrder),p.paired and 0 or ms(p.firstReturn-p.seenOff)
            local ack=p.proof=="ramp" and -1 or ms(now-p.offOrder)
            trace("event=BA_RETURN id=%d path=%s gap_ms=%d wait_ms=%d ack_ms=%d tries=%d proof=%s",
                p.id,path,gap,wait,ack,p.tries,p.proof or "visible")
            pairRecord(p,"on")
            if state.debug and controls.history:Get() then
                pcall(history.returned,p.form,path,gap,wait,ack,p.tries)
            end
        end
    end
    -- Separate fallback for the sequential transport.
    local function readyEdge(p,hero,now,dt)
        if D.noFast or p.uncertain or state.invalidWindow or p.tries~=0
           or not p.seenOff or not p.seenDrop or now-p.offOrder<dt-.00001
           or abs(dt-p.tick)>.00001 or p.offOrder+p.cd-now>min(.004,dt*.15)
           or not finite(state.toggle) or abs(state.toggle-p.cd)>.00001
           or (p.level and NPC.GetCurrentLevel and p.level~=NPC.GetCurrentLevel(hero)) then return false end
        if D.guard.effect(hero,p.item)~=false then return false end
        return send(p,"on",true)
    end
    local function observePair(p,hero,now,hp,cap,dt,active)
        local atBase=abs(cap-p.base)<=1
        if atBase then p.seenDrop=true end
        if not active then
            if not p.seenOff then
                p.seenOff=now
                event("ACK","off",p)
                pairRecord(p,"off")
            end
            -- The return is already in flight. A transient OFF must NEVER
            -- arm the sequential path, even if the client says it is ready.
            if atBase and state.freshLock and abs(state.toggle-p.cd)<=.00001
               and D.guard.effect(hero,p.item)==false then
                p.stillOff=p.stillOff or now
            else p.stillOff=nil end
            if now<p.deadline then return end
            D.noPair=true
            if now>p.deadline+max(.55,p.ping+5*dt) and not heldOffByControl(p,now,cap,dt) then
                D.holdOff=true
                D.close("pair_stuck_off",.5)
                return
            end
            if p.tries==1 and not p.uncertain and p.stillOff and now-p.stillOff>=dt-.00001
               and now-p.seenOff>=max(dt*2,p.cd)-.00001
               and abs(dt-p.tick)<=.00001 and not state.invalidWindow
               and (not p.level or not NPC.GetCurrentLevel or p.level==NPC.GetCurrentLevel(hero))
               and Ability.GetToggleState(p.item)==false and D.guard.effect(hero,p.item)==false then
                p.unfit=true
                local issued,why=send(p,"on")
                if issued then
                    p.proof="repair"
                    event("REPAIR","confirmed_off",p)
                    pairRecord(p,"repair")
                elseif p.lastBlock~=why then
                    p.lastBlock=why
                    event("BLOCK",why,p)
                end
            end
            return
        end
        p.stillOff=nil
        local s=state.cycle
        local r=s and s.item==p.item and not s.badFrame and not s.profileUnknown and s.ramp
        local ramp=r and r.kind=="inferred" and r.base==p.base and r.at>=p.offOrder
        if p.seenOff then
            p.proof="visible"
        elseif p.beforeStamp and now>p.offOrder then
            local stamp=D.guard.effectStamp(hero,p.item)
            if stamp and stamp>p.beforeStamp and stamp>=p.offOrder-.00001 and stamp<=now+.00001 then
                p.proof,p.freshStamp="modifier",stamp
            end
        end
        if not p.proof and ramp and r.first and r.stage>=1 then
            -- Only the cap sequence is visible. This cannot date the ON edge.
            p.proof="ramp"
        end
        if p.proof then
            onAck(p,now,hp,cap)
        elseif now>=p.deadline and not (ramp and now<p.deadline+.18) then
            D.noPair=true
            D.close("pair_unconfirmed",settings.ABUSE_RECOVER)
        end
    end
    local function observeOrder(hero,now,hp,cap,dt)
        local p=D.pending
        if not p then return end
        local active=view.itemOn
        if not same(p,hero) then return D.close("identity_or_state") end
        if type(active)~="boolean" then return D.suspend("unknown") end
        if now<p.begin or now-p.last>max(.35,(state.lastPing or 0)+dt*5) then
            return D.close("clock_gap",dt*2)
        end
        if now-p.last>max(.055,1.55*dt) or abs(dt-p.tick)>.00001 then
            p.controlAt,p.controlKind=nil,nil
            p.unfit,p.stillOff,p.reject=true,nil,"frame_gap"
        end
        p.last=now
        if p.phase=="pair" then
            observePair(p,hero,now,hp,cap,dt,active)
            if D.pending~=p or p.phase~="gain" then return end
        end
        if p.phase=="wait_off" then
            if active then
                if now>p.deadline then D.close("off_unconfirmed",.55) end
                return
            end
            p.seenOff=now
            p.phase="restore"
            p.restoreBy=now+max(.8,(state.lastPing or 0)+.60)
            event("ACK","off",p)
        end
        if p.phase=="restore" then
            if active then return D.close("on_elsewhere",.7) end
            if now>p.restoreBy and not heldOffByControl(p,now,cap,dt) then
                if p.controlAt then D.holdOff=true end
                return D.close("restore_blocked",dt)
            end
            local fell=abs(cap-p.base)<=1
            if fell then p.seenDrop=true end
            if now+1e-5<p.offOrder+p.cd then
                if fell and readyEdge(p,hero,now,dt) then return end
                -- Only spend an otherwise idle tick. ON always wins a tie.
                if fell then rescueTick(p,hero,now,dt) end
                return
            end
            local sent,reason=send(p,"on")
            if not sent and reason~=p.lastBlock then p.lastBlock=reason event("BLOCK",reason,p) end
            return
        end
        if p.phase=="wait_on" then
            if now<p.deadline then rescueTick(p,hero,now,dt) end
            if not active then
                if now>=p.deadline then
                    if p.early then D.noFast=true end
                    if p.tries<2 and p.seenOff and p.seenDrop and not p.uncertain
                        and (now-p.deadline<max(.15,dt*3) or heldOffByControl(p,now,cap,dt)) and cap<=p.base+1
                       and Ability.GetToggleState(p.item)==false and D.guard.effect(hero,p.item)==false then
                        local ok=send(p,"on")
                        if ok or heldOffByControl(p,now,cap,dt) then return end
                    end
                    D.holdOff=true
                    D.close("on_unconfirmed",.5)
                end
                return
            end
            onAck(p,now,hp,cap)
        end
        if p.phase=="gain" then
            if not active then return D.close("lost_after_on",.40) end
            local value=cap-p.base
            -- A new modifier can be visible one update before max HP falls.
            if p.paired and abs(value)<=1 then p.seenDrop=true end
            if value>p.size+1 or value< -1 or (p.level and NPC.GetCurrentLevel and p.level~=NPC.GetCurrentLevel(hero)) then
                return D.close("max_hp_changed",.30)
            end
            local s=state.cycle
            local synced=s and not s.badFrame and not s.profileUnknown and s.item==p.item
            local finished=synced and s.provedAt and s.provedAt>=p.onOrder and s.provedBase==p.base
                and ((p.action=="start" and s.provedKind=="activation") or (p.action=="reset" and s.provedKind=="visible")
                    or (p.paired and s.provedKind=="inferred" and p.seenDrop))
            if not synced and abs(value-p.size)<=1 then return D.close("cap_only",dt) end
            if value>1 and not p.first and synced and ((s.ramp and s.ramp.first and s.ramp.base==p.base) or finished) then
                p.first=now
                event("GAIN","max_hp_up",p)
                pairRecord(p,"gain")
            end
            if finished and p.first and abs(value-p.size)<=1 and now-p.onOrder>=.40 then
                if p.freshStamp and D.guard.effectStamp(hero,p.item)~=p.freshStamp then
                    p.unfit,p.reject=true,"effect_changed"
                end
                D.sample(p,s,now)
                -- The completion callback still owns a short order lock.
                -- Rescan on the next server tick even if a radius update or
                -- another full scan has just moved the periodic deadline.
                D.revisitFull=tickAt(now,dt)
                event("FULL",p.action=="start" and "activation" or "reset",p)
                return D.close("complete",dt*.25)
            end
            if now>p.finishBy then D.close("gain_unconfirmed",dt) end
        end
    end
    function D.suspend(reason)
        cadence.clearIntent()
        local p=D.pending
        if not p then return end
        p.controlAt,p.controlKind=nil,nil
        if p.paired then p.stillOff,p.unfit=nil,true end
        if (reason=="waiting" or reason=="unknown" or reason=="bad_health" or reason=="swap")
           and (p.phase=="wait_off" or p.phase=="restore" or p.phase=="pair")
           and p.actor==Heroes.GetLocal() and p.life==state.life
           and view.now>=p.last and view.now-p.last<=max(.10,tickInterval()*2+.001) then
            return
        end
        D.close(reason)
    end
    -- Only match a small delta to a recent confirmed hostile contact.
    -- A quiet drain pulse, friendly health cost or shield-only hit is insufficient.
    function D.contact(h)
        if not h or not finite(h.damage) or h.damage<=0 or not D.owner() or not view.drive
            or (D.pending and D.pending.phase~="gain") or h.target~=D.hero or D.hero~=Heroes.GetLocal() or not valid(h.source)
            or h.source==D.hero or not Entity.IsNPC(h.source) or Entity.IsSameTeam(h.source,D.hero)
            or GameRules.IsPaused() or D.ref~=state.itemRef then return end
        local now=GameRules.GetGameTime()
        if not finite(now) then return end
        local sameFrame=D.hitAt and now>=D.hitAt and now-D.hitAt<tickInterval()*.5
        D.hitAmount=(sameFrame and (D.hitAmount or 0) or 0)+h.damage
        D.hitAt=now
    end
    local function confirmBurst(now,hp,cap,dt,matched)
        local cycle=state.cycle
        if not D.lastHP or not D.lastAt or now<D.lastAt or now-D.lastAt>max(.105,2*dt)
            or D.lastCap~=cap or D.pending or view.itemOn~=true or D.wasActive~=true
            or not cycle or cycle.ramp or cycle.profileUnknown or cycle.badFrame
            or (D.pauseUntil and now<D.pauseUntil) then
            clearBurst()
            return
        end
        if D.confirmedAt and now-D.confirmedAt>settings.ABUSE_RECOVER/3+.001 then
            D.confirmedAt,D.confirmedLoss,D.burstLoss=nil,nil,nil
        end
        if hp>=D.lastHP then return end
        if not matched or not D.hitAmount then return end
        local loss=min(D.hitAmount,D.lastHP-hp)
        local hitTick=tickAt(now,dt)
        if D.confirmedAt and hitTick~=D.confirmedTick and now-D.confirmedAt>=dt*.5 then
            D.burstLoss=D.confirmedLoss+loss
        else
            D.burstLoss=nil
        end
        D.confirmedLoss,D.confirmedAt,D.confirmedTick=loss,now,hitTick
        D.lastLoss,D.lossTime=loss,now
        state.contactDirty=true
    end
    function D.watch(hero,now,hp,cap,dt)
        if D.epoch~=state.epoch or D.ref~=state.itemRef or D.life~=state.life or D.hero~=hero then
            local key=D.manual
            D.reset("identity")
            D.resumeClock(hero,now,dt)
            D.ref,D.hero,D.epoch,D.life=state.itemRef,hero,state.epoch,state.life
            if key and key.hero==hero and key.item==D.ref and key.life==state.life
                and now>=key.t and now<key.untilAt then
                D.pauseUntil=key.untilAt
            end
        end
        if D.lastAt and (now<D.lastAt or now-D.lastAt>max(.15,3*dt)) then D.forgetTiming() end
        if D.times and state.cycle and state.cycle.level~=D.times.level then D.forgetTiming() end
        if D.warm and (not state.cycle or state.cycle.badFrame or state.cycle.profileUnknown
           or state.cycle.level~=D.warm.level or abs(dt-D.warm.tick)>.00001
           or now-D.warm.since>12) then D.warm=nil end
        if view.itemOn==true then D.holdOff=nil end
        if not finite(hp) or not finite(cap) or hp<=0 or hp>cap then
            D.suspend("bad_health")
            return
        end
        if view.drive~=true then
            D.forgetTiming()
            clearBurst()
            if D.pending then D.suspend(view.block or "unavailable") end
            D.lastHP,D.lastAt,D.hitAt=nil,nil,nil
            return
        end
        if D.wasActive~=nil and view.itemOn~=D.wasActive and not D.pending then
            clearBurst()
            D.hitAt=nil
            -- A foreign toggle can arrive without a prior order callback.
            D.forgetTiming()
            D.pauseUntil=max(D.pauseUntil or now,now+max(.55,state.lastPing or 0))
            D.recent=nil
            event("YIELD","foreign_toggle")
        end
        D.wasActive=view.itemOn
        local matched=D.hitAt and now>=D.hitAt-.001 and now-D.hitAt<=min(.10,dt*2+.001)
        -- Burst history resets during a ramp. Save this callback's amount
        -- before clearing that independent history.
        local matchedAmount=matched and D.hitAmount
        confirmBurst(now,hp,cap,dt,matched)
        if not matched or cap~=D.lastCap or D.pending or (D.lastHP and hp~=D.lastHP) then D.hitAt=nil end
        -- A hit can arrive on the very tick a confirmed HP step lands.
        -- Credit only the measured rise of the same item, never a purchase,
        -- an unrelated max-HP change or a projected future step.
        local cycle,p=state.cycle,D.pending
        local growth=D.lastCap and cap-D.lastCap or 0
        local paid=matched and growth>0 and same(p,hero) and p.phase=="gain" and not p.unfit
            and cycle and not cycle.profileUnknown and not cycle.badFrame and cycle.level==p.level
            and cycle.item==p.item and D.lastAt and now>=D.lastAt and now-D.lastAt<=2*dt+.001
            and (cycle.ramp and cycle.ramp.base==p.base and cycle.ramp.stage>0
                or cycle.provedAt==now and cycle.provedBase==p.base)
            and growth>=cycle.profile[1]-1 and growth<=cycle.profile[1]+cycle.profile.extra+1
        local delta=D.lastHP and D.lastHP-hp+(paid and growth or 0)
        if paid and delta then delta=min(delta,matchedAmount or 0) end
        if delta and now>=D.lastAt and now-D.lastAt<=max(.19,dt*3) and (growth==0 or paid)
           and (delta>max(12,(now-D.lastAt)*65) or (matched and not paid and delta>0)) then
            if not paid and not matched and view.itemOn and D.wasActive and now-D.lastAt<=2*dt+.001 then
                guard("swing estimate",cadence.estimate,hero,now,dt,D.lastHP-hp)
            end
            D.observedLoss=delta
            D.missingAt=not matched and not paid and not D.pending and now or nil
            if paid then trace("event=GAIN_CONTACT step=%d loss=%.1f callback=%s",growth,delta,tostring(not not matched)) end
            D.recent=now+.34
            D.prevHitAt,D.lastHitAt=D.lastHitAt,now
            state.dirty=true
            state.recheckAt=now
        end
        D.lastHP,D.lastCap,D.lastAt=hp,cap,now
        observeOrder(hero,now,hp,cap,dt)
        if D.pendingHeal and D.pendingHeal.at<now and not pcall(inspectHeal,hero,now) then
            D.pendingHeal=nil
            event("HEAL_CHECK","read_error")
        end
        if hp<=settings.THR_MAX and (view.itemOn or (D.recent and now<D.recent))
            and not D.pending and (not D.lastDecision or now>=D.lastDecision+dt-.001) then
            state.dirty=true
        end
    end
    local function offer(rows,n,eta,damage,spread,confirmed,kind,scale,origin)
        if n>=64 or not finite(damage) or damage<=0 then return n end
        n=n+1
        local r=eventPool[n]
        if not r then r={} eventPool[n]=r end
        r.eta,r.damage,r.spread,r.confirmed,r.kind=eta,damage,spread,confirmed,kind
        r.scale,r.origin=scale,origin
        rows[n]=r
        return n
    end
    local function pack(c,s)
        local x=input
        local rows=x.events
        local count,actual,unknown=0,0,false
        -- Keep a separate source for untimed series. Rows with eta=nil are not
        -- counted twice when a bounded phase is present.
        for i=1,#c.rows do
            local r=c.rows[i]
            if finite(r.eta) then
                local sure=r.flight==true or (r.kind=="dot" and r.dotCertain==true)
                if sure then actual=actual+1 end
                local kind=r.class
                if (r.extra or 0)>0 then kind=nil end
                count=offer(rows,count,r.eta,r.initial or r.window,r.spread or 0,sure,kind,r.scale,r)
            elseif r.kind~="dot" or (c.phaseCount or 0)==0 then
                unknown=true
            end
        end
        for i=1,c.phaseCount or 0 do
            local q=c.phases[i]
            for j=0,q.hi-1 do
                local lo,hi=q.a+j*q.step,min(q.b,c.horizon)
                if hi<lo then break end
                count=offer(rows,count,(lo+hi)*.5,q.damage,(hi-lo)*.5,false,nil,nil,q)
                if count>=64 then unknown=true break end
            end
        end
        if unknown or c.phaseOverflow or #c.rows>64 then
            if count>=64 then count=63 end
            count=offer(rows,count,nil,max(1,c.need),0,false,nil)
        end
        for k=#rows,count+1,-1 do rows[k]=nil end
        x.hp,x.cap,x.active=s.hp,s.cap,s.on
        x.size=s.profile[6]
        x.bonus=s.on and (not s.ramp and not s.profileUnknown and x.size or 0) or 0
        x.threshold,x.tick=view.resetT,c.tick
        if not s.on and state.splitStart() then x.threshold=state.firstThreshold(c) end
        x.audit=state.debug and controls.history:Get()
        if x.audit then c.planRows=rows end
        -- This table is reused. Clear the override even after a manual edit
        -- or a switch from a cold Armlet to active Sabatons in the same slot.
        x.startReserve=nil
        x.thresholdStep=settings.STEP
        -- An unsynchronised periodic effect contributes possible times only.
        -- It must not hide a different, timed impact already in the air.
        local phaseOnly=c.dotPartial==true and (c.phaseCount or 0)>0
            and not (unknown or c.incomplete or c.phaseOverflow or c.contactUncertain or c.barrierUncertain)
        x.startWithPhases=not s.on and phaseOnly
        x.waitForPhase=phaseOnly and not c.dotUnknown
        if not s.on and controls.limits:Get()==0 and not s.profileUnknown
           and not c.dotUnknown and (not c.uncertainTime or x.startWithPhases) then
            x.startReserve=state.margin()
        end
        x.frame=clamp(number(GlobalVars.GetAbsFrameTime(),c.tick),.001,.20)
        x.ping,x.cd=state.lastPing or 0,state.toggle or .036
        x.jitter=clamp(number(c.jitter,c.tick),c.tick,.25)
        x.horizon=c.horizon
        x.returnDelay=x.cd
        -- Only short item locks (within one HP step) are candidates. A
        -- different server tick rate changes the rounded gap, not the item.
        local pulse=settings.ABUSE_RECOVER/6
        x.pair=s.on and controls.pair:Get() and not D.noPair and not state.invalidWindow
            and state.freshLock and x.cd>0 and max(x.cd,x.tick)<=pulse+.00001
        x.partial=unknown or c.incomplete or c.dotPartial or c.phaseOverflow or c.contactUncertain or c.barrierUncertain or false
        local rate=0
        x.pulseAmount,x.pulseAt=nil,nil
        if c.dotActive then
            if not x.partial and not s.ramp and not s.profileUnknown then
                x.pulseAmount,x.pulseAt=c.pulseAmount,c.pulseAt
            end
        elseif not s.ramp and not s.profileUnknown then
            if s.regen and (s.run or 0)>=3 and s.pulse and c.now-s.pulse<=.101 then
                rate=s.regen*10
            elseif s.on then rate=-max(0,c.rate or 0) end
        end
        x.loss=max(0,-rate)
        x.regen=x.partial and 0 or max(0,rate)
        x.pressured=(D.recent and c.now<D.recent) or c.recentImpact or actual>0
            or (c.dotActive and c.dotDamage>0) or false
        x.shieldP,x.shieldM,x.shieldA=c.poolP or 0,c.poolM or 0,c.poolA or 0
        local stride=max(c.tick,x.frame)
        x.heal,x.healDelay,x.healAfterOff=0,x.ping*.5+2*stride,stride
        return x
    end
    -- Extra range for an unseen follow-up is a heuristic. Charge at least
    -- one frame and one trip to the server against the half-ramp budget.
    -- Skip it entirely if a pulse could be lost to latency or a frame gap.
    local function rapidLimit(c,s,x)
        x.burst=nil
        if not D.burstLoss or not s.on or controls.limits:Get()~=0 or not controls.stable:Get()
           or x.partial or c.dotActive or c.dotUnknown or c.uncertainTime or #x.events>0
           or c.need>0 or not x.pressured or s.hp<=x.threshold or s.hp>s.profile[3] then return end
        local pulse=settings.ABUSE_RECOVER/6
        local delay=max(x.tick,x.frame,x.jitter)+x.ping*.5
        if x.upper then delay=max(delay,x.upper-pulse-x.tick*3) end
        if max(x.ping,delay)>=pulse-.00001 then return end
        local step=settings.STEP
        local safe=math.floor((s.profile[3]*(1-delay/settings.ABUSE_RECOVER)+.00001)/step)*step
        local limit=min(safe,threshold(D.burstLoss,true))
        if s.hp<=limit then x.burst,x.threshold=D.burstLoss,limit end
    end
    -- A hypothetical nuke may be lethal at exactly the same instant even
    -- if we never drop strength. In that case also solve the path where it
    -- stays unused. Preserve the full threat on the HUD and for the threshold.
    -- Each excluded spell must independently kill the untouched HP pool.
    -- If the real path survives, any subset of these spells cannot bring
    -- death forward: the first cast in it was already lethal when holding.
    local function meleeAlternative(c,x,plan)
        if (c.readyCasts or 0)==0 or plan.reason~="wait_hit" or not x.active or x.bonus<=0
           or not x.pressured or x.hp>x.threshold or x.hp>x.bonus or x.partial or x.burst
           or c.lateShot or c.uncertainTime or c.scaled or c.dotUnknown or c.barrierUncertain
           or x.shieldP+x.shieldM+x.shieldA>0 or (c.brickDamage or 0)>0 then return end
        local bestHold=x.hp+x.regen*x.horizon+3*(x.pulseAmount or 0)
        if x.frame>2*x.tick or x.jitter>max(x.tick*2,.075) then return end
        local keep,n={},0
        for i=1,#x.events do
            local e=x.events[i]
            local o=e.origin
            if o and o.readyCast and not e.confirmed and not e.scale and e.damage>=bestHold then
                n=n+1
            else
                -- A different speculative cast might have replaced a swing
                -- in schedule(). Refuse to infer a gap in that case.
                if not o or (not e.confirmed and o.src~="attack" and o.kind~="dot") then return end
                keep[#keep+1]=e
            end
        end
        if n==0 then return end
        local a={}
        for k,v in pairs(x) do a[k]=v end
        a.events,a.heal=keep,0
        local tail=c.future
        -- An unpriced projectile, changing barrier, or incomplete periodic
        -- series must not turn a speculative alternative into an order.
        if tail and tail.cut and tail.cut<=tail.span then return end
        if tail and tail.n>0 then
            if #keep+tail.n>64 then return end
            a.horizon,a.outlook=tail.span,true
            for i=1,tail.n do
                local e=tail[i]
                if e.scale then return end
                keep[#keep+1]=e
            end
        end
        local alt=D.solver.choose(a)
        if alt.action~="reset" or alt.delay~=0 or alt.useHeal or alt.floor<=0
           or alt.reason~="pressure" or alt.partial then return end
        alt.readyOnly=n
        return alt
    end
    -- On an untrained pair of melee sources a follow-up may arrive before
    -- either normal attack clock. Spend only slack that remains after the
    -- conservative return and the HP stages needed for the next burst.
    -- This is a one-tick recheck, never a queued or forced item order.
    local function settleMelee(c,s,x,plan)
        if (c.openSwings or 0)<2 or not finite(c.openHit) or not finite(c.openEdge)
           or not finite(c.openSum) or not finite(c.openWatch) or x.hp<=c.openHit or c.openWatch<=c.now
           or x.partial or x.burst or plan.useHeal or c.impact or c.lateShot
           or c.uncertainTime or ((c.readyCasts or 0)>0 and not plan.readyOnly)
           or plan.reason~="pressure" or plan.action~="reset" then return end
        local stride=max(x.frame,x.tick)
        local first=plan.slowFirst
        if not finite(first) or first<=0 or stride>2*x.tick then return end
        local slack=c.openWatch-c.now
        local need=c.openSum
        for i=1,#x.events do
            local e=x.events[i]
            local r=e.origin
            if not r or not finite(e.eta) or not finite(e.spread) then return end
            if r.kind=="dot" and e.confirmed and e.damage<s.profile[1] then
                slack=min(slack,e.eta-e.spread-first-stride)
                need=need+e.damage
            elseif r.src=="attack" and r.clock=="contact" then
                need=need+(r.extra or 0)
            elseif not (r.readyCast and plan.readyOnly) then return end
        end
        local bound=max(x.hp,need)
        local stage=1
        while stage<=6 and s.profile[stage]<=bound do stage=stage+1 end
        if stage>6 then return end
        slack=min(slack,c.openEdge-first-(stage-1)*settings.ABUSE_RECOVER/6-stride)
        if slack+1e-5<stride then return end
        state.due=nil
        plan.action,plan.reason,plan.delay="hold","await_contact",stride
        plan.floor,plan.ending,plan.selected,plan.planned=plan.hold,plan.holdFinal,nil,nil
    end
    -- Test the consequence of a real wind-up hitting us. This never
    -- reclassifies a ready ability as a launch or changes the displayed HP.
    -- A potential victim may change before impact. For an elective reset
    -- retain all actual damage and also check the path without this cast.
    local function windupDecision(c,s,x,base)
        if not c.castRisk or base.action~="hold" or base.useHeal or x.burst or x.partial
           or c.dotUnknown or c.uncertainTime or c.lateShot or c.castTail
           or x.frame>x.tick*2 or x.jitter>max(.075,x.tick*2)
           or (controls.limits:Get()~=0 and x.hp>x.threshold) then return end
        if x.active and (not c.canResetCast or x.bonus~=x.size or x.hp>x.bonus or c.scaled or c.dotActive
           or c.contactUncertain or c.barrierUncertain or not state.freshLock or state.invalidWindow
           or (c.future and (c.future.n>0 or c.future.cut)) or base.delay>0) then return end
        local y={events={}}
        for k,v in pairs(x) do if k~="events" then y[k]=v end end
        local named,casts=nil,0
        local cover=0
        for _,e in ipairs(x.events) do
            local r=e.origin
            if r and r.windup and not e.confirmed and (not x.active or r.resetCast) then
                local test={}
                for k,v in pairs(e) do test[k]=v end
                test.confirmed=true
                y.events[#y.events+1]=test
                named,casts=r.src,casts+1
                cover=cover+e.damage
            elseif e.confirmed or x.active then
                y.events[#y.events+1]=e
                if e.confirmed then cover=cover+e.damage end
            end
        end
        if casts==0 or cover<x.hp or (x.active and casts>1) then return end
        y.heal,y.audit,y.pressured=0,true,true
        local alt=D.solver.choose(y)
        local best,hold=alt.selected,alt.waitPath
        if not best or not hold or alt.useHeal or alt.delay>0 or not best.normal
           or hold.normal>0 or best.normal<=0 then return end
        if x.active then
            if alt.action~="reset" or best.likely<=0 then return end
            -- A physical threat may survive cancellation of this cast.
            -- Require a positive minimum and test the cancellation too.
            if best.floor<=0 then return end
            if #x.events>1 then
                local residual={}
                for _,e in ipairs(x.events) do
                    if not (e.origin and e.origin.resetCast) then residual[#residual+1]=e end
                end
                y.events,y.threshold=residual,x.hp
                local cancel=D.solver.choose(y)
                if not cancel.instant or cancel.instant.floor<=0 then return end
            end
        elseif alt.action~="start" then return end
        alt.castSource,alt.baseReason=named,base.reason
        alt.reason=x.active and "cast_reset" or "cast_start"
        alt.trigger=x.threshold
        return alt
    end
    -- The reserve and the cost of waiting must use the same snapshot.
    -- Count at most two separate ordinary attackers. Spell alternatives,
    -- repeated attacks by one actor and missing activity flags do not
    -- establish a pair. This never inserts damage into the solver.
    local function attackReserve(c,s,x)
        x.pairCost,x.idleField,x.meleeOnly=nil,nil,nil
        if not x.active or not x.pressured or controls.limits:Get()~=0 or not NPC.IsAttacking
           or x.partial or x.burst or not state.freshLock or state.invalidWindow
           or c.impact or c.lateShot or c.dotActive or c.dotUnknown or c.armedHit or c.scaled
           or c.castRisk or c.castTail or c.uncertainTime or c.unpricedUntil
           or x.shieldP+x.shieldM+x.shieldA>0 or not D.lastHitAt or c.now<D.lastHitAt then return end
        local first,second,high,low=nil,nil,0,0
        local timelySource,timelyPair=nil,false
        local idle,busy,far,marked=false,false,false,false
        for _,e in ipairs(x.events) do
            local r=e.origin
            if r and r.sourceID and r.kind=="hero" and r.src=="attack" and not e.confirmed and not r.windup
               and not r.lingering and not e.scale and (r.extra or 0)==0 and finite(e.eta) then
                if r.clock or not r.uncommitted then busy=true else idle=true end
                if r.primary then
                    if r.clock or not r.uncommitted then marked=true end
                    if not r.melee then far=true end
                    local id=r.sourceID
                    if e.eta<=settings.ABUSE_RECOVER then
                        if timelySource and timelySource~=id then timelyPair=true end
                        timelySource=timelySource or id
                    end
                    if id==first then
                        high=max(high,e.damage)
                    elseif e.damage>high then
                        first,second,high,low=id,first,e.damage,high
                    elseif e.damage>low then
                        second,low=id,e.damage
                    end
                end
            end
        end
        x.idleField=idle and not busy
        x.meleeOnly=x.idleField and first~=nil and not far
        if not second or not (marked or c.recentImpact) or not D.recent or c.now>=D.recent then return end
        local cap=s.profile[3]
        if c.now-D.lastHitAt<c.tick*.5 and x.hp<=(D.observedLoss or 0)+s.profile[2] then
            cap=max(cap,settings.THR_MIN+state.margin())
        end
        -- A missing callback and two idle rows cannot justify the full
        -- extra reserve of a measured burst. Only change the review limit,
        -- never the actual attack values, the HUD or a saved setting.
        local uncertain=not marked and D.missingAt and (not timelyPair or x.meleeOnly)
        local padding=uncertain and 0 or state.margin()
        local allowance=min(cap,high+low+padding)
        if x.hp<=allowance then x.pairCost=allowance end
    end

    -- Size the optional reset from evidence which can spend HP before a
    -- full cycle. Use the sum of incoming projectiles, not whichever
    -- notification arrived first. A possible follow-up swing also needs
    -- an observed loss. This cap never vetoes the solver's lethal case.
    local function poolBudget(c,s,x)
        if not x.active or controls.limits:Get()~=0 or x.partial or x.burst or not x.pressured
           or x.hp<=settings.THR_MIN or x.hp>s.profile[3] or not state.freshLock
           or c.armedHit or c.dotActive or c.dotUnknown or c.scaled or c.lateShot then return settings.THR_MIN end
        local value=settings.THR_MIN
        if c.impact then
            -- Count each future flight once. Swapping the order of two
            -- simultaneous callbacks must not change the reserve.
            local flight,count=0,0
            for _,e in ipairs(x.events) do
                if e.confirmed and e.origin and e.origin.flight and finite(e.eta) and e.eta>.001 then
                    flight,count=flight+e.damage,count+1
                end
            end
            -- Compare the projected remainder with two item steps.
            -- One flight alone needs the usual margin check as well.
            -- The full solver applies all impacts in order, exactly once.
            if flight>0 then
                local limit=flight+s.profile[2]
                if count==1 then limit=min(limit,max(flight,settings.THR_MIN)+state.margin()) end
                -- A paid contact can coincide with a different projectile
                -- entering the horizon. Price it here only on this sample,
                -- only with lead time. The solver still sees one live flight.
                if count==1 and D.lastHitAt and c.now>=D.lastHitAt and c.now-D.lastHitAt<c.tick*.5
                   and not c.uncertainTime and not c.barrierUncertain and c.impact>c.window
                   and c.impact>=settings.ABUSE_RECOVER/2 then
                    local demand=flight+(D.observedLoss or 0)+state.margin()
                    if limit<x.hp and x.hp<=demand then x.reviewCause="paid_flight" end
                    limit=max(limit,demand)
                end
                value=max(value,limit)
            end
        end
        local age=D.lastHitAt and c.now-D.lastHitAt
        if age and age>=0 and age<=c.window+c.tick then
            -- Only a fresh health change and an explicit idle reading may
            -- raise the review limit for a nearby, unstarted basic attack.
            -- One strongest alternative, never a sum of hypothetical swings.
            local idle=NPC.IsAttacking and age<c.tick*.5 and not c.impact
            local peak=0
            for _,e in ipairs(x.events) do
                local r=e.origin
                if r and not e.confirmed and r.kind=="hero" and r.src=="attack" and finite(e.eta)
                   and not r.clock and not r.windup and (r.extra or 0)==0 and e.eta<=settings.ABUSE_RECOVER then
                    if not r.uncommitted then
                        value=max(value,(D.observedLoss or 0)+e.damage+state.margin())
                    elseif idle and e.eta<=settings.ABUSE_RECOVER/2 then
                        peak=max(peak,e.damage)
                    end
                end
            end
            if peak>0 then
                local pad=state.margin()
                local demand=min(settings.THR_MIN+pad,(D.observedLoss or 0)+peak+pad)
                if value<x.hp and x.hp<=demand then x.reviewCause="idle_close" end
                value=max(value,demand)
            end
        end
        -- A projectile may just have left the forecast. Recheck the HP
        -- actually lost, without billing its damage a second time.
        if age and age>=0 and D.recent and c.now<D.recent and not c.impact
           and c.recentImpact and D.prevHitAt and (not D.completed or
               (c.now>=D.completed.t and c.now-D.completed.t<=settings.ABUSE_RECOVER)) then
            local gap=D.lastHitAt-D.prevHitAt
            if gap>c.window and gap<=c.horizon then
                local loss=D.observedLoss or 0
                local demand=min(settings.THR_MIN,loss)+state.margin()
                -- Permit the full measured loss only when the observed spacing
                -- could fit the reaction window and half the HP ramp. It is
                -- never inserted in the timeline as an incoming hit.
                if gap<=settings.ABUSE_RECOVER+.001 and gap-age>=c.window+settings.ABUSE_RECOVER/2 then
                    demand=loss+state.margin()
                end
                if value<x.hp and x.hp<=demand then x.reviewCause="paid_gap" end
                value=max(value,demand)
            end
        end
        return min(s.profile[3],value)
    end
    -- Available spells influence the warning threshold, but their cooldown
    -- icons alone are not a reason to discard a healthy active HP pool.
    -- Recheck an idle spell envelope only under actual pressure. Leave the
    -- ordinary HUD forecast intact, retain committed damage, and do not infer
    -- a gap through DoT, on-hit damage or uncertain timing. Only an immediate
    -- surviving alternative may replace a wait.
    local function idleReview(c,x,plan)
        -- An ETA based only on "could start now" can move forward forever.
        -- Defer may be revisited only on explicit idle rows, never for a
        -- launched missile, real swing, manual range or unknown attack state.
        local rolling=plan.reason=="defer" and x.active and controls.limits:Get()==0
            and NPC.IsAttacking and not c.impact and not c.castRisk and not c.castTail
            and x.hp<=x.poolBudget and c.openSwings==0 and c.syncedAttacks==0
            and D.lastHitAt and c.now>=D.lastHitAt and c.now-D.lastHitAt<=c.window
        if (plan.reason~="wait_hit" and not rolling) or not x.active or x.bonus~=x.size or not state.freshLock
           or x.hp>x.threshold or x.hp>=x.bonus or not x.pressured or x.partial or x.burst or state.invalidWindow then return end
        local done=D.completed
        local fresh=done and c.now>=done.t and c.now-done.t<=max(2*c.tick,x.frame)+.001
            and D.lastHitAt and D.lastHitAt<=done.t+.001
        local recent=D.lastHitAt and c.now>=D.lastHitAt and c.now-D.lastHitAt<=c.horizon
        local auto=controls.limits:Get()==0
        local critical=x.hp<=max(settings.THR_MIN,recent and D.observedLoss or 0)
        if auto and x.hp<=x.poolBudget then critical=true end
        local pressuredCast=c.castRisk and not c.canResetCast and recent and D.recent and c.now<D.recent
            and x.hp<=state.cycle.profile[3]+(auto and state.margin() or 0)
            and x.frame<=2*x.tick and x.jitter<=max(.075,x.tick*2)
        if c.cancelAt and c.now>=c.cancelAt and c.now-c.cancelAt<=settings.ABUSE_RECOVER
           and not c.impact and (not recent or D.lastHitAt<=c.cancelAt) then return end
        if not (fresh or critical or pressuredCast)
           or (c.castRisk and not pressuredCast) or c.castTail or c.dotActive
           or c.lateShot or c.unpricedUntil or c.scaled or c.contactUncertain or c.barrierUncertain
           or x.shieldP+x.shieldM+x.shieldA>0 or c.uncertainTime
           or not c.impact and not recent
           or c.armedHit or (c.brickDamage or 0)>0
           or ((c.openSwings>0 or c.syncedAttacks>0) and (not auto or not critical or pressuredCast))
           or c.future and (c.future.count>0 or c.future.block=="projectile") then return end
        local excluded,other={},{}
        -- Outside a critical exchange, also price the ordinary physical
        -- attacks that an unstarted spell displaced. At critical HP only
        -- remove hypothetical swings with no launch, clock or wind-up.
        local skipped,target,passive=0,nil,0
        for _,e in ipairs(x.events) do
            local r=e.origin
            if not r or r.lingering or e.scale or not finite(e.eta) or (r.extra or 0)>0 then return end
            -- A clocked attack is never an idle option. Keep the row and
            -- its spread, even when a spell from this source is removed.
            if r.clock and (not auto or not critical or pressuredCast or r.src~="attack"
               or not finite(e.spread) or e.eta-e.spread<=plan.slowFirst) then return end
            if rolling and (e.confirmed or r.clock or not (r.uncommitted or r.idleEnvelope)) then return end
            if not e.confirmed and r.uncommitted and r.src=="attack" and not r.clock then passive=passive+1 end
            if r.windup then
                -- Only after an independently observed loss. The target is
                -- unknown, so the timeline must survive BOTH cast and cancel.
                if not pressuredCast or not r.targetRisk or target then return end
                target=e
            elseif r.idleEnvelope then
                local id=r.sourceID
                if not id or excluded[id] then return end
                excluded[id]=true
                skipped=skipped+1
                if r.baseHits>0 and not (critical or pressuredCast) then
                    if not finite(r.baseEta) or r.baseEta<=plan.slowFirst+c.tick then return end
                    other[#other+1]={damage=r.baseHits,eta=r.baseEta,spread=c.tick,confirmed=false,kind="phys"}
                end
            elseif not e.confirmed and r.src~="attack" then return end
        end
        if c.castRisk and not target then return end
        if skipped==0 then
            local idle=auto and critical and recent and passive>0 and NPC.IsAttacking and not c.castRisk
            local cast=auto and target and x.hp<=target.damage and c.impact
            if not idle and not cast then return end
        end
        local omitted=0
        for _,e in ipairs(x.events) do
            local r=e.origin
            if critical and not c.impact and not target and recent and r.uncommitted and r.src=="attack"
               and e.eta<=plan.slowFirst and x.hp>e.damage and x.hp<=e.damage+state.margin()
               and x.regen>0 and x.hp>(D.observedLoss or 0)
               and c.now-D.lastHitAt<e.eta-.001 then
                state.recheckAt=c.now+c.tick
                return
            end
            if e==target then
                other[#other+1]={damage=e.damage,eta=e.eta,spread=c.tick,confirmed=false,kind=e.kind,origin=r}
            elseif e.confirmed or r.clock or not excluded[r.sourceID] and not ((critical or pressuredCast) and r.uncommitted and r.src=="attack") then
                other[#other+1]=e
            elseif r.src=="attack" then omitted=omitted+1 end
        end
        local test={}
        for k,v in pairs(x) do test[k]=v end
        test.events,test.heal=other,0
        local alt=D.solver.choose(test)
        if alt.action~="reset" or alt.delay~=0 or alt.useHeal or alt.floor<=0
           or alt.reason~="pressure" or alt.partial then return end
        -- Leave a large current pool alone once the last contact is stale.
        if x.hp>state.cycle.profile[4] and not c.impact and not target
           and c.now-D.lastHitAt>c.window+c.tick then return end
        alt.readyOnly,alt.idleReview,alt.castSource=skipped,true,target and target.origin.src
        alt.idleAttacks=omitted
        if rolling then alt.exchange="idle_defer" end
        return alt
    end
    -- A single unconfirmed peak is not sustained pressure.
    local function filterIdle(c,x,plan)
        if plan.action~="reset" or plan.reason~="pressure" or plan.readyOnly or plan.useHeal
           or x.burst or controls.limits:Get()~=0 or c.dotActive or c.impact or c.castRisk
           or c.recentImpact or c.openSwings>0 or c.syncedAttacks>0 or not D.lastHitAt
           or not D.recent or c.now>=D.recent or not D.observedLoss then return end
        local cancelled=c.cancelAt and D.lastHitAt<=c.cancelAt and c.now-c.cancelAt<=settings.ABUSE_RECOVER
        local repeatHit=D.prevHitAt and D.prevHitAt<D.lastHitAt and D.lastHitAt-D.prevHitAt<=c.horizon
        local rollover=D.completed and c.now>=D.completed.t and c.now-D.completed.t<=max(c.window,2*c.tick)
        if not cancelled and (repeatHit or rollover) and c.now-D.lastHitAt<=max(2*c.tick,x.frame)+.001 then
            for _,e in ipairs(x.events) do
                local r=e.origin
                if r and r.idleEnvelope then c.hasIdleSpell=true break end
            end
            return
        end
        if not cancelled and plan.hold<=0 and plan.floor>0 and c.now-D.lastHitAt>=c.tick-.001 then return end
        local speculative=false
        for _,e in ipairs(x.events) do
            local r=e.origin
            if e.confirmed or not r or r.clock or r.windup or r.kind=="dot" or r.flight then return end
            if r.kind=="hero" and r.src~="attack" then speculative=true end
        end
        -- After half the recovery the item should have replaced the HP
        -- we voluntarily dropped. Below that, delaying can cost a full step.
        if not cancelled and (not speculative or x.hp<=threshold(D.observedLoss,true)
           or x.hp<=state.cycle.profile[3]
           or plan.floor-plan.hold>=state.cycle.profile[1]) then return end
        plan.action,plan.reason,plan.delay="hold",cancelled and "cast_cancelled" or "uncommitted",c.tick
        plan.floor,plan.ending,plan.selected,plan.planned=plan.hold,plan.holdFinal,nil,nil
        state.recheckAt=c.now+c.tick
    end
    -- The peak on the panel is a warning. A voluntary OFF additionally
    -- spends real, immediately usable health. Recheck that cost against
    -- a live projectile, a confirmed burst or a hit crossing the last gain.
    -- This filter cannot suppress a lethal response, a heal, or a manual range.
    -- Re-evaluate the ordinary plan on the next sample. Do not retain
    -- any OFF, follow-up, or healing intent from the rejected option.
    local function keepHealth(p,c,reason,label)
        p.action,p.reason,p.delay="hold",reason,c.tick
        p.floor,p.ending,p.selected,p.planned=p.hold,p.holdFinal,nil,nil
        p.exchange=label
    end
    local function oneSafeFlight(c,x,p)
        if not c.impact or c.impact<=p.slowFirst or p.hold<=0 or c.uncertainTime
           or c.lateShot or x.shieldP+x.shieldM+x.shieldA>0
           or D.lastHitAt and c.now-D.lastHitAt<p.slowFirst then return false end
        local seen=false
        for _,e in ipairs(x.events) do
            local r=e.origin
            if e.confirmed then
                if seen or not r or not r.flight or not finite(e.eta)
                   or e.eta-(e.spread or 0)<=p.slowFirst then return false end
                seen=true
            elseif not r or r.clock or r.windup or not (r.uncommitted or r.idleEnvelope) then
                return false
            end
        end
        return seen
    end
    -- Repeated elective OFF after an entire recovery has elapsed. Require
    -- two new losses, no improvement in the simulated minimum, and no
    -- current shot. Never carry the previous trade into the next fight.
    local function staleExchange(c,s,x,p)
        if not p.idleReview or not D.completed or not D.prevHitAt or not D.lastHitAt
           or x.pairCost or p.hold<=0 or p.floor>p.hold or c.impact or c.lateShot
           or c.uncertainTime or x.shieldP+x.shieldM+x.shieldA>0 then return false end
        local ramp=settings.ABUSE_RECOVER
        local done=D.completed.t
        local gap,age=D.lastHitAt-D.prevHitAt,c.now-D.lastHitAt
        return D.prevHitAt>=done and c.now-done>ramp+.001 and c.now-done<=3*ramp+.001
            and gap>=p.slowFirst and gap<=c.horizon and age>=0 and age<c.horizon-.001
            and x.hp>=s.profile[1]+state.margin()*.5
            and (x.hp>=s.profile[2] or age>=c.tick-.001 or gap>=ramp-.001)
    end
    local function preservePool(c,s,x,p)
        if p.action~="reset" or p.reason~="pressure" or p.useHeal or x.burst or x.partial
           or controls.limits:Get()~=0 or c.armedHit or c.dotActive
           or c.dotUnknown or c.castRisk or c.castTail or c.syncedAttacks>0
           or c.unpricedUntil or c.scaled or c.contactUncertain or c.barrierUncertain
           or (c.future and c.future.count>0) then return end
        -- A same-tick spell receipt based only on HP may be followed by
        -- a separate projectile. Recheck once, but never block an urgent
        -- order, another launched hit, a real swing or manual control.
        if c.payment and not c.impact and c.openSwings==0 then
            return keepHealth(p,c,"await_contact","spell_receipt")
        end
        if c.openSwings>0 then
            -- One recent melee hit already came out of current HP. Do not
            -- spend over half the ramp on a distant unstarted follow-up.
            if c.openSwings==1 and not c.impact and not c.lateShot and not c.uncertainTime
               and x.hp>s.profile[3] and x.hp>c.openSum+state.margin() then
                keepHealth(p,c,"keep_pool","melee_reserve")
            end
            return
        end
        if x.hp>=s.profile[2] and oneSafeFlight(c,x,p) then
            return keepHealth(p,c,"keep_pool","single_flight")
        end
        if x.idleField and D.prevHitAt and x.hp>(D.observedLoss or 0) then
            -- Within one tick of the interval boundary, the contact may
            -- have arrived on either side of the sample. Only use that
            -- allowance when all primary attacks are idle and melee.
            local gap=D.lastHitAt-D.prevHitAt
            local cost=x.meleeOnly and min(s.profile[2],s.profile[1]+state.margin()) or s.profile[2]
            local eps=x.meleeOnly and c.tick or 0
            if x.hp>=cost and gap+eps>=p.slowFirst and gap<=c.horizon+eps
               and c.now-D.lastHitAt<c.horizon-.001 then
                return keepHealth(p,c,"contact_gap","protect_pool")
            end
        end
        if staleExchange(c,s,x,p) then return keepHealth(p,c,"keep_pool","settled") end
        if x.hp<=settings.THR_MIN then
            local age=D.lastHitAt and c.now-D.lastHitAt
            local interval=D.prevHitAt and D.lastHitAt and D.lastHitAt-D.prevHitAt
            local gap=D.completed and c.now-D.completed.t
            local loss=D.observedLoss or 0
            if not c.impact and age and age>=0 and interval and interval>0 and interval<=c.horizon then
                -- No extra hit is invented here. A second loss inside one
                -- recovery window is a reason to compare the cost of OFF
                -- against HP in hand. A new flight gets its normal solver.
                local fresh=gap and gap>=0 and gap<=max(2*c.tick,x.frame)+.001
                if not x.pairCost and interval<p.slowFirst and age<c.horizon-.001 and not fresh
                   and x.shieldP+x.shieldM+x.shieldA==0 and (D.burstLoss or 0)<x.hp
                   and loss>state.margin()*.5 and x.hp>=s.profile[1]+loss then
                    p.action,p.reason,p.delay="hold","contact_gap",c.tick
                    p.floor,p.ending,p.selected,p.planned=p.hold,p.holdFinal,nil,nil
                    p.exchange="keep_step"
                    return
                end
                -- A hold for a previous reset can itself become unsafe.
                -- Without a recent missile require a narrow measured margin.
                local near=interval<=p.slowFirst+.001
                local pad=state.margin()
                -- Do not join last cycle and current hit across an entire
                -- recovery. A hit before the previous order is also stale.
                local returning=gap and gap>=0 and interval<=settings.ABUSE_RECOVER+.001
                    and D.completed.span and D.prevHitAt>=D.completed.t-D.completed.span-.001
                    and D.prevHitAt<=D.completed.t+.001
                if (returning or (near and age<=c.window))
                   and ((c.recentImpact and (age>=c.tick-.001 or near) and x.hp<=loss+pad)
                     or (near and x.hp<=loss+min(pad,s.profile[1]*.5))) then
                    p.exchange="thin_pool"
                    return
                end
            end
            if (x.hp<s.profile[2] and p.first<settings.ABUSE_RECOVER/3)
               or c.impact or not gap or gap<=c.window or gap>3*settings.ABUSE_RECOVER
               or not D.prevHitAt or x.hp<=max(s.profile[1]+state.margin(),loss,D.burstLoss or 0) then return end
        elseif x.hp<=max(D.burstLoss or 0,x.poolBudget) then return end
        local edge=max(2*c.tick,x.frame)+.001
        local age=D.lastHitAt and c.now-D.lastHitAt
        if age and age>=0 and age<=edge then
            local fresh=D.completed and c.now>=D.completed.t and c.now-D.completed.t<=edge
            local repeatHit=D.prevHitAt and D.prevHitAt<D.lastHitAt and D.lastHitAt-D.prevHitAt<=c.horizon
            if p.floor>p.hold and (fresh or (D.observedLoss or 0)>=x.hp) then return end
            if fresh and repeatHit and age<=c.tick+.001 and x.hp+state.margin()<=s.profile[5] then return end
            if not repeatHit and p.hold<=0 and p.floor>0 and age>=c.tick-.001 then return end
        end
        p.action,p.reason,p.delay="hold","keep_pool",c.tick
        p.floor,p.ending,p.selected,p.planned=p.hold,p.holdFinal,nil,nil
    end
    function D.plan(c,status)
        local s=state.cycle
        if status~="ok" or D.pending or state.stopAfter or view.drive~=true or not s or s.badFrame
           or s.hp<=0 or s.hp>s.cap or type(s.on)~="boolean" or not finite(view.resetT)
           or c.life~=state.life or c.epoch~=state.epoch or c.seq~=state.seq then return end
        if c.now<(D.lock or -1e9) or c.now<(D.pauseUntil or -1e9) or D.holdOff then return end
        if D.lastOrder==c.tickId then return end
        D.blockUntil=nil
        D.lastDecision=c.now
        if c.need<=0 and not (D.recent and c.now<D.recent) and not c.recentImpact
           and not c.dotActive and not (c.future and c.future.count>0) then
            cadence.clearIntent()
            D.result=nil
            return
        end
        -- Do not repeatedly search the same blocked interval. The first
        -- unblocked sample must still run a fresh forecast immediately.
        if D.block=="stunned" and has(c.hero,"STUNNED") then
            D.blockUntil=c.now+.16
            state.recheckAt=c.now+c.tick
            D.result=nil
            return
        end
        local x=pack(c,s)
        D.correctClock(x,s)
        rapidLimit(c,s,x)
        x.reviewCause=nil
        attackReserve(c,s,x)
        x.poolBudget=poolBudget(c,s,x)
        if x.pairCost and x.pairCost>x.poolBudget then
            x.poolBudget=x.pairCost
            x.reviewCause="separate_attackers"
        end
        local candidate
        if controls.rescue:Get() and c.now>=(D.skipUntil or -1e9)
            and c.need>=s.hp and not c.dotUnknown then
            candidate=D.guard.heal(c.hero,c.now)
            if candidate then x.heal=candidate.amount end
        end
        local plan=D.solver.choose(x)
        plan=windupDecision(c,s,x,plan) or meleeAlternative(c,x,plan) or idleReview(c,x,plan) or plan
        if x.burst and plan.action=="reset" then plan.reason="recent_burst" end
        if c.future and c.future.count>0 then
            local ok,early=guard("long forecast",D.outlook.review,c,s,x,plan)
            if ok and early then plan=early end
            if c.future.recheck then state.recheckAt=c.now+c.tick end
        end
        plan.seedN,plan.seedAge=x.seedN,x.seedAge
        cadence.review(c,x,plan)
        settleMelee(c,s,x,plan)
        filterIdle(c,x,plan)
        if plan.action=="reset" and plan.reason=="pressure" and not plan.readyOnly and not plan.useHeal
           and controls.limits:Get()==0 and not x.burst and not c.dotActive and not c.castRisk
           and (c.impact or not c.hasIdleSpell) and x.hp>s.profile[4] and plan.hold>0 and plan.floor<plan.hold
           and c.openSwings==0 and c.syncedAttacks==0 then
            plan.action,plan.reason,plan.delay="hold","keep_reserve",c.tick
            plan.floor,plan.ending,plan.selected,plan.planned=plan.hold,plan.holdFinal,nil,nil
        end
        -- Two closely spaced hits may leave enough HP
        -- to withstand the next one. Don't discard this headroom for an
        -- uncommitted follow-up while the next possible hit fits in OFF.
        if plan.action=="reset" and plan.reason=="pressure" and not plan.useHeal
           and controls.limits:Get()==0 and D.prevHitAt and D.lastHitAt
           and not c.impact and not c.dotActive and not c.castRisk and not c.castTail
           -- Do not wait below the last confirmed two-hit loss.
           -- Two independently timed melee attackers have already exposed
           -- their next swings. Their interval is not a third attack.
           and c.openSwings==0 and c.syncedAttacks<=1 and not c.armedHit then
            local gap=D.lastHitAt-D.prevHitAt
            local close=gap>c.tick+.001 and gap<=settings.ABUSE_RECOVER/6+c.tick+.001
            if gap>0 and gap<=plan.first and x.hp<=s.profile[3] and not plan.idleReview then close=true end
            if gap>0 and gap<=plan.slowFirst and x.hp<=s.profile[3] and c.syncedAttacks>0 then close=true end
            if close and c.syncedAttacks>0 then
                -- Delay only if the early edge of every timed swing leaves
                -- room to take a fresh decision after the last interval.
                for _,e in ipairs(x.events) do
                    local r=e.origin
                    if not r or (not r.idleEnvelope and (not r.clock or not finite(e.eta)
                       or e.eta-(e.spread or 0)<=plan.slowFirst+gap+c.tick)) then close=false break end
                end
            end
            -- A pair of health changes alone is not a third attack. Keep
            -- the lower band available unless a recent flight also ended.
            local reserve=settings.THR_MIN
            if c.recentImpact and c.syncedAttacks==0 then
                reserve=min(reserve,s.profile[1]+state.margin())
            end
            -- Two losses inside the just-finished ramp may repeat before the
            -- next first HP step. If another hit fits, preserve those HP
            -- until this short window passes. A new launch bypasses it.
            local full=D.completed
            if full and c.syncedAttacks==0 and D.lastHitAt<=full.t+.001
               and full.span and D.prevHitAt>=full.t-full.span-.001 then
                reserve=0
            end
            if close and not x.pairCost and c.now-D.lastHitAt<=plan.slowFirst
               and x.hp>max(reserve,D.observedLoss or 0,D.burstLoss or 0) then
                plan.action,plan.reason,plan.delay="hold","contact_gap",c.tick
                plan.floor,plan.ending,plan.selected,plan.planned=plan.hold,plan.holdFinal,nil,nil
            end
        end
        -- A threshold remembered from an older burst can outlive every
        -- incoming attack. It is not a fresh reason to drop a healthy pool.
        if plan.action=="reset" and plan.reason=="pressure" and not plan.useHeal and not plan.readyOnly
           and controls.limits:Get()==0 and (#x.events==0 or (not c.hasIdleSpell and plan.hold>0 and c.openSwings==0
                and c.syncedAttacks==0 and not c.armedHit and not c.castRisk and c.readyCasts==0))
           and not x.burst and not x.partial
           and not c.castTail and not c.dotActive and not c.impact and not c.lateShot
           and not (c.future and c.future.count>0) and D.observedLoss
           and x.hp>threshold(max(D.observedLoss,D.burstLoss or 0),true) then
            local active=false
            for _,e in ipairs(x.events) do
                local r=e.origin
                if e.confirmed or not r or not (r.uncommitted or r.idleEnvelope) then active=true break end
            end
            if not active then
                plan.action,plan.reason,plan.delay="hold","past_peak",c.tick
                plan.floor,plan.ending,plan.selected,plan.planned=plan.hold,plan.holdFinal,nil,nil
            end
        end
        -- A fresh non-lethal hit can precede another projectile notification.
        -- Never delay an urgent start or a known threat. If we would give up
        -- more than two entire pulses, let the next two samples arrive first.
        if plan.action=="reset" and plan.reason=="pressure" and #x.events==0
           and D.lastHitAt and c.now>=D.lastHitAt
           and (not D.prevHitAt or D.lastHitAt-D.prevHitAt>settings.ABUSE_RECOVER) then
            local pair=s.profile[2]
            local ticks=(x.hp>pair+state.margin()) and 2 or 0
            local settle=D.lastHitAt+min(.067,c.tick*ticks)
            if c.now<settle-.001 then
                plan.action,plan.reason,plan.delay="hold","await_contact",settle-c.now
            end
        end
        preservePool(c,s,x,plan)
        if plan.action=="reset" and not plan.exchange then
            plan.exchange=x.reviewCause or (c.graceReview and "elapsed_contact" or nil)
        end
        D.result=plan
        c.choice=plan
        local trigger=plan.trigger or x.threshold
        local band=s.on and "reset" or "start"
        local key=state.debug and (plan.action.."/"..plan.reason.."/"..tostring(plan.useHeal).."/"..band.."/"..trigger.."/"..(plan.exchange or "-"))
        if state.debug and (key~=D.lastTrace or c.now>=(D.nextTrace or 0)) then
            D.lastTrace,D.nextTrace=key,c.now+.40
            trace("event=BA_PLAN seq=%d epoch=%d t=%.4f item=%s on=%s hp=%d T=%d band=%s reset_T=%d start_loss=%.1f hits=%d loss=%.1f regen=%.1f partial=%s hold=%.1f now=%.1f floor=%.1f delay_ms=%d first_ms=%d slow_ms=%d action=%s reason=%s use_heal=%s pulse_hp=%.1f pulse_ms=%d clock_n=%d adaptive=%s ready_only=%d fresh_melee=%d edge_ms=%d bash=%s/%s cast=%s idle_review=%s hp_match=%s pad_hp=%d radius=%d lower_ms=%d net_tick=%.1f idle_swings=%d pool_guard=2 review_hp=%d exchange_rev=3 exchange=%s mix_rev=2 pair_hp=%d",
                c.seq,c.epoch,c.now,state.form,tostring(s.on),s.hp,trigger,band,s.on and trigger or view.resetT,plan.startLoss or 0,#x.events,x.loss,x.regen,
                tostring(x.partial),plan.hold or -1,plan.now or -1,plan.floor or -1,ms(plan.delay),ms(plan.first),ms(plan.slowFirst),plan.action,plan.reason,tostring(plan.useHeal),
                plan.pulseAmount or 0,ms(plan.pulseAt),plan.clockN or 0,tostring(plan.calibrated==true),plan.readyOnly or 0,
                c.openSwings or 0,ms(c.openEdge),tostring(c.bashCount or "-"),tostring(c.bashNeed or "-"),tostring(plan.castSource or "-"),
                tostring(plan.idleReview==true),tostring(c.spent~=nil),state.margin(),state.radius(),ms(state.hold()),
                c.matchedNet or 0,plan.idleAttacks or 0,s.on and controls.limits:Get()==0 and math.floor(x.poolBudget) or -1,plan.exchange or "-",math.floor(x.pairCost or 0))
        end
        if plan.delay>0 or ((plan.reason=="wait_hit" or plan.reason=="no_window") and c.need>0) then
            state.recheckAt=c.now+c.tick
            return
        end
        if plan.action=="hold" and not plan.useHeal then return end
        if plan.action=="reset" and (s.ramp or s.profileUnknown or state.invalidWindow) then return end
        if plan.action=="start" and s.on or plan.action=="reset" and not s.on then return end
        if Entity.GetHealth(c.hero)~=s.hp or Entity.GetMaxHealth(c.hero)~=s.cap then
            state.dirty=true
            return
        end
        serial=serial+1
        local p={actor=c.hero,item=state.itemRef,life=state.life,index=state.formId,epoch=state.epoch,form=state.form,
            begin=c.now,last=c.now,action=plan.action,phase="prepare",id=serial,tries=0,trigger=trigger,
            cd=x.cd,size=x.size,base=s.cap-x.bonus,level=s.level,burst=x.burst,lead=plan.extended,
            heal=plan.useHeal and candidate or nil,
            ping=x.ping,tick=x.tick,pairAllowed=x.pair,unfit=x.partial or not finite(state.lastPing)}
        if p.unfit then p.reject="partial" end
        if plan.action=="hold" then
            if p.heal and useHeal(c.hero,p.heal,p) then D.lock=c.now+c.tick end
            return
        end
        p.lossBudget=c.need+max(0,x.loss*c.horizon)
        p.onlyShots=c.impact~=nil and not c.dotActive
        p.healUntil=c.now+min(c.horizon,max(c.tick*2,(c.firstLethalAt or c.latest or c.horizon)-(state.lastPing or 0)*.5))
        local kind=plan.action=="start" and "start" or "off"
        local ok,issued,why=pcall(send,p,kind)
        plan.order=p.issued and p.id or nil
        plan.dispatch=not ok and "error" or p.uncertain and "uncertain" or issued and "sent" or (why or "blocked")
        if not ok then
            if D.pending==p then p.uncertain=true return end
            issued,why=false,"preflight_error"
        end
        if not issued then
            D.blockUntil=c.now+.16
            if why~=D.block or c.now>=(D.blockAt or 0) then
                D.block,D.blockAt=why,c.now+.30
                event("BLOCK",why,p)
            end
            state.recheckAt=c.now+c.tick
        end
    end
end
local updater = (function()
	local K = {
		SCRIPT_TITLE = "Better Armlet",
		DB_KEY = "better_armlet",
		FINGERPRINT_KEY = "ba_group",
		ICON_PATH = "panorama/images/items/armlet_png.vtex_c",
		VERSION = "v" .. BUILD,
		DUP_GUARD_MIN_VER = { 2, 0, 1 },
		UPD_FILE = "better_armlet.lua",
		UPD_VER_FILE = "version_v2.txt",
		UPD_CHG_FILE = "changelog_v2.txt",
		UPD_MIN_BYTES = 100000,
		UPD_CHECK_SEC = 1800,
		UPD_MIRRORS = {
			{ name = "GitHub Raw", base = "https://raw.githubusercontent.com/Paradox-IQ/better_armlet/", bust = true },
			{ name = "jsDelivr GCore", base = "https://gcore.jsdelivr.net/gh/Paradox-IQ/better_armlet@", bust = false },
			{ name = "jsDelivr Fastly", base = "https://fastly.jsdelivr.net/gh/Paradox-IQ/better_armlet@", bust = false },
			{ name = "jsDelivr CDN", base = "https://cdn.jsdelivr.net/gh/Paradox-IQ/better_armlet@", bust = false },
		},
		CHANGELOG = {
			ru = {
				"Улучшены адаптивный автопорог и повторный сброс для Armlet и Berserker's Sabatons на всех героях; в ручном режиме добавлен отдельный диапазон первого включения",
				"Улучшена обработка одновременных атак нескольких противников, ближних и дальних замахов, летящих снарядов и резкого изменения скорости атак",
				"Снижено число преждевременных и лишних переключений, улучшена работа при неполных данных о входящем уроне и возврат предмета после контроля",
				"Добавлено встроенное автообновление через 4 зеркала (режимы Спрашивать, Авто, Выкл) с карточкой Что нового и общим стеком карточек",
				"Ручные проверка, скачивание и перезагрузка работают прямо в демо-режиме и в матче; перезагрузка ждёт завершения активного сброса",
				"Безопасная замена файла с проверенной резервной копией и защитой от дубликатов; ветка 2.x использует version_v2.txt и changelog_v2.txt без влияния на 1.x",
			},
			en = {
				"Improved adaptive auto threshold and repeated resets for Armlet and Berserker's Sabatons across all heroes; added optional separate first-activation limits in Custom mode",
				"Improved handling of simultaneous multi-attacker hits, melee and ranged swings, incoming projectiles, and sudden enemy attack-speed changes",
				"Reduced premature and unnecessary toggles, improved handling of incomplete damage events, and added recovery after crowd control",
				"Added a built-in 4-mirror auto-updater (Ask, Auto, Off modes) with a What's New card and shared update card stacking",
				"Manual check, download, and reload controls work in demo mode and in matches; in-match reload waits for any active toggle reset to finish",
				"Safe file replacement with verified backup and duplicate guard; 2.x updates use version_v2.txt and changelog_v2.txt without affecting legacy 1.x",
			},
		},
		CHANGELOG_HISTORY = {
			{
				ver = "v2.0.1",
				ru = {
					"Улучшены адаптивный автопорог и повторный сброс для Armlet и Berserker's Sabatons на всех героях; в ручном режиме добавлен отдельный диапазон первого включения",
					"Улучшена обработка одновременных атак нескольких противников, ближних и дальних замахов, летящих снарядов и резкого изменения скорости атак",
					"Снижено число преждевременных и лишних переключений, улучшена работа при неполных данных о входящем уроне и возврат предмета после контроля",
					"Добавлено встроенное автообновление через 4 зеркала (режимы Спрашивать, Авто, Выкл) с карточкой Что нового и общим стеком карточек",
					"Ручные проверка, скачивание и перезагрузка работают прямо в демо-режиме и в матче; перезагрузка ждёт завершения активного сброса",
					"Безопасная замена файла с проверенной резервной копией и защитой от дубликатов; ветка 2.x использует version_v2.txt и changelog_v2.txt без влияния на 1.x",
				},
				en = {
					"Improved adaptive auto threshold and repeated resets for Armlet and Berserker's Sabatons across all heroes; added optional separate first-activation limits in Custom mode",
					"Improved handling of simultaneous multi-attacker hits, melee and ranged swings, incoming projectiles, and sudden enemy attack-speed changes",
					"Reduced premature and unnecessary toggles, improved handling of incomplete damage events, and added recovery after crowd control",
					"Added a built-in 4-mirror auto-updater (Ask, Auto, Off modes) with a What's New card and shared update card stacking",
					"Manual check, download, and reload controls work in demo mode and in matches; in-match reload waits for any active toggle reset to finish",
					"Safe file replacement with verified backup and duplicate guard; 2.x updates use version_v2.txt and changelog_v2.txt without affecting legacy 1.x",
				},
			},
			{
				ver = "v2.0.0",
				ru = {
					"Собственный контроллер объединяет автопорог и переключение Armlet и Sabatons",
					"Разделены первое включение и повторный сброс; добавлен дальний прогноз и парный сброс",
					"Добавлены кнопка Abuse On / Off на иконке предмета и отдельная горячая клавиша",
				},
				en = {
					"Standalone controller combines auto threshold and toggling for Armlet and Sabatons",
					"Separated first activation from resets; added look-ahead evaluation and paired toggles",
					"Added an Abuse On / Off button on the item icon and an optional toggle hotkey",
				},
			},
		},
	}

	local HINT_KEY = {
		staged = "ba_upd_hint_staged",
		deferred = "ba_upd_hint_deferred",
		failed = "ba_upd_hint_failed",
		reload = "ba_upd_hint_reload",
	}

	local function clk_now()
		if os and type(os.clock) == "function" then
			local ok, v = pcall(os.clock)
			if ok and finite(v) then return v end
		end
		return state.clock or 0
	end

	local function epoch_now(clk)
		if os and type(os.time) == "function" then
			local ok, v = pcall(os.time)
			if ok and finite(v) then return math.floor(v) end
		end
		return math.floor(clk or clk_now())
	end

	local u = {
		st = "idle",
		latest = nil,
		err = nil,
		start_clock = clk_now(),
		busy_since = 0,
		next_tick = 0,
		last_tick = 0,
		first = true,
		reload_at = nil,
		reload_reason = nil,
		reload_wait = false,
		reload_wait_since = nil,
		ready_id = nil,
		pending_reload = false,
		notified = nil,
		auto_shown = nil,
		last_lang = nil,
		last_mode = nil,
		checked_latest = false,
		dup_warn = nil,
		conflict = false,
		layout_cache = nil,
		card_open = false,
		card_manual = false,
		card_mode = "whatsnew",
		card_opened_at = 0,
		card_generation = 0,
		card_rect = nil,
		btns = {},
		mouse_down = false,
		pressed = nil,
		request_manual = false,
		request_mode = nil,
		remote_notes = nil,
		post_checked = false,
		scroll = 0,
		max_scroll = 0,
		sb_rect = nil,
		sb_drag = nil,
		req_id = 0,
		_dl_hb_at = 0,
		_stack_db_at = 0,
		_stack_db_h = 0,
		_stack_op_ep = 0,
	}
	state.upd = u

	local inventory = nil
	local R = {
		font_b = nil,
		font_n = nil,
		imgs = {},
		tsz_cache = {},
		tsz_count = 0,
		accent = nil,
		accent_at = -1,
	}

	local function escape_pat(s)
		return (tostring(s or ""):gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
	end

	local function parse_ver(s)
		local t = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
		local a, b, c = t:match("^v?(%d+)%.(%d+)%.(%d+)$")
		if not a or #a > 9 or #b > 9 or #c > 9 then
			return nil
		end
		return { tonumber(a), tonumber(b), tonumber(c) }
	end

	local function ver_cmp(va, vb)
		if not va or not vb then return nil end
		for i = 1, 3 do
			if va[i] < vb[i] then return -1 end
			if va[i] > vb[i] then return 1 end
		end
		return 0
	end

	local function path_safe(path)
		if type(path) ~= "string" or path == "" then
			return false
		end
		if path:find("..", 1, true) then
			return false
		end
		for i = 1, #path do
			local b = path:byte(i)
			if b < 32 or b == 127 then
				return false
			end
		end
		return true
	end

	local function strip_bom(s)
		if type(s) == "string" and s:sub(1, 3) == "\239\187\191" then
			return s:sub(4)
		end
		return s
	end

	local function read_file(path)
		if not path_safe(path) or not io or type(io.open) ~= "function" then
			return nil
		end
		local ok, f = pcall(io.open, path, "rb")
		if not ok or not f then
			return nil
		end
		local ok_r, data = pcall(function() return f:read("*a") end)
		pcall(function() f:close() end)
		if not ok_r then return nil end
		return data
	end

	local function write_file(path, content, permitted)
		if not path_safe(path) or type(content) ~= "string" or #content == 0
			or not io or type(io.open) ~= "function" then
			return false, "path"
		end
		local function allowed()
			return not permitted or permitted()
		end
		if not allowed() then return false, "cancelled" end
		local orig = read_file(path)
		local has_orig = orig ~= nil and #orig > 0
		local bak, tmp = path .. ".backup", path .. ".tmp"
		local bak_ok = false
		if has_orig then
			local ok_ob, fb = pcall(io.open, bak, "wb")
			if ok_ob and fb then
				local ok_bw, res_bw = pcall(function() return fb:write(orig) end)
				local ok_bf, res_bf = pcall(function() return fb:flush() end)
				local ok_bc, res_bc = pcall(function() return fb:close() end)
				if ok_bw and res_bw and ok_bf and res_bf ~= false and ok_bc and res_bc ~= false
					and read_file(bak) == orig then
					bak_ok = true
				end
			end
		end
		local has_rm = os and type(os.remove) == "function"
		local has_rn = os and type(os.rename) == "function"
		local tmp_ok = false
		if not allowed() then return false, "cancelled" end
		local ok_ot, ft = pcall(io.open, tmp, "wb")
		if ok_ot and ft then
			local ok_tw, res_tw = pcall(function() return ft:write(content) end)
			local ok_tf, res_tf = pcall(function() return ft:flush() end)
			local ok_tc, res_tc = pcall(function() return ft:close() end)
			if ok_tw and res_tw and ok_tf and res_tf ~= false and ok_tc and res_tc ~= false
				and read_file(tmp) == content then
				tmp_ok = true
			end
		end
		if not tmp_ok then
			if has_rm then pcall(os.remove, tmp) end
			return false, "write"
		end
		if has_rn and allowed() then
			local ok_ren, res_ren = pcall(os.rename, tmp, path)
			if ok_ren and res_ren and read_file(path) == content then
				return true
			end
		end
		if has_orig and (not bak_ok or read_file(bak) ~= orig) then
			if read_file(path) == orig and read_file(tmp) == content then
				return false, "staged"
			end
			return false, "replace"
		end
		if not allowed() then return false, "cancelled" end
		if has_rm and has_rn then
			pcall(os.remove, path)
			local ok_ren, res_ren = pcall(os.rename, tmp, path)
			if ok_ren and res_ren and read_file(path) == content then
				return true
			end
		end
		if allowed() then
			local ok_ow, fw = pcall(io.open, path, "wb")
			if ok_ow and fw then
				local ok_fw, res_fw = pcall(function() return fw:write(content) end)
				local ok_ff, res_ff = pcall(function() return fw:flush() end)
				local ok_fc, res_fc = pcall(function() return fw:close() end)
				if ok_fw and res_fw and ok_ff and res_ff ~= false and ok_fc and res_fc ~= false
					and read_file(path) == content then
					if has_rm then pcall(os.remove, tmp) end
					return true
				end
			end
		end
		if has_orig and read_file(path) ~= orig then
			local restored = false
			if bak_ok and has_rn then
				local ok_r, res_r = pcall(os.rename, bak, path)
				restored = ok_r and res_r == true and read_file(path) == orig
			end
			if not restored then
				local ok_or, fr = pcall(io.open, path, "wb")
				if ok_or and fr then
					pcall(function() fr:write(orig) end)
					pcall(function() fr:flush() end)
					pcall(function() fr:close() end)
				end
			end
		end
		if has_orig and read_file(path) == orig and read_file(tmp) == content then
			return false, "staged"
		end
		return false, "replace"
	end

	local function extract_build(text)
		return text:match('^%s*local%s+BUILD%s*=%s*"([^"]+)"') or text:match('\r?\n%s*local%s+BUILD%s*=%s*"([^"]+)"')
	end

	local function validate_script(body, target_ver)
		if type(body) ~= "string" or #body < K.UPD_MIN_BYTES then
			return false, "size"
		end
		body = strip_bom(body)
		if body:find("^%s*<") then
			return false, "html"
		end
		local rv = extract_build(body)
		local rv_t = parse_ver(rv)
		local tv_t = parse_ver(target_ver)
		if not rv_t or not tv_t or ver_cmp(rv_t, tv_t) ~= 0 then
			return false, "version_mismatch"
		end
		if body:match('\n%s*DB_KEY%s*=%s*"([^"]+)"') ~= K.DB_KEY
			or body:match('\n%s*UPD_FILE%s*=%s*"([^"]+)"') ~= K.UPD_FILE
			or not body:find(K.FINGERPRINT_KEY, 1, true)
			or not body:find("function%s+script%.OnUpdate%s*%(")
			or not body:find("return%s+script%s*$") then
			return false, "package_mismatch"
		end
		if type(load) == "function" then
			local ok, chunk = pcall(load, body, K.DB_KEY .. "_upd", "t")
			if not ok or type(chunk) ~= "function" then
				return false, "compile_failed"
			end
		end
		return true
	end

	local function kv_get(key, def)
		if type(db) == "userdata" or type(db) == "table" then
			local ok, v = pcall(function() return db[K.DB_KEY .. "_" .. key] end)
			if ok and v == "" then return def end
			if ok and v ~= nil then return v end
		end
		local ok, cv = pcall(legacy_value, "ReadString", K.DB_KEY, key, "")
		if ok and cv ~= nil and cv ~= "" then return cv end
		return def
	end

	local function kv_set(key, val)
		val = val == nil and "" or val
		if type(db) == "userdata" or type(db) == "table" then
			local ok, saved = pcall(function()
				db[K.DB_KEY .. "_" .. key] = val
				return db[K.DB_KEY .. "_" .. key]
			end)
			if ok and saved == val then return end
		end
		pcall(legacy_value, "WriteString", K.DB_KEY, key, tostring(val))
	end

	local function can_open(path)
		if not path_safe(path) or not io or type(io.open) ~= "function" then
			return false
		end
		local ok, f = pcall(io.open, path, "rb")
		if not ok or not f then
			return false
		end
		pcall(function() f:close() end)
		return true
	end

	local function scripts_dir()
		if can_open("scripts/" .. K.UPD_FILE) or can_open("debug.log") or can_open("gui.json") then
			return "scripts", "."
		end
		local dir = ""
		if Engine and type(Engine.GetCheatDirectory) == "function" then
			local ok, v = pcall(Engine.GetCheatDirectory)
			if ok then dir = tostring(v or ""):gsub("\\", "/"):gsub("/+$", "") end
		end
		if path_safe(dir) then
			return dir .. "/scripts", dir
		end
		return nil, nil
	end

	local function is_browser_dup_name(fname)
		local low = tostring(fname or ""):lower()
		local canon_low = K.UPD_FILE:lower()
		if low == "" or low == canon_low then
			return false
		end
		local stem = canon_low:gsub("%.lua$", "")
		local esc = escape_pat(stem)
		if low:match("^" .. esc .. "%s*%(%d+%)") then
			return true
		end
		if low:match("^" .. esc .. "[_%-]%d+%.lua$") then
			return true
		end
		if low:match("^" .. esc .. "%s*%-") then
			return true
		end
		return false
	end

	local function read_log_scripts(cheat_dir)
		local out = {}
		if not cheat_dir or not io or type(io.open) ~= "function" then
			return out
		end
		local log_path = (cheat_dir == "." or cheat_dir == "") and "debug.log" or (cheat_dir .. "/debug.log")
		if not path_safe(log_path) then
			return out
		end
		local ok, f = pcall(io.open, log_path, "rb")
		if not ok or not f then
			return out
		end
		local txt = nil
		if type(f.seek) == "function" then
			local ok_s, sz = pcall(function() return f:seek("end") end)
			if ok_s and type(sz) == "number" then
				pcall(function() f:seek("set", math.max(0, sz - 65536)) end)
				local ok_r, part = pcall(function() return f:read(65536) end)
				if ok_r then txt = part end
			end
		end
		if not txt then
			local ok_r, full = pcall(function() return f:read("*a") end)
			if ok_r then txt = full end
		end
		pcall(function() f:close() end)
		if type(txt) ~= "string" or #txt == 0 then
			return out
		end
		local last_pos = nil
		local from = 1
		while true do
			local p = txt:find("loaded userscripts:", from, true)
			if not p then break end
			last_pos = p + 19
			from = last_pos
		end
		if not last_pos then
			return out
		end
		local chunk = txt:sub(last_pos)
		local started = false
		for raw in chunk:gmatch("([^\r\n]*)[\r\n]?") do
			local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
			if line == "" then
				if started then break end
			else
				local ok_name = line:find("%.lua$") and (not line:find('[/\\:%*%?"<>|]')) and (not line:find("..", 1, true)) and path_safe(line)
				if not ok_name then
					if started then break end
				else
					started = true
					out[#out + 1] = line
				end
			end
		end
		return out
	end

	local function inspect_file(path, fname)
		if not path_safe(path) or not io or type(io.open) ~= "function" then
			return nil
		end
		local ok, f = pcall(io.open, path, "rb")
		if not ok or not f then
			return nil
		end
		local sz, head_txt, tail_txt = nil, nil, nil
		if type(f.seek) == "function" then
			local ok_s, len = pcall(function() return f:seek("end") end)
			if ok_s and type(len) == "number" then
				sz = len
				if sz < K.UPD_MIN_BYTES then
					pcall(function() f:close() end)
					return nil
				end
				pcall(function() f:seek("set", 0) end)
				local ok_h, h = pcall(function() return f:read(math.min(sz, 1048576)) end)
				pcall(function() f:seek("set", math.max(0, sz - 128)) end)
				local ok_t, t = pcall(function() return f:read(128) end)
				if ok_h and ok_t then head_txt, tail_txt = h, t end
			end
		end
		if not head_txt then
			local ok_r, full = pcall(function() return f:read("*a") end)
			if ok_r and type(full) == "string" then
				head_txt = full
				tail_txt = full:sub(-128)
				sz = #full
			end
		end
		pcall(function() f:close() end)
		if type(head_txt) ~= "string" or #head_txt < K.UPD_MIN_BYTES or type(tail_txt) ~= "string" then
			return nil
		end
		if not head_txt:find(K.FINGERPRINT_KEY, 1, true) then
			return nil
		end
		local ver = extract_build(head_txt)
		local is_v201 = head_txt:find('DB_KEY%s*=%s*"' .. escape_pat(K.DB_KEY) .. '"') ~= nil
		local is_v200 = ver == "2.0.0"
			and head_txt:find(K.SCRIPT_TITLE, 1, true) ~= nil
			and head_txt:find("ba_rescue", 1, true) ~= nil
		if not is_v201 and not is_v200 then
			return nil
		end
		if not tail_txt:find("return%s+script%s*$") then
			return nil
		end
		local ver_t = parse_ver(ver) or { 0, 0, 0 }
		return {
			name = fname,
			path = path,
			size = sz,
			ver = ver and ("v" .. ver) or "v0.0.0",
			legacy = is_v200 and not is_v201,
			ver_t = ver_t,
			is_canon = (fname:lower() == K.UPD_FILE:lower()),
		}
	end

	local function scan_files(include_log)
		local sdir, cdir = scripts_dir()
		if not sdir then
			return {}
		end
		local cands, seen = {}, {}
		local function add_cand(nm)
			if type(nm) ~= "string" or nm == "" then return end
			local low = nm:lower()
			if not seen[low] then
				seen[low] = true
				cands[#cands + 1] = nm
			end
		end
		if include_log and cdir then
			local logged = read_log_scripts(cdir)
			for i = 1, #logged do
				add_cand(logged[i])
			end
		end
		local stem = K.UPD_FILE:gsub("%.lua$", "")
		add_cand(K.UPD_FILE)
		add_cand("Better Armlet.lua")
		for i = 1, 25 do
			add_cand(stem .. " (" .. tostring(i) .. ").lua")
		end
		for i = 1, 15 do
			add_cand(stem .. "(" .. tostring(i) .. ").lua")
			add_cand(stem .. "_" .. tostring(i) .. ".lua")
			add_cand(stem .. "-" .. tostring(i) .. ".lua")
		end
		add_cand(stem .. " (1) (1).lua")
		add_cand(stem .. " (2) (1).lua")
		add_cand(stem .. " - Copy.lua")
		local found = {}
		for i = 1, #cands do
			local nm = cands[i]
			local rec = inspect_file(sdir .. "/" .. nm, nm)
			if rec then
				found[#found + 1] = rec
			end
		end
		return found
	end

	local function script_path()
		local sdir = scripts_dir()
		if debug and type(debug.getinfo) == "function" then
			local ok, info = pcall(debug.getinfo, 1, "S")
			local src = ok and info and info.source
			if type(src) == "string" and src:sub(1, 1) == "@" then
				local cand = src:sub(2):gsub("\\", "/")
				local base = cand:match("([^/]+)$")
				if cand ~= "" and cand:find("%.lua$") and base and not is_browser_dup_name(base) then
					if sdir and read_file(sdir .. "/" .. base) ~= nil then
						return sdir .. "/" .. base
					end
					if read_file(cand) ~= nil then
						return cand
					end
				end
			end
		end
		local files = scan_files(true)
		if #files == 1 and not is_browser_dup_name(files[1].name) then
			return files[1].path
		end
		if sdir then
			return sdir .. "/" .. K.UPD_FILE
		end
		return nil
	end

	local function upd_mode()
		if ui_upd.mode and type(ui_upd.mode.Get) == "function" then
			local ok, v = pcall(function() return ui_upd.mode:Get() end)
			if ok and finite(v) then return v end
		end
		return 0
	end

	local function in_lobby()
		if drive.pending ~= nil then return false end
		if not Engine or type(Engine.IsInGame) ~= "function" then return false end
		local ok, playing = pcall(Engine.IsInGame)
		return ok and playing == false
	end

	local function upd_hint(key)
		local lkey = HINT_KEY[key]
		if lkey and Render and type(Render.CenteredNotification) == "function" then
			pcall(Render.CenteredNotification, translate(lkey), 7.0)
		end
	end

	local function consolidate_files(force)
		if not force and inventory and inventory.checked then
			return inventory.removed or 0, inventory.locked or 0, false
		end
		local sdir = scripts_dir()
		if not sdir then
			return 0, 0, false
		end
		local files = scan_files(true)
		if #files <= 1 then
			inventory = { files = files, extras = 0, conflict = false, removed = 0, locked = 0, checked = true }
			return 0, 0, false
		end
		local canon = nil
		local had_prefix_old = false
		for i = 1, #files do
			local f = files[i]
			if f.is_canon then canon = f end
			if K.DUP_GUARD_MIN_VER and ver_cmp(f.ver_t, K.DUP_GUARD_MIN_VER) < 0 then
				had_prefix_old = true
			end
		end
		local cb = canon and strip_bom(read_file(canon.path)) or nil
		local canon_ok = cb ~= nil and validate_script(cb, canon.ver) == true
		if not canon_ok then
			for i = 1, #files do
				local f = files[i]
				if Log and type(Log.Write) == "function" then
					pcall(Log.Write, "[" .. K.SCRIPT_TITLE .. "] Conflicting script copy kept: " .. f.name .. " (" .. f.ver .. ")")
				end
			end
			inventory = { files = files, extras = #files, conflict = true, removed = 0, locked = #files, checked = true }
			return 0, #files, false
		end
		local canon_low = canon.path:lower()
		local canon_name_low = K.UPD_FILE:lower()
		if not force and upd_mode() == 2 then
			local diff_n, ident_n = 0, 0
			for i = 1, #files do
				local f = files[i]
				if f.path:lower() ~= canon_low and (f.name or ""):lower() ~= canon_name_low and not f.is_canon then
					local fb = strip_bom(read_file(f.path))
					if fb ~= nil and fb == cb then
						ident_n = ident_n + 1
					else
						diff_n = diff_n + 1
						if Log and type(Log.Write) == "function" then
							pcall(Log.Write, "[" .. K.SCRIPT_TITLE .. "] Kept differing script copy: " .. f.name .. " (" .. f.ver .. ")")
						end
					end
				end
			end
			inventory = { files = files, extras = diff_n + ident_n, conflict = (diff_n > 0), removed = 0, locked = diff_n, checked = true }
			return 0, diff_n, false
		end
		local removed, locked = 0, 0
		for i = 1, #files do
			local f = files[i]
			if f.path:lower() ~= canon_low and (f.name or ""):lower() ~= canon_name_low and not f.is_canon then
				local fb = strip_bom(read_file(f.path))
				if fb ~= nil and fb == cb and strip_bom(read_file(canon.path)) == cb then
					if path_safe(f.path) and os and type(os.remove) == "function" then
						pcall(os.remove, f.path)
					end
					if read_file(f.path) == nil then
						removed = removed + 1
						if Log and type(Log.Write) == "function" then
							pcall(Log.Write, "[" .. K.SCRIPT_TITLE .. "] Removed duplicate script: " .. f.name .. " (" .. f.ver .. ")")
						end
					else
						locked = locked + 1
						if Log and type(Log.Write) == "function" then
							pcall(Log.Write, "[" .. K.SCRIPT_TITLE .. "] Failed to remove duplicate script: " .. f.name)
						end
					end
				else
					locked = locked + 1
					if Log and type(Log.Write) == "function" then
						pcall(Log.Write, "[" .. K.SCRIPT_TITLE .. "] Kept differing script copy: " .. f.name .. " (" .. f.ver .. ")")
					end
				end
			end
		end
		local need_reload = (removed > 0 and had_prefix_old)
		inventory = { files = files, extras = locked, conflict = (locked > 0), removed = removed, locked = locked, checked = true }
		return removed, locked, need_reload
	end

	local function refresh_ui()
		if not ui_upd.status then
			return
		end
		local st = u.st
		local cur = K.VERSION
		local lat = u.latest or cur
		local mode = upd_mode()
		local text = cur
		if u.conflict then
			text = string.format(translate("ba_upd_st_conflict"), cur)
		elseif (u.dup_warn or 0) > 0 then
			text = string.format(translate("ba_upd_st_dup"), cur, u.dup_warn)
		elseif u.checked_latest then
			text = string.format(translate("ba_upd_st_idle"), cur)
		elseif mode == 2 then
			text = string.format(translate("ba_upd_st_off"), cur)
		end
		if st == "checking" then
			text = string.format(translate("ba_upd_st_checking"), cur)
		elseif st == "downloading" then
			text = string.format(translate("ba_upd_st_downloading"), lat)
		elseif st == "avail" then
			text = string.format(translate("ba_upd_st_avail"), lat)
		elseif st == "ready" then
			text = string.format(translate("ba_upd_st_ready"), lat)
		elseif st == "err" then
			text = string.format(translate("ba_upd_st_err"), cur)
		elseif st == "staged" then
			text = translate("ba_upd_st_staged")
		elseif st == "deferred" then
			text = translate("ba_upd_st_deferred")
		elseif st == "nowrite" then
			text = translate("ba_upd_st_failed")
		end
		u.last_lang = localization.GetLanguage()
		u.last_mode = mode
		ui_upd.status:ForceLocalization(text)
		ui_upd.status:Name(text)
		if ui_upd.reload then
			ui_upd.reload:Visible(u.pending_reload == true)
		end
	end

	local function mirror_url(mirror, ref, file)
		local url = mirror.base .. ref .. "/" .. file
		if mirror.bust and ref == "main" then
			url = url .. "?t=" .. tostring(epoch_now())
		end
		return url
	end

	local function fetch_urls(urls, idx, timeout_sec, validate_fn, on_done, is_stale_fn)
		if is_stale_fn and is_stale_fn() then return end
		if not HTTP or type(HTTP.Request) ~= "function" then
			on_done(false, "no_http")
			return
		end
		local url = urls[idx]
		if not url then
			on_done(false, "no_url")
			return
		end
		local completed = false
		local ran, sent = pcall(HTTP.Request, "GET", url, { timeout = timeout_sec or 8, headers = { ["User-Agent"] = "Umbrella-" .. K.DB_KEY } }, function(res)
			if completed then return end
			completed = true
			if is_stale_fn and is_stale_fn() then return end
			local body = res and res.response or nil
			local ok = res and tonumber(res.code) == 200 and type(body) == "string" and #body > 0
			local rejection
			if ok and validate_fn then
				local checked, valid_ok, why = pcall(validate_fn, body)
				ok = checked and valid_ok == true
				if not ok then rejection = checked and why or "validation_failed" end
			end
			if ok then
				on_done(true, body)
				return
			end
			if idx < #urls then
				fetch_urls(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
			else
				local err = res and (res.error_message or tostring(res.code or "err")) or "err"
				on_done(false, rejection or err)
			end
		end, K.DB_KEY .. "_upd_" .. tostring(idx))
		if not completed and (not ran or sent == false) then
			completed = true
			if idx < #urls then
				fetch_urls(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
			else
				on_done(false, "send_fail")
			end
		end
	end

	local function parse_changelog(body, target_ver)
		if type(body) ~= "string" or #body == 0 then
			return nil
		end
		local ru_list, en_list = {}, {}
		local tgt_v = parse_ver(target_ver)
		local in_target = false
		local matched_any = false
		local seen_header = false
		local cur_lang = nil
		for raw in body:gmatch("[^\r\n]+") do
			local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
			local hdr = line:match("^%[(.-)%]$")
			if hdr then
				seen_header = true
				local hv = parse_ver(hdr)
				if tgt_v and hv and ver_cmp(hv, tgt_v) == 0 then
					in_target = true
					matched_any = true
					cur_lang = nil
				elseif not tgt_v and not matched_any then
					in_target = true
					matched_any = true
					cur_lang = nil
				elseif in_target then
					break
				end
			elseif in_target or not seen_header then
				local low = line:lower()
				if low == "ru:" then
					cur_lang = "ru"
				elseif low == "en:" then
					cur_lang = "en"
				elseif cur_lang and (line:sub(1, 1) == "-" or line:sub(1, 1) == "*") then
					local item = line:sub(2):gsub("^%s+", ""):gsub("%s+$", "")
					if item ~= "" then
						local dst = (cur_lang == "ru") and ru_list or en_list
						if #dst < 6 then
							dst[#dst + 1] = item
						end
					end
				end
			end
		end
		if #ru_list == 0 and #en_list == 0 then
			return nil
		end
		if #ru_list == 0 then ru_list = en_list end
		if #en_list == 0 then en_list = ru_list end
		return { ru = ru_list, en = en_list }
	end

	local function fetch_changelog(target_ver, on_done, is_stale_fn)
		local urls = {}
		for _, m in ipairs(K.UPD_MIRRORS) do
			urls[#urls + 1] = mirror_url(m, target_ver, K.UPD_CHG_FILE)
		end
		for _, m in ipairs(K.UPD_MIRRORS) do
			urls[#urls + 1] = mirror_url(m, "main", K.UPD_CHG_FILE)
		end
		fetch_urls(urls, 1, 6, function(body)
			return type(body) == "string" and #body > 0 and not body:find("^%s*<")
		end, function(ok, body)
			if ok then
				on_done(parse_changelog(body, target_ver))
			else
				on_done(nil)
			end
		end, is_stale_fn)
	end

	local function dl_mark(active)
		local has_db = (type(db) == "userdata" or type(db) == "table")
		if not has_db then return end
		local k = "__better_dl_" .. K.DB_KEY
		if active then
			local now_ep = epoch_now()
			pcall(function()
				db[k] = tostring(now_ep)
				local idx_s = db["__better_uc_ids"]
				if type(idx_s) ~= "string" or idx_s == "" then
					db["__better_uc_ids"] = K.DB_KEY
				elseif not (("," .. idx_s .. ","):find("," .. K.DB_KEY .. ",", 1, true)) then
					db["__better_uc_ids"] = idx_s .. "," .. K.DB_KEY
				end
			end)
		else
			pcall(function()
				if db[k] ~= nil then db[k] = nil end
			end)
		end
	end

	local function any_other_downloading()
		local has_db = (type(db) == "userdata" or type(db) == "table")
		if not has_db then return false end
		local now_ep = epoch_now()
		local ids = { "invoker_pro", "tinker_pro", "arc_pro", "chen_pro", "meepo_pro", "techies_pro", "rubick_pro", "armlet_pro" }
		local ok_idx, idx_s = pcall(function() return db["__better_uc_ids"] end)
		if ok_idx and type(idx_s) == "string" and idx_s ~= "" then
			for tok in idx_s:gmatch("[^,]+") do
				if tok ~= "" then
					ids[#ids + 1] = tok
				end
			end
		end
		local seen = {}
		for i = 1, #ids do
			local id = ids[i]
			if id ~= K.DB_KEY and not seen[id] then
				seen[id] = true
				local ok_r, raw = pcall(function() return db["__better_dl_" .. id] end)
				local ts = ok_r and tonumber(raw) or nil
				if ts and math.abs(now_ep - ts) <= 15 then
					return true
				elseif ts and math.abs(now_ep - ts) > 30 then
					pcall(function() db["__better_dl_" .. id] = nil end)
				end
			end
		end
		return false
	end

	local function stack_clear()
		if type(_G) == "table" then
			local reg = _G.__better_upd_cards
			if type(reg) == "table" and reg[K.DB_KEY] ~= nil then
				reg[K.DB_KEY] = nil
			end
		end
		local has_db = (type(db) == "userdata" or type(db) == "table")
		if has_db and (u._stack_db_at ~= 0) then
			pcall(function()
				if db["__better_uc_" .. K.DB_KEY] ~= nil then
					db["__better_uc_" .. K.DB_KEY] = nil
				end
			end)
		end
		u._stack_db_at = 0
		u._stack_db_h = 0
		u._stack_op_ep = 0
	end

	local function stack_collect(clk)
		local out, seen = {}, {}
		local now_ep = epoch_now(clk)
		local has_db = (type(db) == "userdata" or type(db) == "table")
		if has_db then
			local ids = { "invoker_pro", "tinker_pro", "arc_pro", "chen_pro", "meepo_pro", "techies_pro", "rubick_pro", "armlet_pro", K.DB_KEY }
			local ok_idx, idx_s = pcall(function() return db["__better_uc_ids"] end)
			if ok_idx and type(idx_s) == "string" and idx_s ~= "" then
				for tok in idx_s:gmatch("[^,]+") do
					if tok ~= "" then
						ids[#ids + 1] = tok
					end
				end
			end
			for i = 1, #ids do
				local id = ids[i]
				if not seen[id] then
					local ok_r, raw = pcall(function() return db["__better_uc_" .. id] end)
					if ok_r and type(raw) == "string" and raw ~= "" then
						local hs, os_s, ts_s = raw:match("^(%d+)|([%d%.]+)|(%d+)$")
						local h_v, op_v, ts_v = tonumber(hs), tonumber(os_s), tonumber(ts_s)
						if h_v and op_v and ts_v and math.abs(now_ep - ts_v) <= 3 then
							seen[id] = true
							out[#out + 1] = { id = id, h = h_v, opened_at = op_v }
						elseif ts_v and math.abs(now_ep - ts_v) > 8 then
							pcall(function() db["__better_uc_" .. id] = nil end)
						end
					end
				end
			end
		end
		local reg = type(_G) == "table" and _G.__better_upd_cards or nil
		if type(reg) == "table" then
			for k, v in pairs(reg) do
				if type(v) == "table" and (clk - (v.ts or 0)) <= 0.45 then
					if not seen[v.id] then
						seen[v.id] = true
						out[#out + 1] = { id = v.id, h = v.h or 260, opened_at = v.opened_at or 0 }
					end
				else
					reg[k] = nil
				end
			end
		end
		table.sort(out, function(a, b)
			if a.opened_at ~= b.opened_at then
				return (a.opened_at or 0) < (b.opened_at or 0)
			end
			return tostring(a.id) < tostring(b.id)
		end)
		return out
	end

	local function stack_pos(w, h, scr, clk)
		local now_ep = epoch_now(clk)
		local op_ep = u._stack_op_ep
		if not op_ep or op_ep <= 0 then
			op_ep = now_ep
			u._stack_op_ep = op_ep
		end
		if type(_G) == "table" then
			if type(_G.__better_upd_cards) ~= "table" then
				_G.__better_upd_cards = {}
			end
			_G.__better_upd_cards[K.DB_KEY] = { id = K.DB_KEY, w = w, h = h, opened_at = op_ep, ts = clk }
		end
		local has_db = (type(db) == "userdata" or type(db) == "table")
		if has_db then
			local h_i = math.floor(h)
			if (clk - (u._stack_db_at or 0)) >= 0.45 or u._stack_db_h ~= h_i then
				pcall(function()
					if (u._stack_db_at or 0) == 0 then
						local idx_s = db["__better_uc_ids"]
						local cur_i = (type(idx_s) == "string") and idx_s or ""
						if not ("," .. cur_i .. ","):find("," .. K.DB_KEY .. ",", 1, true) then
							db["__better_uc_ids"] = (cur_i == "") and K.DB_KEY or (cur_i .. "," .. K.DB_KEY)
						end
					end
					u._stack_db_at = clk
					u._stack_db_h = h_i
					db["__better_uc_" .. K.DB_KEY] = string.format("%d|%.2f|%d", h_i, op_ep, now_ep)
				end)
			end
		end
		local list = stack_collect(clk)
		if #list == 0 then
			return math.max(12, math.floor(scr.x - w - 20)), 64
		end
		local col = 0
		local y_cur = 64
		for i = 1, #list do
			local it = list[i]
			if it.id == K.DB_KEY then
				if y_cur > 64 and (y_cur + h) > (scr.y - 24) then
					col = col + 1
					y_cur = 64
				end
				break
			end
			local ih = it.h or 260
			if y_cur > 64 and (y_cur + ih) > (scr.y - 24) then
				col = col + 1
				y_cur = 64
			end
			y_cur = y_cur + ih + 12
		end
		local px = math.max(12, math.floor(scr.x - w - 20 - col * (w + 14)))
		return px, y_cur
	end

	local function is_top_card(clk)
		local list = stack_collect(clk)
		if #list == 0 then return true end
		return list[#list].id == K.DB_KEY
	end

	local function open_card(mode, manual)
		if not manual and not in_lobby() then return end
		u.card_generation = (u.card_generation or 0) + 1
		u.card_open, u.card_manual = true, manual == true
		u.card_mode = mode or "whatsnew"
		u.card_opened_at = clk_now()
		u.pressed, u.card_rect, u.btns = nil, nil, {}
		u.scroll = 0
		u.max_scroll = 0
		u.sb_rect = nil
		u.sb_drag = nil
	end

	local function stop_upd(st, reason, hint)
		u.req_id = u.req_id + 1
		if u.st == "downloading" then dl_mark(false) end
		u.st, u.err, u.request_mode, u.reload_at = st, reason, nil, nil
		u.pressed = nil
		if reason and Log and type(Log.Write) == "function" then
			pcall(Log.Write, "[" .. K.SCRIPT_TITLE .. "] update " .. st .. " " .. tostring(reason))
		end
		refresh_ui()
		if hint then upd_hint(hint) end
	end

	local function schedule_reload(reason, delay)
		u.pending_reload = true
		u.ready_id = u.req_id
		u.reload_reason = reason
		u.reload_at = delay and (clk_now() + delay) or nil
		u.reload_wait = false
		refresh_ui()
	end

	local function mode_changed()
		if not updGuard.owner() then return end
		local mode = upd_mode()
		if u.pending_reload and ((u.reload_reason ~= "dedup" and mode ~= 1) or (u.reload_reason == "dedup" and mode == 2)) then
			u.reload_at, u.pressed = nil, nil
			refresh_ui()
		elseif u.request_mode ~= nil and not u.request_manual and mode ~= u.request_mode then
			if not u.card_manual then
				u.card_open = false
				stack_clear()
			end
			stop_upd(u.pending_reload and "ready" or "idle", "mode_changed")
		else
			if mode ~= 1 and u.reload_reason ~= "dedup" then u.reload_at = nil end
			refresh_ui()
		end
	end

	local function req_valid(id)
		if id ~= u.req_id or not updGuard.owner() then return false end
		if not u.request_manual and (upd_mode() ~= u.request_mode or u.request_mode == 2) then
			mode_changed()
			return false
		end
		if not u.request_manual and not in_lobby() then
			stop_upd("deferred", "not_lobby", nil)
			return false
		end
		return true
	end

	local function install(target_ver, manual)
		local mode = upd_mode()
		if not updGuard.owner() or u.pending_reload or u.st == "downloading" then return end
		if not manual and mode ~= 1 then return end
		local target = parse_ver(target_ver)
		if not target or target_ver ~= u.latest or ver_cmp(target, parse_ver(K.VERSION)) <= 0 then return end
		if not manual and not in_lobby() then
			stop_upd("deferred", "not_lobby", nil)
			return
		end
		local path = script_path()
		if not path then
			stop_upd("nowrite", "no_scripts_dir", "failed")
			return
		end
		u.req_id = u.req_id + 1
		local my_id = u.req_id
		u.request_manual, u.request_mode = manual == true, mode
		u.st, u.err, u.busy_since = "downloading", nil, clk_now()
		u._dl_hb_at = u.busy_since
		dl_mark(true)
		refresh_ui()
		local urls = {}
		for _, m in ipairs(K.UPD_MIRRORS) do
			urls[#urls + 1] = mirror_url(m, target_ver, K.UPD_FILE)
		end
		local function permitted()
			return req_valid(my_id) and u.st == "downloading" and u.latest == target_ver
		end
		fetch_urls(urls, 1, 15, function(body)
			return validate_script(body, target_ver)
		end, function(ok, body)
			if not permitted() then return end
			if not ok then
				stop_upd("err", body or "download", "failed")
				return
			end
			body = strip_bom(body)
			local target_path = path
			local orig_bytes = strip_bom(read_file(target_path))
			local ran, wrote, why = pcall(write_file, target_path, body, permitted)
			local verified = ran and wrote == true and read_file(target_path) == body
			if not verified and permitted() and not (ran and why == "staged") then
				local fname = (target_path and target_path:match("([^/]+)$")) or K.UPD_FILE
				local rel_path = "scripts/" .. fname
				if rel_path ~= target_path and path_safe(rel_path) then
					local rel_before = read_file(rel_path)
					local ran2, wrote2, why2 = pcall(write_file, rel_path, body, permitted)
					if ran2 and wrote2 == true and read_file(rel_path) == body then
						local after_target = read_file(target_path)
						if after_target == body or (after_target == nil and orig_bytes == nil) then
							path = rel_path
							verified = true
						else
							local restored = false
							if rel_before == nil then
								if path_safe(rel_path) and os and type(os.remove) == "function" then
									pcall(os.remove, rel_path)
									restored = read_file(rel_path) == nil
								end
							elseif path_safe(rel_path) and os and type(os.rename) == "function"
								and read_file(rel_path .. ".backup") == rel_before then
								if os and type(os.remove) == "function" then
									local ok_r, res_r = pcall(os.rename, rel_path .. ".backup", rel_path)
									if not (ok_r and res_r) then
										pcall(os.remove, rel_path)
										ok_r, res_r = pcall(os.rename, rel_path .. ".backup", rel_path)
									end
									restored = ok_r and res_r == true and read_file(rel_path) == rel_before
								end
							end
							if not restored and rel_before ~= nil and path_safe(rel_path) and io and type(io.open) == "function" then
								local ok_or, fr = pcall(io.open, rel_path, "wb")
								if ok_or and fr then
									local ok_w, res_w = pcall(function() return fr:write(rel_before) end)
									local ok_f, res_f = pcall(function() return fr:flush() end)
									local ok_c, res_c = pcall(function() return fr:close() end)
									restored = ok_w and res_w ~= nil and ok_f and res_f ~= false and ok_c and res_c ~= false
										and read_file(rel_path) == rel_before
								end
							end
							if not restored and Log and type(Log.Write) == "function" then
								pcall(Log.Write, "[" .. K.SCRIPT_TITLE .. "] Failed to roll back fallback copy: " .. rel_path)
							end
							if path_safe(rel_path .. ".tmp") and os and type(os.remove) == "function" then
								pcall(os.remove, rel_path .. ".tmp")
							end
							ran, wrote, why = true, false, "path_mismatch"
						end
					elseif ran2 and why2 == "staged" then
						ran, wrote, why = ran2, wrote2, why2
					end
				end
			end
			if my_id ~= u.req_id or not updGuard.owner() then return end
			if not verified then
				local staged = ran and why == "staged"
				stop_upd(staged and "staged" or "nowrite", tostring(ran and why or wrote),
					staged and "staged" or "failed")
				return
			end
			local path_low = path:lower()
			local kept_name_low = (path:match("([^/]+)$") or K.UPD_FILE):lower()
			local all_files = scan_files(true)
			for i = 1, #all_files do
				local f = all_files[i]
				if f.path:lower() ~= path_low and (f.name or ""):lower() ~= kept_name_low and not f.is_canon then
					local fb = strip_bom(read_file(f.path))
					if fb ~= nil and (fb == body or (orig_bytes ~= nil and fb == orig_bytes)) then
						if path_safe(f.path) and os and type(os.remove) == "function" then
							pcall(os.remove, f.path)
						end
						if read_file(f.path) == nil and Log and type(Log.Write) == "function" then
							pcall(Log.Write, "[" .. K.SCRIPT_TITLE .. "] Cleaned duplicate after update: " .. f.name)
						end
					elseif Log and type(Log.Write) == "function" then
						pcall(Log.Write, "[" .. K.SCRIPT_TITLE .. "] Kept differing script copy after update: " .. f.name .. " (" .. f.ver .. ")")
					end
				end
			end
			dl_mark(false)
			inventory = nil
			kv_set("upd_post_ver", target_ver)
			u.st = "ready"
			local auto = not manual and upd_mode() == 1 and in_lobby()
			if u.card_open then u.card_mode = "ready" end
			schedule_reload("update", auto and 1.5 or nil)
			if Render and type(Render.CenteredNotification) == "function" then
				local key = auto and "ba_upd_toast_ready" or "ba_upd_toast_ready_manual"
				pcall(Render.CenteredNotification, string.format(translate(key), target_ver), 5.0)
			end
		end, function() return not permitted() end)
	end

	local function reload(manual)
		if not updGuard.owner() or not u.pending_reload or u.ready_id ~= u.req_id then return end
		if not manual then
			if u.reload_reason == "dedup" then
				if upd_mode() == 2 then
					u.reload_at = nil
					return
				end
			elseif u.request_manual or u.request_mode ~= 1 or upd_mode() ~= 1 then
				u.reload_at = nil
				return
			end
		end
		if not manual then
			if not in_lobby() or any_other_downloading() then
				u.reload_at = clk_now() + 1.0
				return
			end
		elseif any_other_downloading() then
			u.reload_at = nil
			upd_hint("deferred")
			return
		end
		if manual and drive.pending ~= nil then
			u.reload_wait = true
			u.reload_wait_since = clk_now()
			upd_hint("deferred")
			refresh_ui()
			return
		end
		if u.reload_reason == "dedup" and os and type(os.time) == "function" then
			local now_ts = epoch_now()
			if now_ts > 0 then kv_set("dup_reload_at", now_ts) end
		end
		local prev_reason = u.reload_reason
		u.reload_at, u.pending_reload, u.card_open = nil, false, false
		u.ready_id, u.reload_reason, u.reload_wait = nil, nil, false
		stack_clear()
		refresh_ui()
		local ok, result = false, false
		if Engine and type(Engine.ReloadScriptSystem) == "function" then
			ok, result = pcall(Engine.ReloadScriptSystem)
		end
		if (not ok or result == false) and updGuard.owner() then
			u.pending_reload, u.ready_id, u.reload_reason = true, u.req_id, prev_reason
			u.reload_at, u.reload_wait = nil, false
			upd_hint("reload")
			refresh_ui()
		end
	end

	local function dedup_on_load(force)
		if not updGuard.owner() then return end
		updGuard.loaded()
		local removed, locked, need_reload = consolidate_files(force)
		local warn_n = (inventory and inventory.extras or locked) or 0
		u.dup_warn = (warn_n > 0) and warn_n or nil
		u.conflict = (locked > 0)
		if locked > 0 and Render and type(Render.CenteredNotification) == "function" then
			pcall(Render.CenteredNotification, string.format(translate("ba_upd_toast_dedup_lock"), locked), 9.0)
		end
		if removed > 0 then
			if need_reload then
				kv_set("dup_cleaned", tostring(removed))
				local now_ts = epoch_now()
				local last_ts = tonumber(kv_get("dup_reload_at", 0)) or 0
				if now_ts == 0 or (now_ts - last_ts) >= 60 then
					schedule_reload("dedup", upd_mode() ~= 2 and 1.0 or nil)
				elseif Render and type(Render.CenteredNotification) == "function" then
					pcall(Render.CenteredNotification, string.format(translate("ba_upd_toast_dedup"), removed), 7.0)
				end
			elseif Render and type(Render.CenteredNotification) == "function" then
				pcall(Render.CenteredNotification, string.format(translate("ba_upd_toast_dedup"), removed), 7.0)
			end
		end
		local prev_cleaned = tonumber(kv_get("dup_cleaned", "")) or 0
		if prev_cleaned > 0 and not (u.pending_reload and u.reload_reason == "dedup") then
			kv_set("dup_cleaned", nil)
			if Render and type(Render.CenteredNotification) == "function" then
				pcall(Render.CenteredNotification, string.format(translate("ba_upd_toast_dedup"), prev_cleaned), 7.0)
			end
		end
	end

	local function check(manual)
		local mode = upd_mode()
		if not updGuard.owner() or u.st == "downloading" or u.st == "checking" or u.pending_reload then return end
		if not manual and not in_lobby() then return end
		if not manual and (mode == 2 or u.st == "staged") then return end
		if type(K.UPD_MIRRORS) ~= "table" or #K.UPD_MIRRORS == 0 then return end
		if manual and (u.dup_warn or u.st == "nowrite") then dedup_on_load(true) end
		if u.pending_reload then return end
		u.req_id = u.req_id + 1
		local my_id = u.req_id
		u.request_manual, u.request_mode = manual == true, mode
		u.st, u.err, u.busy_since, u.checked_latest = "checking", nil, clk_now(), false
		if u.card_mode == "avail" then
			u.card_open, u.pressed = false, nil
			stack_clear()
		end
		refresh_ui()
		local urls = {}
		for _, m in ipairs(K.UPD_MIRRORS) do
			urls[#urls + 1] = mirror_url(m, "main", K.UPD_VER_FILE)
		end
		local function stale() return not req_valid(my_id) end
		fetch_urls(urls, 1, 6, function(body)
			return parse_ver(body) ~= nil and not body:find("<")
		end, function(ok, body)
			if stale() or u.st ~= "checking" then return end
			local rv_t = ok and parse_ver(body)
			local cv_t = parse_ver(K.VERSION)
			if not rv_t or not cv_t then
				stop_upd("err", body or "version", manual and "failed" or nil)
				return
			end
			local rv = string.format("v%d.%d.%d", rv_t[1], rv_t[2], rv_t[3])
			if ver_cmp(rv_t, cv_t) <= 0 then
				u.checked_latest, u.st, u.latest = true, "idle", nil
				refresh_ui()
				if manual and Render and type(Render.CenteredNotification) == "function" then
					pcall(Render.CenteredNotification, string.format(translate("ba_upd_toast_latest"), K.VERSION), 4.0)
				end
				return
			end
			local function skipped()
				return not manual and mode == 0 and rv == tostring(kv_get("upd_skip_ver", ""))
			end
			if skipped() then
				u.st, u.latest = "idle", nil
				refresh_ui()
				return
			end
			u.latest, u.remote_notes = rv, nil
			if not manual and mode == 1 then
				install(rv, false)
				return
			end
			u.st = "avail"
			refresh_ui()
			fetch_changelog(rv, function(notes)
				if stale() or skipped() or u.st ~= "avail" then return end
				u.remote_notes = notes
				if manual or u.auto_shown ~= rv then
					u.auto_shown = rv
					open_card("avail", manual)
				elseif u.notified ~= rv then
					u.notified = rv
					if Render and type(Render.CenteredNotification) == "function" then
						pcall(Render.CenteredNotification, string.format(translate("ba_upd_toast_avail"), rv), 6.0)
					end
				end
			end, stale)
		end, stale)
	end

	local function ensure_render()
		if not R.font_b or R.font_b == 0 then
			local flag = Enum.FontCreate and Enum.FontCreate.FONTFLAG_ANTIALIAS or 0
			local bold_w = Enum.FontWeight and Enum.FontWeight.BOLD or 700
			local norm_w = Enum.FontWeight and Enum.FontWeight.NORMAL or 400
			local fb = Render.LoadFont("Inter", flag, bold_w)
			if not fb or fb == 0 then fb = Render.LoadFont("Segoe UI", flag, bold_w) end
			local fn = Render.LoadFont("Inter", flag, norm_w)
			if not fn or fn == 0 then fn = Render.LoadFont("Segoe UI", flag, norm_w) end
			R.font_b, R.font_n = fb, fn
		end
	end

	local function img(path)
		if not path or not Render.LoadImage then return nil end
		local h = R.imgs[path]
		if h == nil then
			h = Render.LoadImage(path)
			R.imgs[path] = h
		end
		return h
	end

	local function text_size(font, sz, txt)
		local k = (font == R.font_b and "b:" or "n:") .. tostring(sz) .. ":" .. tostring(txt)
		local v = R.tsz_cache[k]
		if v then return v end
		if R.tsz_count > 512 then
			R.tsz_cache = {}
			R.tsz_count = 0
		end
		v = Render.TextSize(font, sz, txt)
		R.tsz_cache[k] = v
		R.tsz_count = R.tsz_count + 1
		return v
	end

	local function primary_color(clk)
		if R.accent and clk - R.accent_at < 0.5 then
			return R.accent
		end
		R.accent_at = clk
		if Menu and Menu.Style then
			local ok, c = pcall(Menu.Style, "primary")
			if ok and c then
				R.accent = c
				return c
			end
		end
		R.accent = Color(255, 78, 165, 255)
		return R.accent
	end

	local function wrap_lines(font, fsz, text, max_w)
		local lines = {}
		local cur = ""
		for word in tostring(text or ""):gmatch("%S+") do
			local cand = (cur == "") and word or (cur .. " " .. word)
			if cur ~= "" and Render.TextSize(font, fsz, cand).x > max_w then
				lines[#lines + 1] = cur
				cur = word
			else
				cur = cand
			end
		end
		if cur ~= "" then lines[#lines + 1] = cur end
		if #lines == 0 then lines[1] = "" end
		return lines
	end

	local function notes_for_card()
		local is_ru = (localization.GetLanguage() == "ru")
		if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
			if u.remote_notes then
				local list = is_ru and u.remote_notes.ru or u.remote_notes.en
				if list and #list > 0 then return list end
			end
			return { translate("ba_upd_card_fallback") }
		end
		local local_list = is_ru and K.CHANGELOG.ru or K.CHANGELOG.en
		if local_list and #local_list > 0 then return local_list end
		return K.CHANGELOG.en or { translate("ba_upd_card_fallback") }
	end

	local function sections_for_card()
		if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
			return { { ver = tostring(u.latest or K.VERSION), items = notes_for_card() } }
		end
		local is_ru = (localization.GetLanguage() == "ru")
		local hist = K.CHANGELOG_HISTORY
		if type(hist) == "table" and #hist > 0 then
			local out = {}
			for i = 1, #hist do
				local e = hist[i]
				local list = (is_ru and e.ru or e.en) or e.en
				if list and #list > 0 then
					out[#out + 1] = { ver = e.ver, items = list }
				end
			end
			if #out > 0 then return out end
		end
		return { { ver = K.VERSION, items = notes_for_card() } }
	end

	local function get_layout(text_w)
		local lang = localization.GetLanguage()
		local c = u.layout_cache
		if c
			and c.mode == u.card_mode
			and c.latest == u.latest
			and c.notes == u.remote_notes
			and c.lang == lang
			and c.text_w == text_w
			and c.font_n == R.font_n
			and c.font_b == R.font_b
		then
			return c
		end
		local sections = sections_for_card()
		local multi_ver = (#sections > 1)
		local wrapped_secs = {}
		local y = 0
		for s_i = 1, #sections do
			local sec = sections[s_i]
			local s_items = sec.items or {}
			local sy0 = y
			local v_lbl = tostring(sec.ver or "")
			local vpw = 0
			if multi_ver then
				vpw = Render.TextSize(R.font_b, 11, v_lbl).x + 12
				y = y + 24
			end
			local w_bullets = {}
			for b_i = 1, #s_items do
				local lines = wrap_lines(R.font_n, 13, s_items[b_i], text_w)
				local bh = #lines * 17
				local by0 = y
				w_bullets[#w_bullets + 1] = { lines = lines, bh = bh, y0 = by0, y1 = by0 + bh }
				y = y + bh + 6
			end
			if multi_ver and s_i < #sections then
				y = y + 8
			end
			wrapped_secs[#wrapped_secs + 1] = { ver = v_lbl, vpw = vpw, y0 = sy0, y1 = y, bullets = w_bullets }
		end
		c = {
			mode = u.card_mode,
			latest = u.latest,
			notes = u.remote_notes,
			lang = lang,
			text_w = text_w,
			font_n = R.font_n,
			font_b = R.font_b,
			multi_ver = multi_ver,
			content_h = y,
			sections = wrapped_secs,
		}
		u.layout_cache = c
		return c
	end

	local function draw_btn(id, bx, by, bw, bh, label, accent_fill, e, ac)
		local hov = Input.IsCursorInRect(bx, by, bw, bh)
		u.btns[#u.btns + 1] = { id = id, x = bx, y = by, w = bw, h = bh }
		local bg, bdr, txt
		if accent_fill == "primary" then
			local boost = hov and 18 or 0
			bg = Color(math.min(255, ac.r + boost), math.min(255, ac.g + boost), math.min(255, ac.b + boost), math.floor((hov and 245 or 220) * e))
			bdr = Color(math.min(255, ac.r + 25), math.min(255, ac.g + 25), math.min(255, ac.b + 25), math.floor(235 * e))
			txt = Color(255, 255, 255, math.floor(255 * e))
		elseif accent_fill == "soft" then
			bg = Color(255, 255, 255, math.floor((hov and 26 or 14) * e))
			bdr = Color(255, 255, 255, math.floor((hov and 48 or 24) * e))
			txt = Color(230, 234, 242, math.floor(245 * e))
		else
			bg = Color(255, 255, 255, math.floor((hov and 16 or 6) * e))
			bdr = Color(255, 255, 255, math.floor((hov and 30 or 12) * e))
			txt = Color(175, 182, 196, math.floor((hov and 245 or 200) * e))
		end
		Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), bg, 6, Enum.DrawFlags.RoundCornersAll)
		Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), bdr, 6, Enum.DrawFlags.RoundCornersAll, 1)
		local tsz = text_size(R.font_b, 12, label)
		Render.Text(R.font_b, 12, label, Vec2(bx + math.floor((bw - tsz.x) * 0.5), by + math.floor((bh - tsz.y) * 0.5)), txt)
	end

	local function draw_card()
		if not u.card_open then
			stack_clear()
			if u.card_rect ~= nil then
				u.card_rect = nil
				u.btns = {}
				u.sb_rect = nil
				u.sb_drag = nil
			end
			return
		end
		if (not u.card_manual or u.card_mode == "done") and not in_lobby() then
			u.card_open = false
			u.pressed = nil
			stack_clear()
			u.card_rect = nil
			u.btns = {}
			u.sb_rect = nil
			u.sb_drag = nil
			return
		end
		ensure_render()
		local scr = Render.ScreenSize()
		if not scr or scr.x < 1 or scr.y < 1 then return end
		local clk = clk_now()
		local ac = primary_color(clk)
		local t = clamp((clk - (u.card_opened_at or clk)) / 0.18, 0, 1)
		local inv_t = 1 - t
		local e = 1 - inv_t * inv_t * inv_t

		local w = 368
		local pad = 16
		local text_w = w - pad * 2 - 26
		local layout = get_layout(text_w)
		local wrapped_secs = layout.sections
		local multi_ver = layout.multi_ver
		local content_h = layout.content_h
		local max_view_h = math.max(150, math.min(310, math.floor(scr.y * 0.42)))
		local view_h = math.min(content_h, max_view_h)
		u.max_scroll = math.max(0, content_h - view_h)
		u.scroll = clamp(u.scroll or 0, 0, u.max_scroll)

		local is_dl = (u.st == "downloading")
		local is_ready = u.pending_reload == true
		local is_avail = u.card_mode == "avail" and not is_ready and u.st ~= "staged"
		local failure_key = (u.st == "staged" and "ba_upd_st_staged")
			or (u.st == "deferred" and "ba_upd_st_deferred")
			or ((u.st == "nowrite" or u.st == "err") and "ba_upd_st_failed")
		local extra_h = (is_dl or is_ready or failure_key) and 28 or 0
		local header_h = 46
		local footer_h = 30
		local h = pad + header_h + 10 + view_h + extra_h + 10 + footer_h + pad

		local px_s, py_s = stack_pos(w, h, scr, clk)
		local px = px_s
		local py = math.floor(py_s + (1 - e) * 8)
		u.card_rect = { x = px, y = py, w = w, h = h }
		u.btns = {}

		Render.FilledRect(Vec2(px - 2, py + 3), Vec2(px + w + 2, py + h + 5), Color(0, 0, 0, math.floor(110 * e)), 12, Enum.DrawFlags.RoundCornersAll)
		Render.FilledRect(Vec2(px, py), Vec2(px + w, py + h), Color(15, 16, 20, math.floor(244 * e)), 10, Enum.DrawFlags.RoundCornersAll)
		Render.Rect(Vec2(px, py), Vec2(px + w, py + h), Color(255, 255, 255, math.floor(26 * e)), 10, Enum.DrawFlags.RoundCornersAll, 1)

		local ih = img(K.ICON_PATH)
		local ix = px + pad
		local iy = py + pad + 2
		if type(ih) == "number" and ih > 0 and Render.Image then
			Render.Image(ih, Vec2(ix, iy), Vec2(24, 24), Color(255, 255, 255, math.floor(255 * e)), 5, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
		end

		local tx = ix + 34
		Render.Text(R.font_b, 14, translate("ba_upd_card_title"), Vec2(tx, py + pad - 1), Color(242, 244, 248, math.floor(255 * e)))
		local sub_key = "ba_upd_card_sub_cur"
		if u.card_mode == "done" or is_ready then
			sub_key = "ba_upd_card_sub_done"
		elseif is_avail then
			sub_key = "ba_upd_card_sub_avail"
		end
		Render.Text(R.font_n, 12, translate(sub_key), Vec2(tx, py + pad + 17), Color(158, 165, 178, math.floor(230 * e)))

		local pill_text = K.VERSION
		local pill_col = Color(ac.r, ac.g, ac.b, math.floor(225 * e))
		local pill_bg = Color(ac.r, ac.g, ac.b, math.floor(38 * e))
		if is_avail or is_dl then
			pill_text = K.VERSION .. " -> " .. tostring(u.latest or K.VERSION)
		elseif is_ready or u.card_mode == "done" then
			pill_text = tostring(u.latest or K.VERSION)
			pill_col = Color(94, 224, 140, math.floor(245 * e))
			pill_bg = Color(94, 224, 140, math.floor(36 * e))
		end
		local psz = text_size(R.font_b, 11, pill_text)
		local pw = psz.x + 14
		local ph = 20
		local cx = px + w - pad - 20
		local cy = py + pad + 1
		local pbx = cx - pw - 8
		local pby = cy + 1
		Render.FilledRect(Vec2(pbx, pby), Vec2(pbx + pw, pby + ph), pill_bg, 5, Enum.DrawFlags.RoundCornersAll)
		Render.Text(R.font_b, 11, pill_text, Vec2(pbx + 7, pby + 3), pill_col)

		local xhov = Input.IsCursorInRect(cx, cy, 20, 20)
		u.btns[#u.btns + 1] = { id = "close", x = cx, y = cy, w = 20, h = 20 }
		Render.FilledRect(Vec2(cx, cy), Vec2(cx + 20, cy + 20), Color(255, 255, 255, math.floor((xhov and 30 or 12) * e)), 5, Enum.DrawFlags.RoundCornersAll)
		Render.Text(R.font_b, 11, "X", Vec2(cx + 6, cy + 3), Color(210, 215, 224, math.floor((xhov and 255 or 200) * e)))

		local div_y = py + pad + header_h
		Render.FilledRect(Vec2(px + pad, div_y), Vec2(px + w - pad, div_y + 1), Color(255, 255, 255, math.floor(16 * e)))

		local body_top = div_y + 10
		local body_bot = body_top + view_h
		if (u.max_scroll or 0) > 0 and content_h > 0 then
			local trk_x = px + w - 12
			local trk_y0 = body_top + 2
			local trk_h = math.max(24, view_h - 4)
			local th_h = math.max(24, math.floor(trk_h * (view_h / content_h)))
			local travel = math.max(1, trk_h - th_h)
			if u.sb_drag then
				if Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
					local _, cur_my = Input.GetCursorPos()
					local new_ty = clamp(cur_my - (u.sb_drag.grab or 0), trk_y0, trk_y0 + travel)
					u.scroll = clamp(((new_ty - trk_y0) / travel) * u.max_scroll, 0, u.max_scroll)
				else
					u.sb_drag = nil
				end
			end
			local th_y = trk_y0 + math.floor(travel * ((u.scroll or 0) / u.max_scroll))
			u.sb_rect = {
				x = trk_x - 8,
				y = trk_y0 - 4,
				w = 20,
				h = trk_h + 8,
				trk_x = trk_x,
				trk_y0 = trk_y0,
				trk_h = trk_h,
				th_y = th_y,
				th_h = th_h,
				travel = travel,
			}
		else
			u.sb_rect = nil
			u.sb_drag = nil
		end
		local scroll_px = math.floor(u.scroll or 0)
		local base_y = body_top - scroll_px
		local vis_top = scroll_px - 24
		local vis_bot = scroll_px + view_h + 24
		local col_cur_bg = Color(ac.r, ac.g, ac.b, math.floor(38 * e))
		local col_cur_fg = Color(ac.r, ac.g, ac.b, math.floor(240 * e))
		local col_old_bg = Color(255, 255, 255, math.floor(16 * e))
		local col_old_fg = Color(175, 182, 196, math.floor(225 * e))
		local col_rule = Color(255, 255, 255, math.floor(14 * e))
		local col_dot = Color(ac.r, ac.g, ac.b, math.floor(235 * e))
		local col_txt = Color(224, 228, 236, math.floor(245 * e))
		local clipped = Render.PushClip and Render.PopClip
		if clipped then Render.PushClip(Vec2(px + pad, body_top), Vec2(px + w - pad, body_bot), false) end
		for s_i = 1, #wrapped_secs do
			local sec = wrapped_secs[s_i]
			if sec.y0 > vis_bot then break end
			if sec.y1 >= vis_top then
				if multi_ver then
					local sy = base_y + sec.y0
					if sy + 20 >= body_top and sy <= body_bot then
						local vpw = sec.vpw
						local is_cur_v = (s_i == 1)
						Render.FilledRect(Vec2(px + pad, sy), Vec2(px + pad + vpw, sy + 18), is_cur_v and col_cur_bg or col_old_bg, 4, Enum.DrawFlags.RoundCornersAll)
						Render.Text(R.font_b, 11, sec.ver, Vec2(px + pad + 6, sy + 2), is_cur_v and col_cur_fg or col_old_fg)
						Render.FilledRect(Vec2(px + pad + vpw + 8, sy + 9), Vec2(px + w - pad - 10, sy + 10), col_rule)
					end
				end
				local w_bullets = sec.bullets
				for b_i = 1, #w_bullets do
					local b = w_bullets[b_i]
					if b.y0 > vis_bot then break end
					if b.y1 >= vis_top then
						local by = base_y + b.y0
						if Render.FilledCircle then
							Render.FilledCircle(Vec2(px + pad + 4, by + 8), 2.5, col_dot)
						else
							Render.FilledRect(Vec2(px + pad + 2, by + 6), Vec2(px + pad + 7, by + 11), col_dot, 2, Enum.DrawFlags.RoundCornersAll)
						end
						local lines = b.lines
						for j = 1, #lines do
							local ly = by + (j - 1) * 17
							if ly + 17 >= body_top and ly <= body_bot then
								Render.Text(R.font_n, 13, lines[j], Vec2(px + pad + 14, ly), col_txt)
							end
						end
					end
				end
			end
		end
		if clipped then Render.PopClip() end

		if u.sb_rect then
			local sb = u.sb_rect
			local sb_hov = (u.sb_drag ~= nil) or Input.IsCursorInRect(sb.x, sb.y, sb.w, sb.h)
			Render.FilledRect(Vec2(sb.trk_x, sb.trk_y0), Vec2(sb.trk_x + 6, sb.trk_y0 + sb.trk_h), Color(255, 255, 255, math.floor((sb_hov and 28 or 18) * e)), 3, Enum.DrawFlags.RoundCornersAll)
			Render.FilledRect(Vec2(sb.trk_x, sb.th_y), Vec2(sb.trk_x + 6, sb.th_y + sb.th_h), Color(ac.r, ac.g, ac.b, math.floor((sb_hov and 245 or 185) * e)), 3, Enum.DrawFlags.RoundCornersAll)
		end

		local fy_base = body_bot
		if is_dl then
			Render.Text(R.font_n, 12, translate("ba_upd_card_dl"), Vec2(px + pad, fy_base), Color(180, 186, 198, math.floor(240 * e)))
			local bar_y = fy_base + 17
			local bar_w = w - pad * 2
			Render.FilledRect(Vec2(px + pad, bar_y), Vec2(px + pad + bar_w, bar_y + 4), Color(255, 255, 255, math.floor(20 * e)), 2, Enum.DrawFlags.RoundCornersAll)
			local seg_w = math.floor(bar_w * 0.35)
			local travel = bar_w - seg_w
			local phase = (clk * 1.4) % 1
			local sx = px + pad + math.floor(travel * phase)
			Render.FilledRect(Vec2(sx, bar_y), Vec2(sx + seg_w, bar_y + 4), Color(ac.r, ac.g, ac.b, math.floor(235 * e)), 2, Enum.DrawFlags.RoundCornersAll)
		elseif is_ready then
			Render.Text(R.font_n, 12, translate("ba_upd_card_ready"), Vec2(px + pad, fy_base + 4), Color(94, 224, 140, math.floor(245 * e)))
		elseif failure_key then
			local msg = translate(failure_key)
			if (u.st == "nowrite" or u.st == "err") and u.err then
				local code = tostring(u.err):gsub("[%r\n]+", " "):sub(1, 28)
				if code ~= "" then msg = msg .. " (" .. code .. ")" end
			end
			Render.Text(R.font_n, 12, msg, Vec2(px + pad, fy_base + 4), Color(255, 183, 96, math.floor(245 * e)))
		end

		local fy = py + h - pad - footer_h
		local inner_w = w - pad * 2
		if is_ready then
			local bw1 = math.floor((inner_w - 8) * 0.6)
			local bw2 = inner_w - 8 - bw1
			draw_btn("reload", px + pad, fy, bw1, footer_h, translate("ba_upd_btn_reload"), "primary", e, ac)
			draw_btn("later", px + pad + bw1 + 8, fy, bw2, footer_h, translate("ba_upd_btn_later"), "soft", e, ac)
		elseif is_dl then
			draw_btn("later", px + pad, fy, inner_w, footer_h, translate("ba_upd_btn_later"), "soft", e, ac)
		elseif is_avail then
			local gap = 6
			local bw3 = math.floor((inner_w - gap * 2) * 0.30)
			local bw2 = math.floor((inner_w - gap * 2) * 0.28)
			local bw1 = inner_w - gap * 2 - bw2 - bw3
			draw_btn("update", px + pad, fy, bw1, footer_h, translate("ba_upd_btn_update"), "primary", e, ac)
			draw_btn("later", px + pad + bw1 + gap, fy, bw2, footer_h, translate("ba_upd_btn_later"), "soft", e, ac)
			draw_btn("skip", px + pad + bw1 + gap + bw2 + gap, fy, bw3, footer_h, translate("ba_upd_btn_skip"), "ghost", e, ac)
		else
			draw_btn("ok", px + pad, fy, inner_w, footer_h, translate("ba_upd_btn_ok"), "soft", e, ac)
		end
	end

	local function button_at(mx, my)
		for _, b in ipairs(u.btns) do
			if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
				return b.id
			end
		end
	end

	local function on_key(data)
		if not data then return true end
		if u.card_open and (not u.card_manual or u.card_mode == "done") and not in_lobby() then
			u.card_open, u.pressed, u.sb_drag, u.card_rect = false, nil, nil, nil
			stack_clear()
		end
		if not u.card_open then
			if u.mouse_down and data.key == Enum.ButtonCode.KEY_MOUSE1 and data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
				u.mouse_down, u.sb_drag, u.pressed = false, nil, nil
				return false
			end
			return true
		end
		local esc = Enum.ButtonCode.KEY_ESCAPE
		if esc and data.key == esc and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
			if not is_top_card(clk_now()) then
				return true
			end
			u.reload_at, u.pressed, u.mouse_down, u.card_open, u.sb_drag = nil, nil, false, false, nil
			stack_clear()
			return false
		end
		local mx, my = Input.GetCursorPos()
		local r = u.card_rect
		local inside = r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
		local is_scroll_up = (Enum.EKeyEvent.EKeyEvent_SCROLL_UP and data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_UP)
			or (Enum.ButtonCode.KEY_MWHEELUP and data.key == Enum.ButtonCode.KEY_MWHEELUP and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
		local is_scroll_down = (Enum.EKeyEvent.EKeyEvent_SCROLL_DOWN and data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_DOWN)
			or (Enum.ButtonCode.KEY_MWHEELDOWN and data.key == Enum.ButtonCode.KEY_MWHEELDOWN and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
		if (is_scroll_up or is_scroll_down) and inside then
			if (u.max_scroll or 0) > 0 then
				u.scroll = clamp((u.scroll or 0) + (is_scroll_up and -42 or 42), 0, u.max_scroll)
			end
			return false
		end
		local not_in_game = not (Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame())
		if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN and (u.max_scroll or 0) > 0 and (inside or (not_in_game and is_top_card(clk_now()))) then
			local kup = Enum.ButtonCode.KEY_UP
			local kdown = Enum.ButtonCode.KEY_DOWN
			local kpgup = Enum.ButtonCode.KEY_PAGEUP
			local kpgdn = Enum.ButtonCode.KEY_PAGEDOWN
			if (kup and data.key == kup) or (kdown and data.key == kdown)
				or (kpgup and data.key == kpgup) or (kpgdn and data.key == kpgdn) then
				local kstep = (kup and data.key == kup) and -34
					or (kdown and data.key == kdown) and 34
					or (kpgup and data.key == kpgup) and -140
					or 140
				u.scroll = clamp((u.scroll or 0) + kstep, 0, u.max_scroll)
				return false
			end
		end
		if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then
			return true
		end
		if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
			if u.mouse_down then return false end
			u.pressed = nil
			local sb = u.sb_rect
			if sb and (u.max_scroll or 0) > 0 and mx >= sb.x and mx <= sb.x + sb.w and my >= sb.y and my <= sb.y + sb.h then
				if my >= sb.th_y and my <= sb.th_y + sb.th_h then
					u.sb_drag = { grab = my - sb.th_y }
				else
					local new_ty = clamp(my - sb.th_h * 0.5, sb.trk_y0, sb.trk_y0 + sb.travel)
					u.scroll = clamp(((new_ty - sb.trk_y0) / sb.travel) * u.max_scroll, 0, u.max_scroll)
					u.sb_drag = { grab = sb.th_h * 0.5 }
				end
				u.mouse_down = true
				return false
			end
			if inside then
				u.mouse_down = true
				local id = button_at(mx, my)
				if id then
					u.pressed = {
						id = id,
						gen = u.card_generation,
						mode = u.card_mode,
						st = u.st,
						req = u.req_id,
						ver = u.latest,
						policy = upd_mode(),
						lobby = in_lobby(),
					}
				end
				return false
			end
			return true
		elseif data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
			if not u.mouse_down then return true end
			local p = u.pressed
			u.mouse_down, u.pressed, u.sb_drag = false, nil, nil
			if not p or not inside or p.id ~= button_at(mx, my)
				or p.gen ~= u.card_generation or p.mode ~= u.card_mode or p.st ~= u.st
				or p.req ~= u.req_id or p.ver ~= u.latest or p.policy ~= upd_mode() then
				return false
			end
			if p.id == "close" or p.id == "later" or p.id == "ok" or p.id == "skip" then
				if p.id == "skip" and u.latest then kv_set("upd_skip_ver", u.latest) end
				u.reload_at, u.card_open = nil, false
				stack_clear()
			elseif p.id == "update" and u.latest then
				install(u.latest, true)
			elseif p.id == "reload" then
				reload(true)
			end
			return false
		end
		return true
	end

	local function tick()
		if not updGuard.owner() then return end
		local clk = clk_now()
		if u.reload_wait then
			if not u.pending_reload or u.ready_id ~= u.req_id then
				u.reload_wait = false
			elseif drive.pending == nil then
				u.reload_wait = false
				reload(true)
				return
			elseif clk - (u.reload_wait_since or clk) > 2.0 then
				u.reload_wait = false
				upd_hint("reload")
				refresh_ui()
			end
		end
		if clk - (u.last_tick or 0) < 0.05 then return end
		u.last_tick = clk
		local mode = upd_mode()
		if u.last_mode ~= mode then
			mode_changed()
		elseif u.last_lang ~= localization.GetLanguage() then
			refresh_ui()
		end
		local lobby = in_lobby()
		if u.st == "downloading" or u.st == "checking" then
			if not req_valid(u.req_id) then return end
			if clk - u.busy_since > (u.st == "downloading" and 125 or 30) then
				stop_upd("err", "timeout", u.request_manual and "failed" or nil)
			elseif u.st == "downloading" and clk - u._dl_hb_at >= 1.5 then
				u._dl_hb_at = clk
				dl_mark(true)
			end
		end
		if not lobby then return end
		if not u.post_checked then
			u.post_checked = true
			if tostring(kv_get("upd_post_ver", "")) == K.VERSION then
				kv_set("upd_post_ver", nil)
				open_card("done")
			end
		end
		if u.pending_reload and u.reload_at and clk >= u.reload_at then
			reload(false)
			return
		end
		if mode == 2 or u.pending_reload or u.card_open then return end
		if (u.first and clk - u.start_clock >= 2.0) or (not u.first and clk >= u.next_tick) then
			u.first, u.next_tick = false, clk + K.UPD_CHECK_SEC
			check(false)
		end
	end

	local function on_scripts_loaded()
		dedup_on_load(false)
		refresh_ui()
	end

	if ui_upd.mode then ui_upd.mode:SetCallback(mode_changed) end
	if ui_upd.check then
		ui_upd.check:SetCallback(function()
			check(true)
		end)
	end
	if ui_upd.changelog then
		ui_upd.changelog:SetCallback(function()
			if u.card_open then
				u.card_open = false
				stack_clear()
				return
			end
			local mode = u.pending_reload and "ready" or ((u.st == "avail") and "avail" or "whatsnew")
			open_card(mode, true)
		end)
	end
	if ui_upd.reload then
		ui_upd.reload:SetCallback(function() reload(true) end)
	end

	return {
		claim = updGuard.claim,
		owner = updGuard.owner,
		tick = tick,
		drawCard = draw_card,
		onKey = on_key,
		onScriptsLoaded = on_scripts_loaded,
		check = check,
		install = install,
		reload = reload,
		openCard = open_card,
		refreshUI = refresh_ui,
		writeFile = write_file,
		validateScript = validate_script,
		consolidate = consolidate_files,
		parseChangelog = parse_changelog,
	}
end)()
local function newLife()
    hud.slotChanged()
    drive.reset("life")
    view.thr,view.resetT,view.drive,view.block=nil,nil,nil,nil
    history.reset()
    state.life=state.life+1
    view.life=state.life
    state.epoch=state.epoch+1
    state.heroId,state.form,state.formId,state.formStamp,state.absence=nil,nil,nil,nil,nil
    state.itemRef,state.purchase,state.stampChanges=nil,nil,0
    state.toggle,state.invalidWindow,state.lastWrite=nil,nil,nil
    state.lastGood,state.failedAt,state.fallback,state.lastCalc=nil,nil,false,nil
    state.uncertainUntil,state.reportAt,state.checkAt,state.lastNow=nil,nil,nil,nil
    state.safeSince,state.armed,state.soundAt=nil,false,nil
    state.enabledItem=false
    state.started,state.finished=0,0
    view.visible,view.itemName,view.itemOn,view.boots=false,nil,nil,false
    view.status,view.why="waiting","WAIT"
    events.reset()
    invalidate()
    hud.reset()
end
local function stop(reason)

    newLife()
    view.drive,view.thr=nil,nil
end
-- The reset band alone owns the hold-down timer and its peak history.
-- Show the cold threshold until the acknowledgement, never during the OFF
-- portion of a reset. Command receipts retain their own original trigger.
local function displayLimit(status)
    local base=view.resetT
    if not base or status~="ok" then return base end
    local pending=drive.pending
    if controls.limits:Get()~=0 then
        if view.itemOn==false and state.splitStart() then
            if pending and pending.action=="reset" then return base end
            return pending and pending.trigger or state.firstThreshold(view.ctx)
        end
        return base
    end
    if pending and (pending.burst or pending.lead) and pending.phase~="gain" then return math.max(base,pending.trigger) end
    if view.itemOn~=false then return base end
    if pending then
        if pending.action=="start" and pending.phase=="wait_on" then return pending.trigger or base end
        return base
    end
    local c=view.ctx
    if c and c.life==state.life and c.epoch==state.epoch and c.choice and c.choice==drive.result
       and not drive.holdOff and c.choice.trigger and view.now<=c.now+c.horizon then
        return math.max(base,c.choice.trigger)
    end
    return base
end
local function publish(status,why,changed)
    if status=="ok" and drive.pending and drive.pending.controlAt then
        local held=drive.pending.controlKind
        status=held=="muted" and "muted" or held=="stunned" and "stunned" or "unavailable"
    end
    if status=="ok" and not drive.pending and drive.blockUntil and view.now<=drive.blockUntil then
        local key=drive.block
        if key=="ice_blast" or key=="stunned" or key=="teleport" or key=="channel" then status=key
        else status="unavailable" end
    end
    local previous=view.thr
    view.thr=displayLimit(status)
    if view.itemOn~=state.shownOn or not view.thr or status~="ok" then
        view.before,view.notifyUntil=nil,0
    elseif previous and previous~=view.thr and controls.notify:Get() then
        view.before,view.notifyUntil=previous,state.clock+controls.notify_time:Get()
    end
    local refresh=changed or view.status~=status or view.why~=why
        or view.drive~=state.shownDrive or view.thr~=state.shownT or view.itemOn~=state.shownOn
    view.status,view.why=status,why
    if controls.history:Get() then history.finish() end
    if refresh then

        if state.debug and view.visible and (state.panelStatus~=status or state.panelItem~=view.itemName
            or state.shownOn~=view.itemOn or state.shownDrive~=view.drive or state.panelBoots~=controls.boots:Get()) then
            trace("event=PANEL seq=%d item=%s toggle=%s enabled=%s boots_auto=%s status=%s T=%s controller=%s",
                state.seq,view.itemName or "-",tostring(view.itemOn),tostring(view.drive),
                tostring(controls.boots:Get()),status,tostring(view.thr),view.drive==true and status=="ok" and "BetterArmlet" or "none")
            state.panelStatus,state.panelItem,state.panelBoots=status,view.itemName,controls.boots:Get()
        end
        state.shownDrive,state.shownT,state.shownOn=view.drive,view.thr,view.itemOn
        view.version=view.version+1
    end
end
local function suspend(status,show)
    cadence.clearIntent()
    drive.forgetTiming(status=="dead")
    if status~="paused" and drive.pending then drive.suspend(status) end
    state.lastHP=nil
    if status~="paused" then state.cycle=nil end
    cadence.clearSwings()
    state.enabledItem=false
    state.due=nil
    view.visible=show and true or false
    interruptLower()
    if status=="preview" then view.drive=false view.thr,view.resetT,state.lastCalc=nil,nil,nil end
    if status=="preview" or not view.visible or status=="swap" or status=="ambiguous" or status=="missing" then
        view.ctx,view.target=nil,nil
    end
    publish(status,"WAIT")
end
local function selectForm(hero,now,dt)
    local item,key,id,stamp=readForm(hero)
    if not item then
        if key=="absent" then
            if not state.form then suspend("waiting",false) return end
            local tick=tickAt(now,dt)
            if not state.absence then state.absence=tick end
            if tick<=state.absence then suspend("swap",true) return end

            newLife()
            suspend("waiting",false)
        else
            state.absence=nil
            suspend(key,true)
        end
        return
    end
    local continuous=not state.absence and state.form==key and state.formId==id and state.itemRef==item
    state.absence=nil
    local boots=key==BOOTS
    local purchase=Item.GetPurchaseTime and number(Item.GetPurchaseTime(item),nil)
    local stampChanged=not state.sameStamp(state.formStamp,stamp)
    local samePurchase=state.sameStamp(state.purchase,purchase)
    if state.itemRef~=item or state.form~=key or state.formId~=id or not samePurchase or (stampChanged and not continuous) then
        state.epoch=state.epoch+1
        state.form,state.formId,state.formStamp=key,id,stamp
        state.toggle,state.fallback=nil,false
        invalidate()
        history.reset()
        view.resetT=state.range() or settings.THR_MIN
        view.thr=view.resetT
        hud.reset()
        view.life=state.life
        trace("event=FORM generation=%s item=%s id=%s assembled=%s",state.epoch,key,tostring(id),tostring(stamp))
    elseif stampChanged then
        state.formStamp=stamp
        state.stampChanges=state.stampChanges+1
        if state.debug and (state.stampChanges==1 or state.stampChanges%20==0) then
            trace("event=STAMP_CONTINUITY id=%s count=%d t=%.3f",id,state.stampChanges,now)
        end
    end
    state.purchase,state.itemRef=purchase,item
    view.visible,view.itemName,view.boots=true,key,boots
    view.itemOn=Ability.GetToggleState(item)
    if not itemEnabled(item) then suspend("waiting",true) return end
    if boots and not controls.boots:Get() then suspend("preview",true) return end

    local sec=special(item,"toggle_cooldown")
    if sec>0 then
        state.toggle,state.fallback=sec,false
    elseif not state.toggle then
        state.toggle=0.036
        state.fallback=true
    end
    state.invalidWindow=state.fallback==true
    state.freshLock=sec>0
    state.enabledItem=true
    return true
end

local function decide(c)
    local low,high=state.range()
    local raw=threshold(c.pressure,c.need>0)
    local want=low and clamp(raw,low,high) or nil
    c.dotLower,c.dotUpper=nil,nil
    if low and (c.dotExtra or 0)>0 then
        c.dotLower=want
        c.dotUpper=clamp(threshold(c.pressure+c.dotExtra),low,high)
        if finite(view.resetT) and want<view.resetT then want=math.min(view.resetT,c.dotUpper) end
    end
    view.target=want
    local status=permissions(c.hero)
    if status~="ok" then
        state.split,state.noThreatAt=nil,nil
        interruptLower()
        if status=="pending" then state.dirty=true end
        return status,"WAIT"
    end
    local t=view.resetT

    local why
    if want>t then
        interruptLower()
        why="RAISE"
        commit(c,want,why)
    elseif c.incomplete or (c.dotUnknown and want<t) then
        interruptLower()
        why="INCOMPLETE"
    elseif c.protect and want<t then
        why="IMMINENT"
        state.recheckAt=c.now+c.tick
    elseif c.recentImpact and want<t then
        why="CONTACT"
    elseif c.quick or c.emergency then
        if want>=t then interruptLower() end
        if state.bandEnd and c.impact then state.bandEnd[want]=c.now end
        why="EARLY"
    elseif want<t then
        local stable=controls.stable:Get()
        if stable or c.debug then smoothLower(c,want) end
        if stable and c.smooth then
            want=math.min(high,math.max(want,c.smooth))
            view.target=want
        end
        state.lowerSince=state.lowerSince or c.now
        view.holdLeft=math.max(0,state.hold()-(c.now-state.lowerSince),(state.lowerNext or c.now)-c.now)
        why="HOLD"
        if view.holdLeft<1e-6 and want<t then
            why="LOWER"
            if stable then
                state.lowerNext=c.now+math.min(0.5,state.hold())
            else state.lowerSince=nil end
            commit(c,want,why)
        end
    else
        interruptLower()
        why=c.dotLower and c.dotLower<t and "DOT_RANGE"
            or c.pressure+state.margin()>high and c.need>0 and "CLAMPED"
            or want==high and "AT_MAX" or want==low and "FLOOR" or "EQUAL"
    end
    return permissions(c.hero),why
end

local function healthSignal(hp,cap,now)
    local old=state.lastHP
    local eligible=old and finite(hp) and finite(cap) and cap==state.lastMax
        and hp<=settings.THR_MAX+state.margin()
        and old-hp>=math.max(50,state.margin())
        and view.itemOn==state.lastOn and view.drive==true
        and view.resetT and view.resetT<settings.THR_MAX and now>=(state.emergencyAt or -math.huge)
    state.lastHP,state.lastMax,state.lastOn=hp,cap,view.itemOn
    return eligible
end
local function update()
    if not ownsBetterArmlet() or not controls.enable:Get() then return end
    if controls.history:Get() then guard("flush history",history.flush,8) end

    state.seq=state.seq+1
    local now=GameRules.GetGameTime()
    if not finite(now) then suspend("stale",view.visible) return end
    if state.lastNow and now<state.lastNow and state.lastNow-now<=tickInterval()+0.001 then now=state.lastNow end
    view.now=now
    if drive.carry and (now<drive.carry.died or now-drive.carry.died>120) then drive.carry=nil end
    if state.lastNow and now<state.lastNow-1e-6 then
        state.timing=nil
        newLife()
        trace("event=CLOCK_RESET")
    end
    state.lastNow=now
    local paused=GameRules.IsPaused()
    local hero=Heroes.GetLocal()
    if not valid(hero) or not Entity.IsHero(hero) then

        suspend("waiting",false)
        return
    end
    local who=index(hero)
    if state.heroId and state.heroId~=who then

        newLife()
    end
    state.heroId=who
    if not Entity.IsAlive(hero) then

        if not state.dead then
            if state.debug then guard("end episode",planner.observe,hero,now,0,Entity.GetMaxHealth(hero),tickInterval(),true) end
            local ok,recorded=guard("history flush",history.death,hero,now)
            local captured,clock=guard("timing handoff",drive.deathClock,hero,now)
            newLife()
            if captured then drive.carry=clock end
            if ok and recorded then history.afterDeath(now,recorded) end
            state.dead=true
        end
        suspend("dead",false)
        return
    end
    state.dead=false
    if paused then suspend("paused",view.visible) return end
    local dt,tickValid=tickInterval()
    local tick=tickAt(now,dt)

    if not selectForm(hero,now,dt) then return end
    state.freshLock=state.freshLock and tickValid
    view.block=drive.checkLink()
    view.drive=view.block=="ok"
    local low,high=state.range()
    if low then view.resetT=clamp(number(view.resetT,low),low,high) end
    local hp,cap=Entity.GetHealth(hero),Entity.GetMaxHealth(hero)
    if not guard("recovery",recovery.watch,hero,hp,cap,now,dt) then state.cycle=nil end
    drive.watch(hero,now,hp,cap,dt)
    if not view.drive then
        if controls.history:Get() then guard("blocked frame",history.frame,now,hp,cap,tick) end
        interruptLower()
        view.ctx,view.target=nil,nil
        state.due=nil
        publish(view.block,"WAIT")
        return
    end

    if state.debug then guard("episode",planner.observe,hero,now,hp,cap,dt,false)
    else state.episode,state.receipt=nil,nil end
    if controls.history:Get() then guard("history frame",history.frame,now,hp,cap,tick) end
    local expired=state.fullTime and now-state.fullTime>math.max(3*settings.TICK,4*dt)+1e-6
    if expired then
        interruptLower()
        state.due=nil
    end
    if state.wake and now>=state.wake-1e-6 then state.dirty=true end
    local full=not state.due or now>=state.due-1e-6 or state.castScan==true
    if drive.revisitFull and tick~=drive.revisitFull then
        drive.revisitFull=nil
        full=true
    end
    state.castScan=nil
    local signal=healthSignal(hp,cap,now)
    local emergency=not full and signal and drive.lastOrder~=tick
    local heroes,changed,arrival,cause=cadence.poll(hero,tick,full or emergency)
    if changed then
        -- Rebuild attacks and spells now, even if a pending delay was picked
        -- earlier this tick. Never abort a return that is already in flight.
        full,emergency=true,false
        state.due=nil
    end
    local recheck=state.recheckAt and now>=state.recheckAt-.001
    if recheck then state.dirty=true end
    local corrected=state.contactDirty or state.recoveryDirty or recheck
    local shotUrgent=state.shotDirty and drive.lastOrder~=tick
        and (state.dotQuickTick==tick or state.shotExtraTick~=tick)
    local urgent=corrected or shotUrgent
    if not full and not emergency and (not state.dirty or (state.quickTick==tick and not urgent)) then
        local status=permissions(hero)
        local changed=status~=view.status
        if changed then
            interruptLower()
            state.due=nil
        end
        if state.lowerSince then
            view.holdLeft=math.max(0,state.hold()-(now-state.lowerSince),(state.lowerNext or now)-now)
        end
        publish(status,changed and "WAIT" or view.why)
        return
    end
    if not full and state.quickTick==tick and shotUrgent and state.dotQuickTick~=tick then
        state.shotExtraTick=tick
    end
    state.dirty=false
    state.contactDirty,state.recoveryDirty,state.recheckAt=nil,nil,nil
    state.dotQuickTick=not full and state.dotDirty and not state.shotDirty and tick or nil
    state.shotDirty=nil
    if not full then state.quickTick=tick end
    local c=startSnapshot(hero,now,dt,not full and not emergency,tick)
    c.newSource,c.newReason,c.rivals=arrival,cause,cadence.rivals
    c.emergency=emergency or false
    state.started=state.started+1
    events.collect(c)
    if state.launchAt then
        local elapsed=(now-state.launchAt)*1000
        trace("event=SHOT seq=%d wait_ms=%.1f quick=%s contact=%s clock_lead_ms=%.1f aligned=%d",
            c.seq,math.max(0,elapsed),tostring(c.quick),tostring(c.impact~=nil),math.max(0,-elapsed),c.aligned)
        state.launchAt=nil
    end
    if full then
        scan(c,heroes)
        rememberSources(c)
        local step=tickValid and math.max(1,math.floor(settings.TICK/dt+.5))*dt or settings.TICK
        local last=state.due or now
        -- An animation can request a full scan between scheduled updates.
        -- Do not move the next ordinary scan and lose a post-recovery check.
        if last<=now+1e-6 then
            state.due=last+math.max(1,math.floor((now-last+1e-6)/step)+1)*step
        end
        state.fullTime=now
        if not c.incomplete then state.lastGood=now end
    elseif emergency then
        state.emergencyAt=now+2*settings.TICK
        scan(c,heroes)
        rememberSources(c)
        trace("event=HEALTH_RECHECK seq=%d hp=%s",c.seq,state.lastHP)
    elseif corrected or c.impact or c.dotDirty or (view.ctx and (view.ctx.dotActive or view.ctx.quick)) then
        -- A second quick pass is published even without a new projectile.
        -- Never replace a live prediction with a blank snapshot.
        refreshSources(c)
        cadence.revisit(c,consider)
    end
    if c.casting then
        for id,u in pairs(c.casting) do
            if not c.scanned[id] and (c.globalCast==u or distance(c.hero,u)<=state.radius()) then
                consider(c,u,"hero")
            end
        end
    end
    if not guard("cast follow-up",combat.afterCasts,c) then c.incomplete=true end
    local ok=guard("periodic",periodic.collect,c)
    if not ok then
        c.incomplete,c.dotActive,c.dotPartial,c.dotUnknown=true,true,true,"read"
    end
    state.wake=c.wake
    state.failedAt=nil
    state.lastCalc=state.clock
    trend(c)
    if state.cycle then planner.window(c,state.cycle) end
    recovery.predict(c)
    if not c.poolP and NPC.GetBarriers then
        local ok,p,m,b=pcall(recovery.pools,hero)
        if ok then c.poolP,c.poolM,c.poolA=p,m,b end
    end
    state.finished=state.finished+1
    if c.quick and not corrected and not c.impact and not c.dotDirty and not c.dotActive
       and not c.castRisk and not c.castTail
       and not (c.future and c.future.count>0) and not c.incomplete and view.ctx and not view.ctx.quick then
        publish(permissions(hero),view.why)
        c.hero=nil
        return
    end
    local status,why=decide(c)
    drive.plan(c,status)
    c.hero=nil
    view.ctx=c
    publish(status,why,true)
    if controls.history:Get() then guard("history forecast",history.forecast,c) end
    if state.debug then guard("trace",diagnostics,c) end

end
function state.showProfile()
    local ru=isRU()
    local msg=translate("ba_live")
    if state.autoMargin and view.drive and state.form then
        msg=string.format(ru and "+%d HP · Радиус %d · %.1f с" or "+%d HP · Radius %d · %.1f s",
            state.margin(),state.radius(),state.hold())
    end
    if msg~=menuInfo.lastProfile then
        menuInfo.live:ForceLocalization(msg)
        menuInfo.lastProfile=msg
    end
end
local function availability()
    local on=controls.enable:Get()
    local pill=on and controls.pill:Get()
    for _,key in ipairs({"hold","margin","radius","rescue","stable","boots","pair","debug","pill","limits","dot","onhit","history"}) do
        widgets[key]:Disabled(not on)
    end
    local manual=on and controls.limits:Get()==1
    widgets.min_hp:Disabled(not manual)
    widgets.max_hp:Disabled(not manual)
    widgets.split_on:Disabled(not manual)
    local split=manual and controls.split_on:Get()
    widgets.on_min:Disabled(not split)
    widgets.on_max:Disabled(not split)
    local custom=controls.limits:Get()==1
    local advanced=custom or controls.show_base:Get()
    widgets.show_base:Disabled(not on or custom)
    -- Visibility is cosmetic. Unsupported widget methods must not stop
    -- profile restoration, status updates or item control.
    pcall(function()
        if menuInfo.live then menuInfo.live:Visible(on and not custom) end
        widgets.show_base:Visible(not custom)
        widgets.min_hp:Visible(custom)
        widgets.max_hp:Visible(custom)
        widgets.split_on:Visible(custom)
        widgets.on_min:Visible(custom and controls.split_on:Get())
        widgets.on_max:Visible(custom and controls.split_on:Get())
        widgets.margin:Visible(advanced)
        widgets.radius:Visible(advanced)
        widgets.hold:Visible(advanced)
    end)
    menuInfo.nextUpdate=nil
    for _,key in ipairs({"pill_blur","pill_cause","pill_compact","pill_scale","timeline","chance","notify","score","damage",
        "layout","theme","space","dividers","lock","expand","show_item_state","timer","alpha","corners","fx","meter","example"}) do
        widgets[key]:Disabled(not pill)
    end
    widgets.mini:Disabled(not pill or controls.layout:Get()~=0)
    widgets.speed:Disabled(not pill or controls.fx:Get()==0)
    widgets.sources:Disabled(not pill or not controls.pill_cause:Get())
    local custom=pill and controls.theme:Get()==4
    for _,key in ipairs({"accent1","accent2","backdrop"}) do widgets[key]:Disabled(not custom) end
    widgets.notify_time:Disabled(not pill or not controls.notify:Get())
end
local function option(name)
    if not ownsBetterArmlet() then return end
    local cached=controls[name]
    local value=widgets[name]:Get()
    -- Some clients restore profiles after registering callbacks.
    if name=="limits" and value~=0 and value~=1 then
        if cached.normalizing then return end
        cached.normalizing=true
        guard("restore auto range",function() widgets.limits:Set(0) end)
        cached.normalizing=nil
        value=0
    end
    if value==cached.value then return end
    cached.value=value
    if name=="show_base" then availability() return end
    state.debug=controls.debug:Get()
    if name=="enable" or name=="history" or name=="debug" or name=="badge" or name=="pill" or name=="pair"
       or name=="split_on" or name=="on_min" or name=="on_max"
       or name=="limits" or name=="min_hp" or name=="max_hp" then
        guard("local status",history.loaded)
    end
    if name=="debug" then
        history.clearPlans()
        state.heartbeat,state.launchAt,state.panelStatus=nil,nil,nil
        state.split,state.noThreatAt=nil,nil
        state.requests,state.prevented,state.atMaxQuiet=0,0,0
    end
    if name=="enable" then
        state.stopAfter=nil
        if value then newLife() else stop("disabled") end

    elseif name=="split_on" or name=="on_min" or name=="on_max"
       or name=="hold" or name=="margin" or name=="rescue" or name=="stable" or name=="radius" or name=="boots" or name=="pair"
        or name=="limits" or name=="min_hp" or name=="max_hp" or name=="dot" or name=="onhit" then
        cadence.clearIntent()
        if name=="limits" or name=="split_on" then availability() end
        if name=="limits" or name=="hold" or name=="radius" or name=="margin" then state.clearAuto() end
        if name=="pair" or name=="boots" then drive.forgetTiming() end
        if name=="dot" then periodic.reset() end
        if name=="onhit" then bonus.reset() end
        interruptLower()
    elseif name=="history" then
        history.reset()
    elseif name~="debug" then
        if name=="notify" and not value then view.notifyUntil=0 end
        if name=="pill" or name=="layout" or name=="lock" then hud.reset() end
        if name=="pill" or name=="notify" or name=="layout" or name=="fx" or name=="theme" or name=="pill_cause" then availability() end
        hud.invalidate()
        return
    end
    if name=="enable" then availability() end
    state.due=nil
end
local function receive(fn,data)
    if not controls.enable:Get() or not fn then return end
    local me=Heroes.GetLocal()
    if not readyHero(me) or GameRules.IsPaused() or (state.heroId and index(me)~=state.heroId) then return end
    local item,key=readForm(me)
    if not item or not itemEnabled(item) then return end
    if key==BOOTS and not controls.boots:Get() then
        if not controls.pill:Get() and not state.debug then return end
    end
    local now=GameRules.GetGameTime()
    if not finite(now) then return end
    if state.lastNow and now<state.lastNow-1e-6 then
        if fn~=events.projectile or state.lastNow-now>tickInterval()+0.001 then return end
    end
    fn(data,me,now)
end
local function targetsUs(target)
    local me=Heroes.GetLocal()
    return me and (target==me or (valid(target) and index(target)==index(me)))
end
function script.OnProjectile(data)
    if not ownsBetterArmlet() then return end
    if not controls.enable:Get() or not data or not data.target then return end
    if data.isAttack==true and state.enabledItem then guard("target",cadence.retarget,data) end
    if not state.debug then
        local ok,same=pcall(targetsUs,data.target)
        if not ok or not same then return end
    end
    local ok=guard("projectile",receive,events.projectile,data)
    if not ok then
        state.uncertainUntil=view.now+settings.TICK
        interruptLower()
    end
end
local function animationNotice(data)
    local hero=Heroes.GetLocal()
    if not readyHero(hero) or not valid(data.unit) or not Entity.IsHero(data.unit)
       or Entity.IsSameTeam(hero,data.unit) or Entity.IsDormant(data.unit) then return end
    cadence.arrival(data.unit,hero,"animation")
    if not finite(data.activity) or cadence.windup(data,hero) then return end
    receive(events.animation,data)
end
function script.OnUnitAnimation(data)
    if not ownsBetterArmlet() or not controls.enable:Get() or not state.enabledItem
       or not data or not data.unit then return end
    guard("animation",animationNotice,data)
end
function script.OnUnitAnimationEnd(data)
    if not ownsBetterArmlet() then return end
    if state.enabledItem and data and data.unit then
        guard("windup end",cadence.windupEnd,data)
        if events.hasCasts() then guard("end",receive,events.animationEnd,data) end
    end
end
function script.OnLinearProjectileCreate(data)
    if not ownsBetterArmlet() then return end
    if state.debug then guard("linear",receive,events.linearCreate,data) end
end
function script.OnLinearProjectileDestroy(data)
    if not ownsBetterArmlet() then return end
    if state.debug then guard("end linear",receive,events.linearDestroy,data) end
end
function script.OnUnitInventoryUpdated(u)
    if not ownsBetterArmlet() then return end
    if u==Heroes.GetLocal() then hud.slotChanged() state.due=nil end
end
local function modifierChanged(u,m)
    if not ownsBetterArmlet() then return end
    if not controls.enable:Get() or u~=Heroes.GetLocal() then return end
    if events.hasShots() then state.dirty=true end
    if state.enabledItem and m then guard("modifier",periodic.changed,m) end
end
function script.OnEntityHurt(data)
    if not ownsBetterArmlet() then return end
    if controls.enable:Get() and data and data.target==Heroes.GetLocal() then
        if state.cycle and data.source~=data.target and finite(data.damage) and data.damage>0 then
            state.cycle.hurt=true
            state.samples=nil
        end
        guard("contact",drive.contact,data)
        if data.ability then guard("cast contact",combat.castHurt,data) end
        guard("interval",cadence.contact,data)
        if events.hasShots() then guard("impact",events.hurt,data) end
        if controls.history:Get() then guard("history hit",history.hurt,data) end
        guard("bonus hit",bonus.hurt,data)
        guard("hurt",periodic.hurt,data)
    elseif controls.enable:Get() and state.enabledItem and data and not data.ability then
        guard("other contact",cadence.otherHit,data)
    end
end
script.OnModifierCreate=modifierChanged
local function offEdge(u,m,p)
    if drive.sending or not ownsBetterArmlet() or u~=p.actor or u~=Heroes.GetLocal() or not readyHero(u)
       or not controls.enable:Get() or not widgets.enable:Get() or not state.enabledItem
       or p.item~=state.itemRef or not drive.guard.isEffect(p.item,m) or GameRules.IsPaused()
       or Ability.GetToggleState(p.item)~=false or not sameForm(u) then return end
    local now=GameRules.GetGameTime()
    if not finite(now) or now<p.last or now>p.deadline or tickAt(now,p.tick)==drive.lastOrder then return end
    local cap=Entity.GetMaxHealth(u)
    if not finite(cap) or math.abs(cap-p.base)>1 or drive.guard.effect(u,p.item)~=false then return end
    -- Reuse the same ownership, recovery and readiness checks as OnUpdate.
    -- Only one extra observation is allowed for this confirmed OFF.
    p.woke=true
    update()
end
function script.OnModifierDestroy(u,m)
    if not ownsBetterArmlet() then return end
    local p=drive.pending
    if p and (p.phase=="wait_off" or p.phase=="pair") and not p.woke and m then guard("off edge",offEdge,u,m,p) end
    modifierChanged(u,m)
end
script.OnModifierUpdate=modifierChanged

local function heartbeat()
    local now=view.now
    if state.heartbeat and now>=state.heartbeat and now-state.heartbeat<0.5 then return end
    state.heartbeat=now
    trace("event=HEARTBEAT update=%d scan=%d/%d phase=%s status=%s enabled=%s T=%s",
        state.seq,state.started,state.finished,view.why,view.status,tostring(view.drive),tostring(view.thr))
end
function hud.requestToggle()
    local p=drive.pending
    if state.stopAfter then
        state.stopAfter=nil
    elseif controls.enable:Get() and p and p.action=="reset" and p.phase~="gain" then
        state.stopAfter=p
    else
        widgets.enable:Set(not controls.enable:Get())
    end
end
local function shortcutTick()
    local p=drive.pending
    if state.stopAfter and (state.stopAfter~=p or p.phase=="gain") then
        state.stopAfter=nil
        widgets.enable:Set(false)
        return
    end
    if not shortcut then return end
    local down=shortcut:IsDown()
    local pressed=down and not state.shortcutDown
    state.shortcutDown=down
    if not pressed or Menu.Opened() or Input.IsInputCaptured() or (Input.IsPopupOpen and Input.IsPopupOpen())
       or not valid(Heroes.GetLocal()) then return end
    if not state.badgeDown then hud.requestToggle() end
end
local function conflictTick()
    if not Menu.Opened() then return end
    local link=controls.enable:Get() and nativeState()
    local blocked=link=="conflict"
    if blocked~=state.shownConflict then
        if conflictHint then conflictHint:Visible(blocked) end
        state.shownConflict=blocked
    end
    local legacy=link=="legacy"
    if legacy~=state.shownLegacy then
        if legacyHint then legacyHint:Visible(legacy) end
        state.shownLegacy=legacy
    end
end
function script.OnUpdate()
    if not ownsBetterArmlet() or drive.sending then return end
    if shortcut or state.stopAfter then guard("shortcut",shortcutTick) end
    if conflictHint or legacyHint then guard("menu conflict",conflictTick) end
    if menuInfo.live and controls.enable:Get() and controls.limits:Get()==0
       and state.clock>=(menuInfo.nextUpdate or 0) then
        menuInfo.nextUpdate=state.clock+.4
        guard("auto label",state.showProfile)
    end
    local ok=guard("update",update)
    if not ok then
        interruptLower()
        state.due=nil

        publish("stale","FAULT")
    end
    if state.debug and controls.enable:Get() then guard("heartbeat",heartbeat) end
end
function script.OnDraw()
    if not ownsBetterArmlet() then return end
    local dt=clamp(number(GlobalVars.GetAbsFrameTime(),0),0,0.1)
    state.clock=state.clock+dt
    if view.visible and state.lastCalc and state.clock-state.lastCalc>0.5
        and view.status=="ok" and not GameRules.IsPaused() then
        view.status="stale"
        view.version=view.version+1
    end
    if controls.badge:Get() or state.badgeDown then guard("item badge",hud.drawBadge) end
    if not controls.enable:Get() and not state.swallow then return end
    if controls.pill:Get() or state.swallow then
        local ok=guard("draw",hud.draw,dt)
        if not ok then hud.reset() end
    end
end

function script.OnKeyEvent(event)

    if not ownsBetterArmlet() then return true end
    if state.upd and (state.upd.card_open or state.upd.mouse_down) then
        local ok,pass=guard("update key",updater.onKey,event)
        if ok and pass==false then return false end
    end
    if state.badgeDown or (not state.swallow and controls.badge:Get()) then
        local ok,pass=guard("badge key",hud.badgeKey,event)
        if ok and pass==false then return false end
    end
    if not state.swallow and (not controls.enable:Get() or not controls.pill:Get()) then return true end
    local ok,pass=guard("key",hud.key,event)
    if not ok then hud.reset() return true end
    return pass
end

function script.OnUpdateEx()
    if not ownsBetterArmlet() then return end
    guard("updater",updater.tick)
end

function script.OnFrame()

    if not ownsBetterArmlet() then return end
    guard("update card",updater.drawCard)
    if controls.enable:Get() then guard("preview",hud.drawPreview) end
end

function script.OnScriptsLoaded()
    if not ownsBetterArmlet() then return end
    guard("updater load",updater.onScriptsLoaded)
end

function script.OnGameEnd()
    if not ownsBetterArmlet() then return end
    guard("finish history",history.flush,384)
    state.stopAfter,state.shortcutDown,state.badgeDown=nil,nil,nil
    state.timing=nil
    stop("END")
    hud.reset(true)
    state.clock,state.seq=0,0
    state.dead,state.heartbeat=false,nil
    errors={}
end
newLife()

state.debug=controls.debug:Get()
trace("event=PROFILE onhit=%s history=%s dot=%s rescue=%s limits=%s recovery=true",tostring(controls.onhit:Get()),
    tostring(controls.history:Get()),tostring(controls.dot:Get()),tostring(controls.rescue:Get()),tostring(controls.limits:Get()))

for name,w in pairs(widgets) do
    w:SetCallback(function() guard("option "..name,option,name) end)
end
guard("menu availability",availability)
guard("local status",history.loaded)
trace("event=HUD_READY version=PAIR-03c bind=%s hint=%s pair=%s",menuInfo.bind,menuInfo.hint,tostring(controls.pair:Get()))
if type(_G)=="table" then _G.__better_armlet_owner=serialOwner end
updater.claim()
guard("updater ui",updater.refreshUI)
if Log and Log.Write then pcall(Log.Write,"[Better Armlet "..BUILD.."] event=LOADED local_control=true thresholds=split unified=1 melee=1 return_control=1 cast_guard=1 swing_hp=1 adaptive_profile=1 contact_review=1 pool_guard=2 exchange_rev=3 mix_rev=2") end

return script
