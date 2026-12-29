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
				return helpers.is_object(object) and type(object[name]) == "function"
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
							methods.apply(object, kind, path, language_index)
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
		Log.Write("[qLocalization] Language widget not found, using English fallback")
	end

	return lib
end)()
local BUILD = "1.2.5"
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
        at_state = "Show item and Abuse state",
        at_timer = "Countdown to lowering",
        at_sources = "Maximum sources",
        at_meter = "Damage bar",
        at_meter_tip = "Estimated incoming damage divided by the confirmed HP threshold. Red means the threshold is reached.",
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
        at_limits = "Threshold range",
        at_auto_range = "Auto · 200-500 HP",
        at_my_range = "Custom limits",
        at_min_hp = "Minimum HP",
        at_max_hp = "Maximum HP",
        at_limits_tip = "Auto uses 200-500 HP. Set your own minimum and maximum in the gear menu. Both options use the same forecast. Your manual floor still applies.",
        at_bound_tip = "Use multiples of 10 HP. The minimum rounds up, the maximum rounds down. An empty range pauses writes.",
        at_group_main = "Armlet Pro",
        at_group_pill = "Status pill",
        at_enable = "Auto threshold",
        at_enable_tip = "Enable Armlet Abuse under Main. Armlet Pro adjusts the HP threshold. Umbrella toggles the item.\nAfter a manual change, turn Auto threshold off and on to resume.",
        at_gear_calc = "Calculation · v1.2.5",
        at_dot = "Periodic damage",
        at_onhit = "Bonus damage on attacks",
        at_onhit_tip = "Include attack modifiers in each matching attack. Estimates depend on available data.",
        at_history = "Last 2 s before death",
        at_history_tip = "Write a short combat history to the local log on death. Damage events depend on client support. Independent of verbose logging.",
        at_dot_tip = "Estimates active enemy burns, poisons and other recurring damage inside the forecast window. A warning replaces the rating while the effect is active.",
        at_radius = "Enemy search radius",
        at_radius_tip = "For heroes and illusions. Incoming projectiles are tracked separately.",
        at_margin = "Threshold margin",
        at_margin_tip = "Reserve above damage. The forecast can use part of this reserve when HP recovers or a barrier is present.",
        at_hold = "Lower after",
        at_hold_tip = "Time below the current threshold before lowering it. Increases are immediate.",
        at_keep_manual_floor = "Keep my threshold as minimum",
        at_keep_tip = "Keep the original slider as a floor. A value of 500 locks the range. Turn this off to use the selected limits alone.",
        at_example = "HUD preview in menu",
        at_example_tip = "Open the menu in the lobby or a match to see a sample when the live HUD and update dialog are hidden. The sample never changes your threshold or position.",
        at_stable_lower = "Remember recent peaks",
        at_stable_tip = "When lowering, keep the highest estimate from the hold interval. Increases are immediate.",
        at_sabatons = "Use HP Threshold for Sabatons",
        at_sabatons_tip = "Off keeps the current HP threshold and shows a suggestion. Turn on to let Armlet Pro update the slider for Sabatons.",
        at_debug = "Debug log",
        at_debug_tip = "Log decisions and compare forecasts without changing the threshold.",
        at_pill = "Status pill",
        at_pill_tip = "Abuse shows native control. If Abuse is off, enable it under Main. Hover for details or drag to move.",
        at_gear_pill = "Appearance",
        at_pill_scale = "Size",
        at_pill_mini = "Mini HUD",
        at_pill_mini_tip = "Shows Abuse status, the HP threshold and a short warning. −100 HP means incoming damage exceeds projected HP by 100. Hover for details.",
        at_pill_blur = "Background blur",
        at_pill_cause = "Show damage sources",
        at_pill_cause_tip = "Top contributors to the current estimate",
        at_pill_compact = "Compact view",
        at_pill_compact_tip = "Short labels. Hover to check the item and native Abuse switch.",
        at_pill_score = "Classic rating (%)",
        at_pill_score_tip = "Compares incoming damage with the threshold and accounts for delay. This score cannot predict survival. Hidden during a lethal or risky reset forecast and when data is incomplete.",
        at_pill_damage = "Incoming damage",
        at_pill_damage_tip = "Total damage expected in the current window. Turn off compact view to show the window duration.",
        at_chance = "Threshold headroom",
        at_chance_tip = "Threshold minus estimated incoming damage. Not a survival probability.",
        at_timeline = "Threat timeline",
        at_timeline_tip = "Shows projected HP before impact, combined damage on that tick and the next distinct group. Unknown tick times appear as a range when possible. Hover over the mini HUD for details.",
        at_notify = "Threshold change notice",
        at_notify_tip = "Show the direction of a confirmed change without hiding the risk.",
        at_gear_notify = "Notice",
        at_notify_time = "Show for",
        at_txt_thr = "Threshold",
        at_txt_chance = "Headroom",
        at_txt_changed = "Threshold changed",
        at_conflict = "Separate Armlet fix detected. It can switch off Armlet Abuse.",
        at_group_update = "Auto Update",
        at_upd_mode = "Mode",
        at_upd_mode_tip = "Ask shows a release card. Auto installs in the lobby when safe replacement is available. Off allows manual checks only. Differing copies stay on disk.",
        at_upd_m_ask = "Ask me",
        at_upd_m_auto = "Auto",
        at_upd_m_off = "Off",
        at_upd_status_lbl = "v1.2.5",
        at_upd_check = "Check / Update",
        at_upd_check_tip = "Check GitHub for a newer version and open the update card if available.",
        at_upd_changelog = "What's New",
        at_upd_changelog_tip = "Open a compact summary of changes for the current or available version.",
        at_upd_reload = "Reload Scripts",
        at_upd_reload_tip = "Reload Umbrella scripts to apply the verified update. In a match, releases the threshold slider first.",
        at_upd_st_idle = "%s (latest)",
        at_upd_st_checking = "%s (checking...)",
        at_upd_st_downloading = "Downloading %s...",
        at_upd_st_avail = "Available: %s",
        at_upd_st_ready = "Installed %s (reload)",
        at_upd_st_err = "%s (no response)",
        at_upd_st_off = "%s (auto off)",
        at_upd_st_dup = "%s (duplicates: %d)",
        at_upd_card_title = "Armlet Pro",
        at_upd_card_sub_avail = "Update available",
        at_upd_card_sub_done = "Updated",
        at_upd_card_sub_cur = "What's new",
        at_upd_card_dl = "Downloading update...",
        at_upd_card_ready = "Update installed. Reload scripts to apply.",
        at_upd_card_fallback = "Stability fixes and small improvements.",
        at_upd_btn_update = "Update",
        at_upd_btn_later = "Later",
        at_upd_btn_skip = "Skip",
        at_upd_btn_reload = "Reload now",
        at_upd_btn_ok = "Got it",
        at_upd_toast_ready = "[Armlet Pro] Updated to %s! Reloading...",
        at_upd_toast_ready_manual = "[Armlet Pro] Updated to %s! Click Reload to apply.",
        at_upd_toast_avail = "[Armlet Pro] New version %s is available",
        at_upd_toast_latest = "[Armlet Pro] Already on the latest version (%s)",
        at_upd_toast_dedup = "[Armlet Pro] Removed %d duplicate script copy(ies), kept armlet_pro.lua.",
        at_upd_toast_dedup_lock = "[Armlet Pro] Found %d different copies. Choose one in scripts before updating. See the log.",
        at_upd_st_conflict = "%s (choose a copy)",
        at_upd_st_staged = "Manual install from .tmp",
        at_upd_st_deferred = "Retry in main menu",
        at_upd_st_failed = "Install failed. See log",
        at_upd_hint_staged = "Rename the verified .tmp copy manually after closing the game.",
        at_upd_hint_deferred = "Retry in the main menu after the threshold is released.",
        at_upd_hint_failed = "Could not verify or install the update. Check the log.",
        at_upd_hint_conflict = "Keep one armlet_pro.lua in scripts and check again.",
        at_upd_hint_reload = "Could not reload. Reload scripts manually in the main menu.",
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
        at_state = "Эффект предмета и Abuse",
        at_timer = "Таймер снижения",
        at_sources = "Сколько источников",
        at_meter = "Полоса урона",
        at_meter_tip = "Показывает долю прогнозируемого урона от подтверждённого порога. Красная полоса означает, что порог достигнут.",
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
        at_limits = "Границы порога",
        at_auto_range = "Авто · 200-500 HP",
        at_my_range = "Свои границы",
        at_min_hp = "Минимум HP",
        at_max_hp = "Максимум HP",
        at_limits_tip = "Авто работает от 200 до 500 HP. Свои минимум и максимум задай в шестерёнке. Расчёт одинаковый. Ручной минимум сохраняет приоритет.",
        at_bound_tip = "Шаг расчёта 10 HP. Минимум округляется вверх, максимум вниз. При пустом диапазоне запись приостановлена.",
        at_group_main = "Armlet Pro",
        at_group_pill = "Плашка",
        at_enable = "Авто-порог",
        at_enable_tip = "Включи Абуз Армлета на вкладке Основной. Armlet Pro меняет порог HP, а Umbrella переключает предмет.\nПосле ручной правки выключи и включи Авто-порог, чтобы вернуть автоматику.",
        at_gear_calc = "Расчёт · v1.2.5",
        at_dot = "Периодический урон",
        at_onhit = "Доп. урон от атак",
        at_onhit_tip = "Учитывать прибавки в составе каждого подходящего удара. Точность зависит от доступных данных.",
        at_history = "2 секунды до смерти",
        at_history_tip = "При смерти сохранить короткую историю боя в локальный лог. События урона зависят от клиента. Подробную отладку можно выключить.",
        at_dot_tip = "Учитывать горение, яды и другие действующие эффекты врага за время прогноза. Пока действует эффект, вместо процента видно предупреждение.",
        at_radius = "Радиус поиска врагов",
        at_radius_tip = "Для героев и иллюзий. Летящие в тебя снаряды учитываются отдельно.",
        at_margin = "Запас к порогу",
        at_margin_tip = "Запас сверх урона. Автоматика может использовать часть запаса при восстановлении HP или наличии барьера.",
        at_hold = "Снижать через",
        at_hold_tip = "Как долго угроза должна оставаться ниже порога. Рост без ожидания.",
        at_keep_manual_floor = "Не ниже моего порога",
        at_keep_tip = "Сохраняет исходный порог Umbrella как минимум. При 500 HP порог фиксируется. Выключи, чтобы действовали только выбранные границы.",
        at_example = "Пример плашки в меню",
        at_example_tip = "Открой меню в лобби или матче. Пример появится, если скрыты игровая плашка и окно обновления. Порог и позиция плашки сохранятся.",
        at_stable_lower = "Учитывать недавние пики",
        at_stable_tip = "При снижении сохранить максимальную оценку за время выдержки. Рост без задержки.",
        at_sabatons = "Применять порог для Sabatons",
        at_sabatons_tip = "Если выключено, видны текущий порог и совет. Если включено, Armlet Pro меняет ползунок и для Sabatons.",
        at_debug = "Отладка в лог",
        at_debug_tip = "Записывает решения и сравнивает прогнозы без влияния на ползунок.",
        at_pill = "Плашка статуса",
        at_pill_tip = "Abuse означает штатное управление. Если видишь Abuse выкл, включи его на вкладке Основной. Наведи мышь для подробностей или перетащи плашку.",
        at_gear_pill = "Оформление",
        at_pill_scale = "Размер",
        at_pill_mini = "Мини-плашка",
        at_pill_mini_tip = "Показывает статус Abuse, порог HP и короткое предупреждение. Метка −100 HP означает, что к удару не хватит примерно 100 HP. Наведи мышь для подробностей.",
        at_pill_blur = "Размытие фона",
        at_pill_cause = "Показывать урон врагов",
        at_pill_cause_tip = "Основные источники урона в текущей оценке",
        at_pill_compact = "Компактный вид",
        at_pill_compact_tip = "Короткие подписи. При наведении видно состояние предмета и штатного Abuse.",
        at_pill_score = "Оценка в процентах",
        at_pill_score_tip = "Оценка сравнивает урон с порогом и учитывает задержку. Вероятность выживания неизвестна. При риске смерти, опасном сбросе и неполных данных процент скрыт.",
        at_pill_damage = "Входящий урон",
        at_pill_damage_tip = "Суммарный ожидаемый урон. В полном виде рядом указано время прогноза.",
        at_chance = "Запас до порога",
        at_chance_tip = "Порог за вычетом ожидаемого урона в HP. Вероятность выживания неизвестна.",
        at_timeline = "Время до попаданий",
        at_timeline_tip = "Показывает HP к удару, сумму урона за один тик и время до следующей группы. Если время тика неизвестно, по возможности виден диапазон. Для подробностей наведи мышь на мини-плашку.",
        at_notify = "Уведомление о смене",
        at_notify_tip = "Показывать направление подтверждённого изменения вместе с оценкой риска.",
        at_gear_notify = "Уведомление",
        at_notify_time = "Показывать",
        at_txt_thr = "Порог",
        at_txt_chance = "Запас",
        at_txt_changed = "Изменение порога",
        at_conflict = "Включён отдельный фикс Armlet. Он может выключить Armlet Abuse.",
        at_group_update = "Автообновление",
        at_upd_mode = "Режим",
        at_upd_mode_tip = "В режиме \"Спрашивать\" появится карточка. \"Авто\" устанавливает обновление в лобби, если доступна безопасная замена. \"Выкл\" оставляет ручную проверку. Отличающиеся копии сохраняются.",
        at_upd_m_ask = "Спрашивать",
        at_upd_m_auto = "Авто",
        at_upd_m_off = "Выкл",
        at_upd_status_lbl = "v1.2.5",
        at_upd_check = "Проверить / Обновить",
        at_upd_check_tip = "Проверить новую версию на GitHub и открыть карточку обновления.",
        at_upd_changelog = "Что нового",
        at_upd_changelog_tip = "Открыть краткий список изменений текущей или новой версии.",
        at_upd_reload = "Перезагрузить скрипты",
        at_upd_reload_tip = "Перезагрузить скрипты Umbrella для применения проверенного обновления. В матче сначала освобождает ползунок порога.",
        at_upd_st_idle = "%s (последняя)",
        at_upd_st_checking = "%s (проверка...)",
        at_upd_st_downloading = "Скачивание %s...",
        at_upd_st_avail = "Доступна %s",
        at_upd_st_ready = "Готова %s (релоад)",
        at_upd_st_err = "%s (нет ответа)",
        at_upd_st_off = "%s (авто выкл)",
        at_upd_st_dup = "%s (дубликаты: %d)",
        at_upd_card_title = "Armlet Pro",
        at_upd_card_sub_avail = "Доступно обновление",
        at_upd_card_sub_done = "Установлено",
        at_upd_card_sub_cur = "Что нового",
        at_upd_card_dl = "Скачиваем обновление...",
        at_upd_card_ready = "Обновление готово. Перезагрузите скрипты.",
        at_upd_card_fallback = "Улучшения стабильности и мелкие исправления.",
        at_upd_btn_update = "Обновить",
        at_upd_btn_later = "Позже",
        at_upd_btn_skip = "Пропустить",
        at_upd_btn_reload = "Перезагрузить",
        at_upd_btn_ok = "Понятно",
        at_upd_toast_ready = "[Armlet Pro] Обновлен до %s! Перезагрузка...",
        at_upd_toast_ready_manual = "[Armlet Pro] Обновлен до %s! Нажмите Перезагрузить.",
        at_upd_toast_avail = "[Armlet Pro] Доступна новая версия %s",
        at_upd_toast_latest = "[Armlet Pro] У вас уже последняя версия (%s)",
        at_upd_toast_dedup = "[Armlet Pro] Удалены дубликаты скрипта (%d шт.), оставлен armlet_pro.lua.",
        at_upd_toast_dedup_lock = "[Armlet Pro] Обнаружено разных копий %d. Выберите одну в scripts до обновления. Имена в журнале.",
        at_upd_st_conflict = "%s (выберите копию)",
        at_upd_st_staged = "Установка вручную из .tmp",
        at_upd_st_deferred = "Повторите в главном меню",
        at_upd_st_failed = "Сбой установки. См. журнал",
        at_upd_hint_staged = "После выхода из игры замените Lua вручную проверенной копией .tmp.",
        at_upd_hint_deferred = "Повторите в главном меню после освобождения ползунка порога.",
        at_upd_hint_failed = "Сбой проверки или установки обновления. Подробности в журнале.",
        at_upd_hint_conflict = "Оставьте один armlet_pro.lua в scripts и повторите проверку.",
        at_upd_hint_reload = "Сбой перезагрузки. Перезагрузите скрипты вручную в главном меню.",
    },
})
local UI = localization.WrapLibrary(Menu)
local translate = localization.Get
local function isRU() return localization.GetLanguage() == "ru" end

local K = {
	SCRIPT_TITLE = "Armlet Pro",
	DB_KEY = "armlet_pro",
	FINGERPRINT_KEY = "at_group_main",
	ICON_PATH = "panorama/images/items/armlet_png.vtex_c",
	VERSION = "v1.2.5",
	DUP_GUARD_MIN_VER = { 1, 2, 2 },
	CHANGELOG = {
		ru = {
			"Исправлен учёт периодического урона от предметов (Radiance, Spirit Vessel, Urn of Shadows, Witch Blade, Orb of Venom, Cloak of Flames) и добавлена поддержка Parasma, Blood Grenade и Essence Distiller",
			"Исправлена потеря бонусного урона второго усиленного снаряда одного атакующего и задержка реакции на второй снаряд в том же игровом тике",
			"Барьеры без известного срока действия больше не откладывают повышение порога, а в подсказке при наведении на плашку уточняется запас щита",
			"Устранено ложное переключение автопорога в ручной режим при задержке возврата ползунка (продажа/пересборка, смена формы, быстрое переключение и ручная перезагрузка)",
			"Улучшена компактная плашка (совет порога для Sabatons, видимость статуса Abuse выкл, мгновенное обновление при смене стаков или неполных данных), диагностика смертей и защита файлов при автообновлении",
		},
		en = {
			"Fixed periodic damage estimates for items (Radiance, Spirit Vessel, Urn of Shadows, Witch Blade, Orb of Venom, Cloak of Flames) and added Parasma, Blood Grenade, and Essence Distiller",
			"Fixed dropped bonus damage on a second enhanced projectile from the same attacker and eliminated the one-frame delay for a second projectile arriving in the same game tick",
			"Barriers with unknown expiry no longer defer a threshold increase, and hovered HUD details clarify when an incoming hit alert excludes active shield capacity",
			"Fixed false switches to manual mode on delayed slider return after selling/rebuying the item, swapping forms, toggling rapidly, or reloading scripts mid-match",
			"Improved the mini HUD (Sabatons suggested threshold, Abuse off visibility, immediate refresh on stack or confidence changes), death diagnostics, and safer auto-updater file handling",
		},
	},
	CHANGELOG_HISTORY = {
		{
			ver = "v1.2.5",
			ru = {
				"Исправлен учёт периодического урона от предметов (Radiance, Spirit Vessel, Urn of Shadows, Witch Blade, Orb of Venom, Cloak of Flames) и добавлена поддержка Parasma, Blood Grenade и Essence Distiller",
				"Исправлена потеря бонусного урона второго усиленного снаряда одного атакующего и задержка реакции на второй снаряд в том же игровом тике",
				"Барьеры без известного срока действия больше не откладывают повышение порога, а в подсказке при наведении на плашку уточняется запас щита",
				"Устранено ложное переключение автопорога в ручной режим при задержке возврата ползунка (продажа/пересборка, смена формы, быстрое переключение и ручная перезагрузка)",
				"Улучшена компактная плашка (совет порога для Sabatons, видимость статуса Abuse выкл, мгновенное обновление при смене стаков или неполных данных), диагностика смертей и защита файлов при автообновлении",
			},
			en = {
				"Fixed periodic damage estimates for items (Radiance, Spirit Vessel, Urn of Shadows, Witch Blade, Orb of Venom, Cloak of Flames) and added Parasma, Blood Grenade, and Essence Distiller",
				"Fixed dropped bonus damage on a second enhanced projectile from the same attacker and eliminated the one-frame delay for a second projectile arriving in the same game tick",
				"Barriers with unknown expiry no longer defer a threshold increase, and hovered HUD details clarify when an incoming hit alert excludes active shield capacity",
				"Fixed false switches to manual mode on delayed slider return after selling/rebuying the item, swapping forms, toggling rapidly, or reloading scripts mid-match",
				"Improved the mini HUD (Sabatons suggested threshold, Abuse off visibility, immediate refresh on stack or confidence changes), death diagnostics, and safer auto-updater file handling",
			},
		},
		{
			ver = "v1.2.4",
			ru = {
				"Кнопки Что нового, Проверить / Обновить, ручное скачивание и ручная перезагрузка теперь работают прямо в демо-режиме и в матче без ошибки про главное меню",
				"Автоматические всплывающие окна и автоперезагрузка по-прежнему ждут выхода в лобби, а перед ручной перезагрузкой ползунок порога корректно освобождается",
				"Боевая логика, расчёт автопорога, настройки меню и HUD не изменялись",
			},
			en = {
				"What's New, Check / Update, manual download, and manual reload now work directly in demo mode and in-game without the main-menu deferral message",
				"Automatic update popups and auto-reload still wait for the lobby, and manual reload cleanly releases the threshold slider first",
				"Combat logic, auto-threshold math, menu settings, and HUD remain unchanged",
			},
		},
		{
			ver = "v1.2.3",
			ru = {
				"Контрольный релиз поверх v1.2.2 для проверки живого автообновления в клиенте",
				"Включает все исправления автоапдейтера из v1.2.2 (схема Better Invoker, сведение дубликатов, замена файла на Windows)",
				"Боевая логика, расчёт автопорога, настройки меню и HUD не изменялись",
			},
			en = {
				"Verification release over v1.2.2 to confirm live in-client auto-updating",
				"Includes all v1.2.2 auto-updater fixes (Better Invoker pipeline, duplicate consolidation, Windows file replacement)",
				"Combat logic, auto-threshold math, menu settings, and HUD remain unchanged",
			},
		},
		{
			ver = "v1.2.2",
			ru = {
				"Автообновление переведено на проверенную схему из Better Invoker: автоматическое сведение дубликатов, запасной путь записи scripts/armlet_pro.lua и надёжная замена файла на Windows",
				"Исправлены отказы при наличии второй копии в папке scripts и при нестандартном возврате flush/close",
				"На карточке при сбое теперь выводится короткий код причины для быстрой диагностики",
				"Боевая логика, расчёт автопорога, настройки меню и HUD не изменялись",
			},
			en = {
				"Switched auto-updater to the proven Better Invoker pipeline: automatic duplicate consolidation, relative scripts/armlet_pro.lua fallback, and reliable Windows file replacement",
				"Fixed update failures when duplicate copies exist in scripts or when flush/close returns nil",
				"Update card now displays a short reason code on error for faster diagnostics",
				"Combat logic, auto-threshold math, menu settings, and HUD remain unchanged",
			},
		},
		{
			ver = "v1.2.1",
			ru = {
				"Исправлено автообновление на Windows: после проверки резервной копии скрипт теперь корректно заменяет текущий файл с запасной записью и откатом при ошибке",
				"Проверка скачанного файла больше не срывается, если функция load недоступна в песочнице клиента",
				"Улучшен поиск пути к файлу скрипта при установке обновления, включая пути с кириллицей и обновление единственной переименованной копии",
				"Боевая логика, расчёт автопорога, настройки меню и HUD сохранены без изменений",
			},
			en = {
				"Fixed auto-updater on Windows: after verifying the backup copy, the script now replaces the active file properly with direct-write fallback and rollback on error",
				"Downloaded script verification no longer fails when load is unavailable in the client sandbox",
				"Improved target script path resolution during updates, including non-ASCII Windows paths and updating a single renamed copy",
				"Combat logic, auto-threshold calculations, menu settings, and HUD remain unchanged",
			},
		},
		{
			ver = "v1.2.0",
			ru = {
				"Armlet Pro рассчитывает порог HP для Armlet и Sabatons. Предмет переключает штатный Armlet Abuse, его нужно включить на вкладке Основной",
				"Автопорог сравнивает несколько моментов сброса и может отложить опасное повышение порога на один тик",
				"Прогноз учитывает время полёта снарядов от разных источников, одновременные попадания и стабильную регенерацию при периодическом уроне. Изменение силы тика больше не сбивает его расписание",
				"Мини-плашка показывает статус Abuse и сжимается после предупреждений. В журнале видны причины неполного прогноза и изменения HP перед смертью",
				"Остались Авто и Свои границы. Старый режим Базовый переходит в Авто с сохранением настроек",
			},
			en = {
				"Armlet Pro calculates the HP threshold for Armlet and Sabatons. Enable native Armlet Abuse under Main to toggle the item",
				"Auto threshold compares several reset timings and can delay a risky threshold increase by one tick",
				"Forecasts account for flight timing by source, overlapping hits and stable regen during damage over time. Changes in damage can preserve a confirmed tick schedule",
				"The mini HUD shows Abuse status and shrinks after alerts. Logs explain incomplete forecasts and HP changes before death",
				"The two range options are Auto and Custom limits. Older Basic profiles switch to Auto and keep their settings",
			},
		},
		{
			ver = "v1.1.0",
			ru = {
				"Переработан адаптивный автопорог: убран искусственный минимум 350 HP, теперь используется полный диапазон 200-500 HP с возвратом к 200 HP без угроз",
				"Алгоритм прогнозирует потерю HP с учетом текущего и максимального здоровья, регенерации, пинга, FPS, сопротивлений, барьеров и восстановления HP предметом",
				"Учитываются количество угроз, скорость атак, летящие снаряды, периодический и дополнительный урон, а также порядок одновременных попаданий",
				"Общая логика работает для всех героев, Armlet и Sabatons; ручные границы, ручной минимум и сохраненные настройки меню сохранены",
				"Прежняя формула по сумме урона доступна в режиме Базовый; в отладочный лог добавлено событие BUDGET для разбора решений",
			},
			en = {
				"Reworked adaptive auto-threshold: removed the artificial 350 HP floor so Auto uses the full 200-500 HP range and returns to 200 HP when clear",
				"Forecasts HP loss using current and max HP, regeneration, latency, FPS, resistances, barriers, and active item HP recovery",
				"Accounts for threat count, attack speed, incoming projectiles, periodic and bonus attack damage, and the sequence of simultaneous hits",
				"Unified logic applies across all heroes for both Armlet and Sabatons while preserving custom limits, manual floors, and saved menu settings",
				"The previous damage-sum formula remains available in Basic mode; added BUDGET debug log entries for decision diagnostics",
			},
		},
		{
			ver = "v1.0.2",
			ru = {
				"Исправлено зависание состояния неизвестного HP после сброса, плашка больше не залипает с ложным предупреждением",
				"Добавлена автоматическая повторная синхронизация после изменения максимального HP, покупки предметов, повышения уровня и воскрешения",
				"Исправлено распознавание различных последовательностей шагов восстановления HP у Armlet",
				"Улучшена обработка долго выключенного Armlet или Sabatons и прерванных циклов восстановления",
				"Убраны лишние предупреждения HUD: подсказка об уточнении HP показывается только перед актуальным ударом, в отладку добавлена диагностика HP_SYNC",
				"Общая логика работает для всех героев, Armlet и Sabatons; формула автопорога, настройки меню и оформление сохранены",
			},
			en = {
				"Fixed stuck reset HP unknown state so the status pill no longer hangs on a false warning",
				"Added automatic resynchronization after max HP changes, item purchases, level-ups, and respawns",
				"Fixed recognition of different Armlet HP recovery step sequences",
				"Improved handling of prolonged toggled-off Armlet or Sabatons and interrupted recovery cycles",
				"Removed false HUD warnings: the toggle HP notice now appears only before a relevant incoming hit, and HP_SYNC diagnostics were added to debug logs",
				"Unified logic applies across all heroes for both Armlet and Sabatons while preserving threshold math, menu settings, and styling",
			},
		},
		{
			ver = "v1.0.1",
			ru = {
				"Автопорог учитывает несколько близких попаданий и диапазон урона при неизвестном времени тика",
				"При угрозе смерти плашка показывает дефицит HP и время до удара. В лобби доступен пример",
				"В журнал добавлены разбор угрозы перед смертью и сравнение решений",
				"Настройки сохраняются. Обновлятор больше не удаляет копии и не меняет скрипт во время матча",
			},
			en = {
				"Auto threshold checks successive hits and bounds damage when tick timing is unknown",
				"The HUD prioritizes HP deficit and time to impact. A lobby preview is available",
				"Added risk summaries and a debug comparison of threshold decisions",
				"Saved choices are preserved. Updates leave other files intact and wait for the lobby",
			},
		},
		{
			ver = "v1.0.0",
			ru = {
				"Первый релиз Armlet Pro: умный автопорог-дополнение к встроенному Armlet Abuse (спасибо expmyhead за выложенный скрипт, взятый за основу)",
				"Добавлена поддержка сапог Sabatons of Mordiggian с общим расчётом порога и плавным переходом при сборке",
				"Улучшен расчёт автопорога: учёт периодического урона, бонусов с атак, уже выпущенных снарядов башен и героев, защиты к моменту попадания и фазы восстановления здоровья",
				"Надёжная защита ручного порога и гибкие границы (350-500 HP по умолчанию)",
				"Новый настраиваемый HUD: мини-плашка, 4 компоновки, 5 тем, полоса урона, таймлайн и запись последних 2 секунд до смерти в лог",
				"Встроено автообновление через 4 зеркала и защита от дубликатов файлов",
			},
			en = {
				"Initial Armlet Pro release: smart auto-threshold add-on for built-in Armlet Abuse (thanks to expmyhead for sharing the base script)",
				"Added Sabatons of Mordiggian support with shared threshold calculation and smooth upgrade transition",
				"Improved auto-threshold math: periodic damage, attack bonus damage, incoming tower and hero projectiles, defenses at impact time, and HP recovery phases",
				"Reliable manual threshold protection and flexible bounds (350-500 HP by default)",
				"New customizable HUD: mini pill, 4 layouts, 5 themes, damage bar, hit timeline, and last 2 seconds before death log dump",
				"Built-in 4-mirror auto-updater and duplicate script guard",
			},
		},
	},
	UPD_MIRRORS = {
		{ name = "GitHub Raw", base = "https://raw.githubusercontent.com/Paradox-IQ/better_armlet/", bust = true },
		{ name = "jsDelivr GCore", base = "https://gcore.jsdelivr.net/gh/Paradox-IQ/better_armlet@", bust = false },
		{ name = "jsDelivr Fastly", base = "https://fastly.jsdelivr.net/gh/Paradox-IQ/better_armlet@", bust = false },
		{ name = "jsDelivr CDN", base = "https://cdn.jsdelivr.net/gh/Paradox-IQ/better_armlet@", bust = false },
	},
	UPD_FILE = "armlet_pro.lua",
	UPD_MIN_BYTES = 100000,
	UPD_CHECK_SEC = 1800,
}

local H = {}

function H.upd_escape_pat(s)
	return (tostring(s or ""):gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
end

function H.upd_parse_ver(s)
	local t = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local a, b, c = t:match("^v?(%d+)%.(%d+)%.(%d+)$")
	if not a or #a > 9 or #b > 9 or #c > 9 then
		return nil
	end
	return { tonumber(a), tonumber(b), tonumber(c) }
end

function H.upd_ver_cmp(va, vb)
	if not va or not vb then return nil end
	for i = 1, 3 do
		if va[i] < vb[i] then return -1 end
		if va[i] > vb[i] then return 1 end
	end
	return 0
end

function H.upd_path_safe(path)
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

function H.upd_read_file(path)
	if not H.upd_path_safe(path) or not io or type(io.open) ~= "function" then
		return nil
	end
	local f = io.open(path, "rb")
	if not f then
		return nil
	end
	local data = f:read("*a")
	f:close()
	return data
end

function H.upd_strip_bom(s)
	if type(s) == "string" and s:sub(1, 3) == "\239\187\191" then
		return s:sub(4)
	end
	return s
end

-- Never delete or open the active file for direct writing without a verified
-- backup copy. If safe replacement is unavailable, keep the verified .tmp file.
function H.upd_write_file(path, content, permitted)
	if not H.upd_path_safe(path) or type(content) ~= "string" or #content == 0
		or not io or type(io.open) ~= "function" then return false, "path" end
	local function allowed() return not permitted or permitted() end
	if not allowed() then return false, "cancelled" end
	local orig = H.upd_read_file(path)
	local has_orig = orig ~= nil and #orig > 0
	local bak, tmp = path .. ".backup", path .. ".tmp"
	local bak_ok = false
	if has_orig then
		local fb = io.open(bak, "wb")
		if fb then
			local ok_bw, res_bw = pcall(function() return fb:write(orig) end)
			local ok_bf, res_bf = pcall(function() return fb:flush() end)
			local ok_bc, res_bc = pcall(function() return fb:close() end)
			if ok_bw and res_bw and ok_bf and res_bf ~= false and ok_bc and res_bc ~= false
				and H.upd_read_file(bak) == orig then
				bak_ok = true
			end
		end
	end
	local has_rm = os and type(os.remove) == "function"
	local has_rn = os and type(os.rename) == "function"
	local tmp_ok = false
	if not allowed() then return false, "cancelled" end
	local ft = io.open(tmp, "wb")
	if ft then
		local ok_tw, res_tw = pcall(function() return ft:write(content) end)
		local ok_tf, res_tf = pcall(function() return ft:flush() end)
		local ok_tc, res_tc = pcall(function() return ft:close() end)
		if ok_tw and res_tw and ok_tf and res_tf ~= false and ok_tc and res_tc ~= false
			and H.upd_read_file(tmp) == content then
			tmp_ok = true
		end
	end
	if not tmp_ok then
		if has_rm then pcall(os.remove, tmp) end
		return false, "write"
	end
	-- Try atomic rename first (succeeds on POSIX, fails safely on Windows).
	if has_rn and allowed() then
		local ok_ren, res_ren = pcall(os.rename, tmp, path)
		if ok_ren and res_ren and H.upd_read_file(path) == content then
			return true
		end
	end
	-- Gate every destructive operation (remove / wb on active path) on a verified backup.
	if has_orig and (not bak_ok or H.upd_read_file(bak) ~= orig) then
		if H.upd_read_file(path) == orig and H.upd_read_file(tmp) == content then
			return false, "staged"
		end
		return false, "replace"
	end
	if not allowed() then return false, "cancelled" end
	if has_rm and has_rn then
		pcall(os.remove, path)
		local ok_ren, res_ren = pcall(os.rename, tmp, path)
		if ok_ren and res_ren and H.upd_read_file(path) == content then
			return true
		end
	end
	if allowed() then
		local fw = io.open(path, "wb")
		if fw then
			local ok_fw, res_fw = pcall(function() return fw:write(content) end)
			local ok_ff, res_ff = pcall(function() return fw:flush() end)
			local ok_fc, res_fc = pcall(function() return fw:close() end)
			if ok_fw and res_fw and ok_ff and res_ff ~= false and ok_fc and res_fc ~= false
				and H.upd_read_file(path) == content then
				if has_rm then pcall(os.remove, tmp) end
				return true
			end
		end
	end
	if has_orig and H.upd_read_file(path) ~= orig then
		local restored = false
		if bak_ok and has_rn then
			local ok_r, res_r = pcall(os.rename, bak, path)
			restored = ok_r and res_r == true and H.upd_read_file(path) == orig
		end
		if not restored then
			local fr = io.open(path, "wb")
			if fr then
				pcall(function() fr:write(orig) end)
				pcall(function() fr:flush() end)
				pcall(function() fr:close() end)
			end
		end
	end
	if has_orig and H.upd_read_file(path) == orig and H.upd_read_file(tmp) == content then
		return false, "staged"
	end
	return false, "replace"
end

function H.upd_validate_script(body, target_ver)
	if type(body) ~= "string" or #body < K.UPD_MIN_BYTES then
		return false
	end
	if body:sub(1, 3) == "\239\187\191" then
		body = body:sub(4)
	end
	if body:find("^%s*<") then
		return false
	end
	local rv = body:match('^%s*VERSION%s*=%s*"([^"]+)"') or body:match('\r?\n%s*VERSION%s*=%s*"([^"]+)"')
	local rv_t = H.upd_parse_ver(rv)
	local tv_t = H.upd_parse_ver(target_ver)
	if not rv_t or not tv_t or H.upd_ver_cmp(rv_t, tv_t) ~= 0 then
		return false
	end
	-- Check package identity and compile as text only. Never run the candidate.
	if body:match('\n%s*DB_KEY%s*=%s*"([^"]+)"') ~= K.DB_KEY
		or body:match('\n%s*UPD_FILE%s*=%s*"([^"]+)"') ~= K.UPD_FILE
		or not body:find(K.FINGERPRINT_KEY, 1, true)
		or not body:find("function%s+script%.OnUpdate%s*%(")
		or not body:find("return%s+script%s*$") then return false, "package_mismatch" end
	if type(load) == "function" then
		local ok, chunk = pcall(load, body, K.DB_KEY .. "_upd", "t")
		if not ok or type(chunk) ~= "function" then return false, "compile_failed" end
	end
	return true
end

-- Clients predating db may still have the user's saved options and position.
function H.legacy_value(method, group, key, value)
    local legacy = Config
    if not legacy then return end
    local fn = legacy[method]
    if type(fn) == "function" then return fn(group, key, value) end
end

function H.upd_kv_get(key, def)
    if type(db) == "userdata" or type(db) == "table" then
        local ok, v = pcall(function() return db[K.DB_KEY .. "_" .. key] end)
        if ok and v == "" then return def end
        if ok and v ~= nil then return v end
    end
    local ok, cv = pcall(H.legacy_value, "ReadString", K.DB_KEY, key, "")
    if ok and cv ~= nil and cv ~= "" then return cv end
    return def
end

function H.upd_kv_set(key, val)
    -- An empty key marks an explicit reset, even with an older saved value.
    val = val == nil and "" or val
    if type(db) == "userdata" or type(db) == "table" then
        local ok, saved = pcall(function()
            db[K.DB_KEY .. "_" .. key] = val
            return db[K.DB_KEY .. "_" .. key]
        end)
        if ok and saved == val then return end
    end
    pcall(H.legacy_value, "WriteString", K.DB_KEY, key, tostring(val))
end

function H.upd_can_open(path)
	if not H.upd_path_safe(path) or not io or type(io.open) ~= "function" then
		return false
	end
	local f = io.open(path, "rb")
	if not f then
		return false
	end
	f:close()
	return true
end

function H.upd_scripts_dir()
	if H.upd_can_open("scripts/" .. K.UPD_FILE) or H.upd_can_open("debug.log") or H.upd_can_open("gui.json") then
		return "scripts", "."
	end
	local dir = ""
	if Engine and type(Engine.GetCheatDirectory) == "function" then
		dir = tostring(Engine.GetCheatDirectory() or ""):gsub("\\", "/"):gsub("/+$", "")
	end
	if H.upd_path_safe(dir) then
		if H.upd_can_open(dir .. "/scripts/" .. K.UPD_FILE) or H.upd_can_open(dir .. "/debug.log") or H.upd_can_open(dir .. "/gui.json") then
			return dir .. "/scripts", dir
		end
		return dir .. "/scripts", dir
	end
	return nil, nil
end

function H.upd_read_log_scripts(cheat_dir)
	local out = {}
	if not cheat_dir or not io or type(io.open) ~= "function" then
		return out
	end
	local log_path = (cheat_dir == "." or cheat_dir == "") and "debug.log" or (cheat_dir .. "/debug.log")
	if not H.upd_path_safe(log_path) then
		return out
	end
	local f = io.open(log_path, "rb")
	if not f then
		return out
	end
	local txt = nil
	if type(f.seek) == "function" then
		local sz = f:seek("end")
		if type(sz) == "number" then
			f:seek("set", math.max(0, sz - 65536))
			txt = f:read(65536)
		end
	end
	if not txt then
		txt = f:read("*a")
	end
	f:close()
	if type(txt) ~= "string" or #txt == 0 then
		return out
	end
	local last_pos = nil
	local from = 1
	while true do
		local p = txt:find("loaded userscripts:", from, true)
		if not p then
			break
		end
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
			if started then
				break
			end
		else
			local valid = line:find("%.lua$") and (not line:find('[/\\:%*%?"<>|]')) and (not line:find("..", 1, true)) and H.upd_path_safe(line)
			if not valid then
				if started then
					break
				end
			else
				started = true
				out[#out + 1] = line
			end
		end
	end
	return out
end

function H.upd_inspect_file(path, fname)
	if not H.upd_path_safe(path) or not io or type(io.open) ~= "function" then
		return nil
	end
	local f = io.open(path, "rb")
	if not f then
		return nil
	end
	local sz = nil
	local head_txt, tail_txt = nil, nil
	if type(f.seek) == "function" then
		sz = f:seek("end")
		if type(sz) == "number" then
			if sz < K.UPD_MIN_BYTES then
				f:close()
				return nil
			end
			f:seek("set", 0)
			head_txt = f:read(math.min(sz, 524288))
			f:seek("set", math.max(0, sz - 128))
			tail_txt = f:read(128)
		end
	end
	if not head_txt then
		head_txt = f:read("*a")
		tail_txt = head_txt and head_txt:sub(-128) or ""
		sz = head_txt and #head_txt or 0
	end
	f:close()
	if type(head_txt) ~= "string" or #head_txt < K.UPD_MIN_BYTES or type(tail_txt) ~= "string" then
		return nil
	end
	if not head_txt:find(K.FINGERPRINT_KEY, 1, true) then
		return nil
	end
	local legacy = fname:lower() == "armlet pro.lua"
		and head_txt:find('local%s+BUILD%s*=%s*"[%d%.]+"')
		and head_txt:find("Armlet Pro", 1, true)
	if not legacy and not head_txt:find('DB_KEY%s*=%s*"' .. H.upd_escape_pat(K.DB_KEY) .. '"') then
		return nil
	end
	if not tail_txt:find("return%s+script%s*$") then
		return nil
	end
	local ver = head_txt:match('\r?\n%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"') or head_txt:match('^%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"')
	local ver_t = H.upd_parse_ver(ver) or { 0, 0, 0 }
	return {
		name = fname,
		path = path,
		size = sz,
		ver = ver or (legacy and "legacy" or "v0.0.0"),
		legacy = not not legacy,
		ver_t = ver_t,
		is_canon = (fname:lower() == K.UPD_FILE:lower()),
	}
end

function H.upd_scan_files(include_log)
	local sdir, cdir = H.upd_scripts_dir()
	if not sdir then
		return {}
	end
	local cands = {}
	local seen = {}
	local function add_cand(nm)
		if type(nm) ~= "string" or nm == "" then
			return
		end
		local low = nm:lower()
		if not seen[low] then
			seen[low] = true
			cands[#cands + 1] = nm
		end
	end
	if include_log and cdir then
		local logged = H.upd_read_log_scripts(cdir)
		for i = 1, #logged do
			add_cand(logged[i])
		end
	end
	local stem = K.UPD_FILE:gsub("%.lua$", "")
	add_cand(K.UPD_FILE)
	add_cand("Armlet Pro.lua")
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
		local rec = H.upd_inspect_file(sdir .. "/" .. nm, nm)
		if rec then
			found[#found + 1] = rec
		end
	end
	return found
end

function H.upd_is_browser_dup_name(fname)
	local low = tostring(fname or ""):lower()
	local canon_low = K.UPD_FILE:lower()
	if low == "" or low == canon_low then
		return false
	end
	local stem = canon_low:gsub("%.lua$", "")
	local esc = H.upd_escape_pat(stem)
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

function H.upd_consolidate_files(force)
	if not force and H.inventory and H.inventory.checked then
		return H.inventory.removed or 0, H.inventory.locked or 0, false
	end
	local sdir = H.upd_scripts_dir()
	if not sdir then
		return 0, 0, false
	end
	local files = H.upd_scan_files(true)
	if #files <= 1 then
		H.inventory = { files = files, extras = 0, conflict = false, removed = 0, locked = 0, checked = true }
		return 0, 0, false
	end
	local canon = nil
	local had_prefix_old = false
	for i = 1, #files do
		local f = files[i]
		if f.is_canon then
			canon = f
		end
		if K.DUP_GUARD_MIN_VER and H.upd_ver_cmp(f.ver_t, K.DUP_GUARD_MIN_VER) < 0 then
			had_prefix_old = true
		end
	end
	local cb = canon and H.upd_strip_bom(H.upd_read_file(canon.path)) or nil
	local canon_ok = cb ~= nil and H.upd_validate_script(cb, canon.ver)
	if not canon_ok then
		for i = 1, #files do
			local f = files[i]
			if Log and type(Log.Write) == "function" then
				Log.Write("[" .. K.SCRIPT_TITLE .. "] Conflicting script copy kept: " .. f.name .. " (" .. f.ver .. ")")
			end
		end
		H.inventory = { files = files, extras = #files, conflict = true, removed = 0, locked = #files, checked = true }
		return 0, #files, false
	end
	local canon_low = canon.path:lower()
	local canon_name_low = K.UPD_FILE:lower()
	if not force and type(H.upd_mode) == "function" and H.upd_mode() == 2 then
		local diff_n, ident_n = 0, 0
		for i = 1, #files do
			local f = files[i]
			if f.path:lower() ~= canon_low and (f.name or ""):lower() ~= canon_name_low and not f.is_canon then
				local fb = H.upd_strip_bom(H.upd_read_file(f.path))
				if fb ~= nil and fb == cb then
					ident_n = ident_n + 1
				else
					diff_n = diff_n + 1
					if Log and type(Log.Write) == "function" then
						Log.Write("[" .. K.SCRIPT_TITLE .. "] Kept differing script copy: " .. f.name .. " (" .. f.ver .. ")")
					end
				end
			end
		end
		H.inventory = { files = files, extras = diff_n + ident_n, conflict = (diff_n > 0), removed = 0, locked = diff_n, checked = true }
		return 0, diff_n, false
	end
	local removed = 0
	local locked = 0
	for i = 1, #files do
		local f = files[i]
		if f.path:lower() ~= canon_low and (f.name or ""):lower() ~= canon_name_low and not f.is_canon then
			local fb = H.upd_strip_bom(H.upd_read_file(f.path))
			if fb ~= nil and fb == cb and H.upd_strip_bom(H.upd_read_file(canon.path)) == cb then
				if H.upd_path_safe(f.path) and os and type(os.remove) == "function" then
					pcall(os.remove, f.path)
				end
				if H.upd_read_file(f.path) == nil then
					removed = removed + 1
					if Log and type(Log.Write) == "function" then
						Log.Write("[" .. K.SCRIPT_TITLE .. "] Removed duplicate script: " .. f.name .. " (" .. f.ver .. ")")
					end
				else
					locked = locked + 1
					if Log and type(Log.Write) == "function" then
						Log.Write("[" .. K.SCRIPT_TITLE .. "] Failed to remove duplicate script: " .. f.name)
					end
				end
			else
				locked = locked + 1
				if Log and type(Log.Write) == "function" then
					Log.Write("[" .. K.SCRIPT_TITLE .. "] Kept differing script copy: " .. f.name .. " (" .. f.ver .. ")")
				end
			end
		end
	end
	local need_reload = (removed > 0 and had_prefix_old)
	H.inventory = { files = files, extras = locked, conflict = (locked > 0), removed = removed, locked = locked, checked = true }
	return removed, locked, need_reload
end

do
	local key = "__" .. K.DB_KEY .. "_inst"
	local function generation()
		local manager = _G and _G["CallbacksManager"]
		return type(manager) == "table" and tonumber(manager.load_count) or nil
	end
	local gen = generation()
	local prev = _G and _G[key]
	if type(prev) == "table" and prev.initialized and prev.gen == gen
		and (gen ~= nil or not prev.loaded) then
		if Log and type(Log.Write) == "function" then
			Log.Write("[Armlet Pro] Duplicate skipped. Active version " .. tostring(prev.ver))
		end
		return {}
	end
	local mine = { gen=gen, loaded=false, ver=K.VERSION }
	function H.upd_claim()
		mine.initialized = true
		if _G then _G[key] = mine end
	end
	function H.upd_owner()
		return mine.initialized and (not _G or _G[key] == mine) and gen == generation()
	end
	function H.upd_loaded()
		mine.loaded = true
	end
end

local settings = {
    TICK = 0.1,
    THR_MIN = 200,
    THR_MAX = 500,
    UNIT_RADIUS = 1000,
    RANGE_PAD = 100,
    PROJ_GRACE = 0.1,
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
local widgets = {}
local ui_upd = {}
do
    local armletMenu = UI.Find("Miscellaneous", "In Game", "Armlet Abuse")
    local settingsPage
    if armletMenu then
        settingsPage = armletMenu:Create("Armlet Pro")
    else
        local scriptMenu = UI.Create("Scripts", "Scripts", "Armlet Pro")
        scriptMenu:Icon("")
        settingsPage = scriptMenu:Create("Settings")
    end
    local mainGroup = settingsPage:Create("at_group_main", Enum.GroupSide.Left)
    local updateGroup = settingsPage:Create("at_group_update", Enum.GroupSide.Left)
    local displayGroup = settingsPage:Create("at_group_pill", Enum.GroupSide.Right)
    ui_upd.upd_mode = updateGroup:Combo("at_upd_mode", { "at_upd_m_ask", "at_upd_m_auto", "at_upd_m_off" }, 0)
    ui_upd.upd_mode:Icon("\u{f021}")
    ui_upd.upd_mode:ToolTip("at_upd_mode_tip")
    ui_upd.upd_status = updateGroup:Label("at_upd_status_lbl", "\u{f05a}")
    ui_upd.upd_check = updateGroup:Button("at_upd_check", function() end)
    ui_upd.upd_check:Icon("\u{f019}")
    ui_upd.upd_check:ToolTip("at_upd_check_tip")
    ui_upd.upd_changelog = updateGroup:Button("at_upd_changelog", function() end)
    ui_upd.upd_changelog:Icon("\u{f15c}")
    ui_upd.upd_changelog:ToolTip("at_upd_changelog_tip")
    ui_upd.upd_reload = updateGroup:Button("at_upd_reload", function() end)
    ui_upd.upd_reload:Icon("\u{f2f1}")
    ui_upd.upd_reload:ToolTip("at_upd_reload_tip")
    ui_upd.upd_reload:Visible(false)
    widgets.enable = mainGroup:Switch("at_enable", true, "")
    widgets.enable:ToolTip("at_enable_tip")
    local calculationOptions = widgets.enable:Gear("at_gear_calc")
    widgets.hold = calculationOptions:Slider("at_hold", 0.5, 10.0, 3.0, "%.1f s")
    widgets.hold:Icon("")
    widgets.hold:ToolTip("at_hold_tip")
    widgets.debug = calculationOptions:Switch("at_debug", false, "")
    widgets.debug:ToolTip("at_debug_tip")
    widgets.history = calculationOptions:Switch("at_history",true)
    widgets.history:ToolTip("at_history_tip")
    widgets.keep = calculationOptions:Switch("at_keep_manual_floor", false)
    widgets.keep:ToolTip("at_keep_tip")
    widgets.stable = calculationOptions:Switch("at_stable_lower", true)
    widgets.stable:ToolTip("at_stable_tip")
    widgets.boots = calculationOptions:Switch("at_sabatons", true)
    widgets.boots:ToolTip("at_sabatons_tip")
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
    do
        -- Read index 2 before a two-entry widget could clamp it to Custom (1).
        -- The temporary alias is removed synchronously, before the first draw.
        local choices={"at_auto_range","at_my_range"}
        choices[3]=choices[1]
        widgets.limits = mainGroup:Combo("at_limits", choices, 0)
        local saved=widgets.limits:Get()==1 and 1 or 0
        choices[3]=nil
        widgets.limits:Update(choices)
        if widgets.limits:Get()~=saved then widgets.limits:Set(saved) end
    end
    widgets.limits:ToolTip("at_limits_tip")
    local limits = widgets.limits:Gear("at_my_range")
    widgets.min_hp = limits:Slider("at_min_hp",200,500,350,"%d HP")
    widgets.max_hp = limits:Slider("at_max_hp",200,500,500,"%d HP")
    widgets.min_hp:ToolTip("at_bound_tip")
    widgets.max_hp:ToolTip("at_bound_tip")
    widgets.pill = displayGroup:Switch("at_pill", true, "")
    widgets.pill:ToolTip("at_pill_tip")
    widgets.example=displayGroup:Switch("at_example",false)
    widgets.example:ToolTip("at_example_tip")
    local pillOptions = widgets.pill:Gear("at_gear_pill")
    widgets.mini = pillOptions:Switch("at_pill_mini", true)
    widgets.mini:ToolTip("at_pill_mini_tip")
    widgets.pill_scale = pillOptions:Slider("at_pill_scale", 65, 180, 90, "%d%%")
    widgets.pill_scale:Icon("")
    widgets.score = pillOptions:Switch("at_pill_score", true)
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
local bonus,history,planner={},{},{}
local view={version=0,life=0,visible=false,now=0,status="waiting",notifyUntil=0,holdLeft=0}
local function savedNumber(group,key,default)
    if db then
        local ok,value=pcall(function() return db[group.."."..key] end)
        if ok and finite(value) then return value end
    end
    local ok,value=pcall(H.legacy_value,"ReadFloat",group,key,default)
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
    local ok=pcall(H.legacy_value,"WriteFloat",group,key,value)
    return ok and math.abs(savedNumber(group,key,-1)-value)<0.00001
end
local state={
    clock=0,life=0,epoch=0,debug=false,view=view,seq=0,
    pos={x=clamp(savedNumber("armlet_threshold","pill_x",0.5),0,1),
         y=clamp(savedNumber("armlet_threshold","pill_y",0.09),0,1)}
}
local function readOption(self) return self.value end
for name,item in pairs(widgets) do
    controls[name]={value=item:Get(),Get=readOption}
end
local function trace(fmt,...)
    if state.debug then
        Log.Write("[Armlet Pro "..BUILD.."] "..string.format(fmt,...))
    end
end
local errors={}
local function report(where,err)
    local last=errors[where]
    if last and state.clock-last<5 then return end
    errors[where]=state.clock
    Log.Write("[Armlet Pro "..BUILD.."] "..where.." "..tostring(err))
end
local function guard(where,fn,...)
    local ok,res=pcall(fn,...)
    if not ok then report(where,res) end
    return ok,res
end
function state.applyPreset()
    if savedNumber("armlet_pro","release_100",0)>=1 then return end
    -- Missing metadata is not evidence that the user's profile is empty.
    for name,w in pairs(widgets) do controls[name].value=w:Get() end
    local saved=hud.saveNumber("armlet_pro","release_100",1)
    Log.Write("[Armlet Pro "..BUILD.."] event=PRESET verified="..tostring(saved).." policy=preserve")
end
local function threshold(need,hasHits)
    if need<=0 and not hasHits then return settings.THR_MIN end
    return clamp(math.ceil((need+controls.margin:Get())/settings.STEP)*settings.STEP,
        settings.THR_MIN,settings.THR_MAX)
end
local function interruptLower()
    state.lowerSince,state.bandStart,state.bandLast,state.bandEnd=nil,nil,nil,nil
    state.lowerNext=nil
    view.holdLeft=0
end
local function invalidate()
    state.probe,state.sliderAck,state.planLog,state.planAt=nil,nil,nil,nil
    state.episode,state.receipt=nil,nil
    periodic.reset()
    bonus.reset()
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
local function readMenu(name,slider)
    local w=menuField(name)
    if not w then return nil end
    local typ=w:Type()
    local t=Enum.WidgetType
    if slider then
        if typ~=t.MenuSliderInt and typ~=t.MenuSliderFloat then return nil end
    elseif typ~=t.MenuSwitch then return nil end
    local value=w:Get()
    if (slider and finite(value)) or (not slider and type(value)=="boolean") then
        return value,w
    end
    return nil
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
    return item and itemEnabled(item) and key==state.form and id==state.formId and state.sameStamp(stamp,state.formStamp)
        and (not state.purchase or (Item.GetPurchaseTime and state.sameStamp(Item.GetPurchaseTime(item),state.purchase)))
end

local lease={}
function state.range()
    local mode=controls.limits:Get()
    local low,high=settings.THR_MIN,settings.THR_MAX
    if mode==1 then
        low=math.ceil(controls.min_hp:Get()/settings.STEP)*settings.STEP
        high=math.floor(controls.max_hp:Get()/settings.STEP)*settings.STEP
    end
    if low>high then return nil,nil,"invalid" end
    local base=controls.keep:Get() and (lease.base or view.thr)
    if base then
        if base>high then return nil,nil,"limits" end
        low=math.max(low,base)
    end
    return low,high
end
local function giveUp(reason)
    lease.manual=true
    lease.pending,lease.own,lease.base=nil,nil,nil
    lease.error=reason~="MANUAL"
    view.notifyUntil=0
    interruptLower()
    trace("event=%s T=%s owner=player",reason,tostring(view.thr))
end
local function acknowledge(value)
    local p=lease.pending
    lease.pending=nil
    lease.own=value
    lease.seen=value
    view.thr=value
    if p.reason=="RAISE" then
        state.sliderAck={before=p.before,value=value,seq=p.seq,t=view.now,epoch=state.epoch,
            hp=p.hp,issued=p.when,on=p.on}
    end
    if controls.history:Get() then history.ack(p.seq,value) end
    if p.seq~=state.seq then
        state.dirty=true
        state.quickTick=nil
    end
    if controls.notify:Get() then
        view.before=p.before
        view.notifyUntil=state.clock+controls.notify_time:Get()
    end
    if state.debug then
        trace("event=ACK seq=%d reason=%s before=%s request=%s read=%s ack_ms=%.1f owner=auto",
            p.seq,p.reason,tostring(p.before),tostring(p.want),tostring(value),1000*(view.now-p.when))
    end
end
local function observe()
    local value,w=readMenu("HP Threshold",true)
    view.thr=value
    if not w then
        if lease.widget then
            local now=view.now
            lease.missingSince=lease.missingSince or now
            if not lease.stable or now-lease.missingSince>0.25 or now<lease.missingSince then
                local manual=lease.manual or lease.own~=nil or lease.pending~=nil
                lease={manual=manual,error=manual}
            end
            interruptLower()
        end
        return nil
    end
    if lease.missingSince then
        if view.now-lease.missingSince>0.25 or view.now<lease.missingSince then
            giveUp("LINK_TIMEOUT")
        end
        lease.missingSince=nil
        state.due=nil
    end
    if not lease.widget then
        lease.widget,lease.seen=w,value
        lease.stable=menuField("HP Threshold")==w
    elseif lease.stable and lease.widget~=w then
        lease.widget,lease.seen=w,value
        giveUp("REBIND")
    elseif lease.pending then
        local p=lease.pending
        if value==p.want then
            acknowledge(value)
        elseif value~=p.before then
            giveUp("READBACK_CHANGED")
        elseif view.now>=p.deadline or view.now<p.when then
            giveUp("READBACK_TIMEOUT")
        end
    elseif lease.seen~=value and not lease.manual then
        giveUp("MANUAL")
    end
    lease.seen=value
    return w
end
local function setThreshold(w,want,reason)
    local before=view.thr
    if not w or lease.manual or lease.pending or before==want or not finite(want) then return end
    if not lease.base then lease.base=before end
    local grace=clamp(3*tickInterval(),0.10,0.25)
    lease.pending={seq=state.seq,before=before,want=want,reason=reason,when=view.now,deadline=view.now+grace}
    lease.pending.hp,lease.pending.on=state.lastHP,view.itemOn
    if state.debug then state.requests=(state.requests or 0)+1 end
    local ok,err=pcall(w.Set,w,want)
    if not ok then
        report("HP Threshold",err)
        giveUp("SET_FAILED")
        return
    end
    observe()
end
local settling
local function release(reason)
    if lease.pending or lease.own then
        local w=observe()
        if w and lease.pending and lease.base and lease.stable and
            (reason=="OFF" or reason=="PREVIEW" or reason=="LOST_ITEM") then
            settling={phase="pending_raise",widget=w,want=lease.pending.want,base=lease.base,
                deadline=lease.pending.deadline,before=lease.pending.before,heroId=state.heroId,
                when=lease.pending.when,preview=reason=="PREVIEW",lost=reason=="LOST_ITEM",
                hero=Heroes.GetLocal()}
        elseif w and not lease.manual and not lease.pending and lease.base and view.thr==lease.own then
            setThreshold(w,lease.base,reason)
            if lease.pending then
                settling={phase="returning",widget=w,want=lease.pending.want,base=lease.base,
                    deadline=lease.pending.deadline,before=lease.pending.before,heroId=state.heroId,
                    when=lease.pending.when,hero=Heroes.GetLocal()}
            end
        end
    end
    local manual=lease.manual
    lease={manual=manual}
    interruptLower()
end
local function settleOff()
    if not settling then return end
    local p=settling
    local now=GameRules.GetGameTime()
    if not finite(now) or now<p.when or index(Heroes.GetLocal())~=p.heroId then
        settling=nil
        return
    end
    if GameRules.IsPaused() then return end
    if now>p.deadline then
        settling=nil
        return
    end
    local seen,w=readMenu("HP Threshold",true)
    if w~=p.widget then settling=nil return end
    if p.phase=="returning" then
        if seen==p.want then
            settling=nil
            view.thr=seen
            if lease.widget==w then lease.seen=seen end
        elseif seen==p.before then
            if lease.widget==w then lease.seen=seen end
        else
            settling=nil
            if controls.enable:Get() then
                lease.widget,lease.stable,lease.seen=w,true,seen
                view.thr=seen
                giveUp("MANUAL")
            end
        end
        return
    end
    if seen~=p.want and seen~=p.before then settling=nil return end
    local canAdopt=controls.enable:Get() and not (state.upd and state.upd.reload_wait)
    if p.lost then
        local hero=Heroes.GetLocal()
        if hero~=p.hero or not readyHero(hero) or lease.manual or lease.pending or lease.own then
            settling=nil
            return
        end
        local item,key=readForm(hero)
        if key~="absent" and canAdopt then
            settling=nil
            if item and (key~=BOOTS or controls.boots:Get()) then
                view.thr=seen
                if seen==p.want then
                    lease={widget=w,stable=true,seen=seen,own=seen,base=p.base}
                else
                    lease={widget=w,stable=true,seen=seen,base=p.base,
                        pending={seq=state.seq,before=p.before,want=p.want,reason="ADOPT",
                            when=p.when,deadline=p.deadline}}
                end
            end
            return
        end
    elseif p.preview then
        local hero=Heroes.GetLocal()
        local item,key=nil,nil
        if readyHero(hero) then item,key=readForm(hero) end
        if key=="absent" then
            p.preview,p.lost=false,true
        elseif key==BOOTS and controls.boots:Get() then
            if canAdopt then
                settling=nil
                view.thr=seen
                if seen==p.want then
                    lease={widget=w,stable=true,seen=seen,own=seen,base=p.base}
                else
                    lease={widget=w,stable=true,seen=seen,base=p.base,
                        pending={seq=state.seq,before=p.before,want=p.want,reason="ADOPT",
                            when=p.when,deadline=p.deadline}}
                end
                return
            end
        elseif key~=BOOTS and item and canAdopt then
            settling=nil
            view.thr=seen
            if seen==p.want then
                lease={widget=w,stable=true,seen=seen,own=seen,base=p.base}
            else
                lease={widget=w,stable=true,seen=seen,base=p.base,
                    pending={seq=state.seq,before=p.before,want=p.want,reason="ADOPT",
                        when=p.when,deadline=p.deadline}}
            end
            return
        end
    end
    if seen==p.want then
        settling=nil
        if seen~=p.base then
            local check,widget=readMenu("HP Threshold",true)
            if check~=seen or widget~=w then return end
            view.thr=seen
            view.now=now
            lease={widget=w,stable=true,seen=seen,own=seen,base=p.base}
            setThreshold(w,p.base,p.lost and "LOST_ITEM_DELAYED" or p.preview and "PREVIEW_DELAYED" or "OFF_DELAYED")
            if lease.pending then
                settling={phase="returning",widget=w,want=lease.pending.want,base=p.base,
                    deadline=lease.pending.deadline,before=lease.pending.before,heroId=p.heroId,
                    when=lease.pending.when,hero=p.hero}
            end
            local m,e=lease.manual,lease.error
            lease={manual=m,error=e}
        end
    end
end
local function permissions(me)
    if not view.thr then return "missing" end
    if lease.error then return "error" end
    if lease.manual then return "manual" end
    if lease.pending or settling then return "pending" end
    if state.legacy then return "conflict" end
    if view.boots and not controls.boots:Get() then return "preview" end
    if view.native==false then return "disabled" end
    if view.native==nil then return "unknown" end
    if state.invalidWindow then return "waiting" end
    if has(me,"MUTED") then return "muted" end
    local _,_,issue=state.range()
    if issue then return issue end
    return "ok"
end
local function commit(ctx,desired,reason)
    local before=view.thr
    local w=observe()
    if not w or before~=view.thr or lease.manual or lease.pending then return end
    if state.seq~=ctx.seq or state.life~=ctx.life or state.epoch~=ctx.epoch or state.lastWrite==ctx.tickId then
        state.dirty=true
        return
    end
    if not controls.enable:Get() or GameRules.IsPaused() or not readyHero(ctx.hero)
        or index(Heroes.GetLocal())~=state.heroId or not sameForm(ctx.hero) then
        interruptLower()
        state.due=nil
        return
    end
    view.native=readMenu("Enable",false)
    if permissions(ctx.hero)~="ok" then return end
    state.lastWrite=ctx.tickId
    setThreshold(w,desired,reason)
end
local function pollLegacy(now)
    if state.checkAt and now<state.checkAt and state.menuOpen==Menu.Opened() then return end
    state.menuOpen=Menu.Opened()
    state.checkAt=now+1
    local legacy=readMenu("Включить фикс для абуза армлета",false)==true
    if legacy~=state.legacy then
        state.legacy=legacy
        widgets.enable:ToolTip(legacy and "at_conflict" or "at_enable_tip")
        state.due=nil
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
        local dt=s.at and now-s.at
        -- A changing stack count changes damage, not necessarily its schedule.
        -- Keep a separate clock only for a known cadence and a single source.
        local def=defs[name]
        local period=def and (type(def.period)=="string" and value(a,def.period) or def.period)
        if finite(period) and period>.055 and period<=4.1 then
            local slack=min(.055,period*.17)
            local same=s.source==source and s.name==name and s.ability==a and s.step==period
            if same and not s.same and dt and math.abs(dt-period)<=slack then
                s.beats=min(12,(s.beats or 1)+1)
                s.scatter=max(math.abs(dt-period),(s.scatter or 0)*.75)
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
        if obs and (obs.name~=name or obs.expires<c.now or obs.at>c.now or (valid(caster) and index(caster)~=obs.source)) then obs=nil end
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
        if s.pct then
            local health=hasFlag(s,"current") and Entity.GetHealth(c.hero) or Entity.GetMaxHealth(c.hero)
            if not finite(health) or health<=0 then return end
            local pct=value(a,s.pct)
            if name==spear and (pct<=0 or raw<=0) then unknown(c,name) end
            raw=raw+health*pct*.01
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
        return raw,step,kind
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
        planner.phase(c,damage,step,blocked,finish,low,high)
        for i=1,low do c:add(name,"dot",id,damage,nil,name,kind,false) end
        c.dotDamage,c.dotTicks=c.dotDamage+low*damage,c.dotTicks+low
    end
    local function project(c,id,name,kind,amount,step,anchor,stop,measured,stacks,regular,spread)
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
            local damage=measured and (mult>0 and amount or 0) or amount*mult
            if damage>0 then
                local instant=eta
                if uncertainPhase then
                    instant=nil
                    planner.phase(c,damage,step,max(0,eta-step),eta,1,1)
                end
                local previous=#c.rows
                c:add(name,"dot",id,damage,instant,name,kind,false)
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
            if not c.wake or at<c.wake then c.wake=at end
        end
    end
    local function apply(c,g)
        local s,obs=g.spec,g.obs
        if obs then obs.seen=serial obs.bound=true end
        if s then
            local raw,period,kind=estimate(c,g)
            if raw then
                if hasFlag(s,"partial") then c.dotPartial=true end
                local anchor=g.born
                local synced=obs and not obs.same and obs.ability==g.a and obs.step==period
                    and (obs.beats or 0)>=2 and obs.at+period>c.now+.00001
                    and (not finite(g.born) or g.born<=obs.at+c.tick)
                local spread
                if synced then
                    anchor=obs.at
                    spread=max(c.tick,obs.scatter or 0)
                    c.syncedDots=c.syncedDots+1
                end
                local rolling=not synced and ((hasFlag(s,"stacks") and (g.count~=1 or g.instances>1))
                    or (hasFlag(s,"conditional") and (g.count>1 or g.instances>1)))
                local regular=g.instances==1 and not (hasFlag(s,"partial") or hasFlag(s,"stacks")
                    or hasFlag(s,"conditional") or hasFlag(s,"ramp") or hasFlag(s,"increase")
                    or hasFlag(s,"current") or hasFlag(s,"trail") or hasFlag(s,"aura"))
                project(c,g.id,g.name,kind,raw,period,anchor,g.stop,false,rolling,regular,spread)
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
            apply(c,g)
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
        return bits and bits & flag~=0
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
    function bonus.launch(u,me,orb,eta)
        local p=bonus.prepare(u,me)
        if not p then return end
        for i=0,23 do
            local a=NPC.GetAbilityByIndex(u,i)
            if a then bonus.inspect(p,u,me,a,orb==a) end
        end
        if orb then bonus.inspect(p,u,me,orb,true) end
        p.committed=native(u,me,eta,true,false)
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
        local method=extra>0 and "formula" or nil
        local s=memory[p.id]
        if s and s.unit==u and not p.broken and c.now>=s.time and c.now-s.time<=s.ttl then
            local learned=0
            for name,r in pairs(s.parts) do
                if proven(s,r,c.now) and (not orbs[name] or (p.orb==name and orbReady))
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
        return base+extra,extra,method
    end
    function bonus.hit(...)
        local ok,total,extra,how=pcall(estimate,...)
        if ok then return total,extra,how end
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
        return mask and bits and bits & mask ~= 0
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
        local launch = max(available, s.free+s.face, walk) + windup
        if s.flight and finite(s.flight.latest) then
            launch = max(launch, s.flight.latest + p - ctx.now)
        end
        local speed = NPC.IsRanged(u) and num(read(NPC.GetAttackProjectileSpeed, u)) or 0
        local travel = speed > 0 and min(s.d, reach) / speed or 0
        if launch + travel > ctx.horizon then return end
        s.p, s.launch, s.travel, s.gap, s.windup = p, launch, travel, gap, windup
        if gap>0 then s.walkBegin,s.walkEnd=max(s.free,s.root),walk end
    end
    local function spellPlan(s, a, item)
        if not live(a) then return end
        if not item and (Ability.GetLevel(a) <= 0 or Ability.IsPassive(a) or Ability.IsHidden(a)) then return end
        if item and not itemEnabled(a) then return end
        local name = Ability.GetName(a)
        if settings.NUKE_SKIP[name] or (s.flight and s.flight.spells and s.flight.spells[name]) then return end
        local phase = not item and read(Ability.IsInAbilityPhase, a)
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
        if phase then
            local release = read(Ability.GetCastStartTime, a)
            if finite(release) and release>=ctx.now then cp=math.min(cp,release-ctx.now) end
            start = 0
            if s.d > range + settings.RANGE_PAD then return end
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
        s.options[#s.options+1]={name=name,class=k,eta=eta,damage=damage,raw=n,leave=leave,
            start=start,occupies=occupies,punch=punch,started=phase}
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
        for slot=0,7 do
            if from and launch>from+1e-6 and launch-s.windup<to then
                launch=max(launch,to+s.windup)
            end
            local eta=launch+s.travel
            if eta>c.horizon+1e-6 then return total end
            local value=s.attack*crit(s.sources,launch)*c:mult("phys",eta,true)
            if value>0 then
                local extra,method
                if s.bonus then
                    value,extra,method=bonus.hit(c,s.bonus,s.u,value,eta,slot+(s.flight and s.flight.attack or 0),launch,false)
                end
                total=total+value
                if emit then
                    c:add(s.name,s.kind,s.id,value,eta,"attack","phys",false,extra,method)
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
        if s.attack>0 then
            s.sources=criticals(s.u)
            s.alt=c.debug and s.gap>0 and chase(s)
        end
        if not s.options then
            strikes(s,nil,0,true)
            return
        end
        local best=strikes(s,nil,0,false)
        local winner,shift,amount=nil,0,0
        for _,q in ipairs(s.options) do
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
            c:add(s.name,s.kind,s.id,amount,winner.eta+shift,winner.name,winner.class,false)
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
            if ctx.debug then combo(s) end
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
        casts[#casts + 1] = {
            sid = sid, aid = aid, name = NPC.GetUnitName(u), spell = spell, seq = serial,
            born = now, cp = cp, untilTime = now + cp + 3 * duration(), attempts = 0,
            phase = Ability.IsInAbilityPhase(a)
        }
    end

    function events.animationEnd(data, hero, now)
        if #casts == 0 or not data then return end
        local sid = index(data.unit)
        for i = 1, #casts do
            local c = casts[i]
            if c.sid == sid then c.ended = now end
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
                    c.phase, c.lost = true, nil
                    ctx.hint = c.spell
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
                if p.closed then
                    if (p.landed or p.hit)+settings.PROJ_GRACE>=ctx.now then ctx.recentImpact = true end
                elseif eta > ctx.horizon + 1e-6 then
                    local due = ctx.now+eta-ctx.horizon
                    if not ctx.wake or due < ctx.wake then ctx.wake = due end
                else
                    eta = math.max(0, eta)
                    if p.attack then f.attack = f.attack + 1 end
                    local amount = p.raw * ctx:mult(p.kind, eta, p.attack)
                    if amount > 0 then
                        local extra,method
                        if p.bonus then
                            local u=Entity.Get(p.sid)
                            local slot=0
                            for _,other in ipairs(shots) do
                                if other~=p and other.attack and other.sid==p.sid and not other.closed
                                    and other.hit>=ctx.now and other.hit<p.hit then slot=slot+1 end
                            end
                            amount,extra,method=bonus.hit(ctx,p.bonus,u,amount,eta,slot,0,true)
                        end
                        if p.spell=="item_brick" then
                            ctx.brickDamage=ctx.brickDamage+amount
                            ctx.barrierDamage=ctx.barrierDamage+(p.barrierDamage or 0)
                            if not p.barrierDamage or p.kind~="phys" then ctx.barrierUncertain=true end
                        end
                        local n=#ctx.rows
                        ctx:add(p.name, "projectile", p.sid, amount, eta, p.spell, p.kind, true,extra,method)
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
        if blockedUntil and ctx.now <= blockedUntil then ctx.incomplete = true end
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
            if ctx.debug or (controls.pill:Get() and controls.pill_cause:Get()) then
                collectCasts(ctx, duration())
            else casts = {} end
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
function Snapshot:add(name,kind,id,dmg,eta,source,class,flight,extra,method)
    if not finite(dmg) or dmg<=0 or (eta and eta>self.horizon+0.00001) then return end
    local n=#self.rows+1
    if n>192 then self.incomplete=true return end
    local r=self.pool[n]
    if not r then r={} self.pool[n]=r end
    r.name,r.kind,r.sourceID,r.window=name,kind,id,dmg
    r.eta,r.src,r.class,r.flight=eta,source,class,flight
    r.extra,r.method=extra or 0,method
    r.shift,r.spread=0,0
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
    c.wake,c.hint,c.gapRisk=nil,nil,false
    c.combo,c.chase,c.phase,c.splash,c.linear=0,0,0,0,0
    c.phaseSource=nil
    c.dotDamage,c.dotTicks,c.spears,c.dotActive,c.dotPartial,c.dotUnknown=0,0,0,false,false,nil
    c.dotMinTicks,c.dotMaxTicks,c.dotExtra=0,0,0
    c.phases,c.phaseCount,c.phaseOverflow=c.phases or {},0,false
    c.syncedDots,c.phaseSource=0,nil
    c.plan,c.planBlocked=nil,false
    c.planWindow,c.jitter,c.calibrated=nil,nil,false
    c.etaSpread,c.clockSource=0,"base"
    c.poolP,c.poolM,c.poolA,c.barrierTotal=nil,nil,nil,nil
    c.bonusDamage,c.spearRaw,c.spearMods,c.nativeCalls=0,0,0,0
    c.dotDirty=state.dotDirty
    state.dotDirty=nil
    c.recentImpact=false
    c.rate,c.drain,c.shield,c.smooth=0,0,0,nil
    c.invul=immunity(hero,"INVULNERABLE")
    c.banish=immunity(hero,"OUT_OF_GAME")
    c.magicImmune=immunity(hero,"MAGIC_IMMUNE")
    c.attackImmune=immunity(hero,"ATTACK_IMMUNE")
    local phys,magic=NPC.GetArmorDamageMultiplier(hero),NPC.GetMagicalArmorDamageMultiplier(hero)
    if not finite(phys) or not finite(magic) then c.incomplete=true end
    c.phys=held(hero,"phys",math.max(0,number(phys,1)),now)
    c.magic=held(hero,"magic",math.max(0,number(magic,1)),now)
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
            local radius=hero and controls.radius:Get() or settings.UNIT_RADIUS
            local d=distance(u,c.hero)
            if not finite(d) then c.incomplete=true
            elseif d<=radius then consider(c,u,r.kind) end
        end
    end
end
local function scan(c)
    local u=c.hero
    local pos=origin(u)
    if not pos then c.incomplete=true return end
    local enemy=Enum.TeamType.TEAM_ENEMY
    local heroes=Entity.GetHeroesInRadius(u,controls.radius:Get(),enemy,false,true)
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

-- Observe the native module passively. An ACK is a slider readback, not a toggle.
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
    end
    function planner.bound(hp,low,high)
        if not low or not high or not finite(hp) then return "unknown" end
        if low>=high then return "fixed" end
        if hp<low then return "below_min" end
        if hp>high then return "above_max" end
        if hp==high or hp==low then return "edge" end
        return "crossable"
    end
    function planner.control(hp,low,high,t)
        local bound=planner.bound(hp,low,high)
        if bound~="crossable" then return bound,bound end
        if not finite(t) then return bound,"unknown" end
        if t<hp then return bound,"raise_available" end
        if t==hp then return bound,"at_slider" end
        return bound,"already_below"
    end
    function planner.monitor(t,hp,dt,hero)
        local s=state.cycle
        local ack=state.sliderAck
        state.sliderAck=nil
        if not state.debug or not s or s.badFrame or not finite(hp) or permissions(hero)~="ok" then
            state.probe=nil
            return
        end
        local q=state.probe
        if not q or q.epoch~=state.epoch or t<q.t or t-q.t>max(.15,2*dt+.001) then
            q={epoch=state.epoch,t=t}
            state.probe=q
        end
        local p=q.pending
        if p then
            local r=s.ramp
            if t-p.at>1.3 or (view.thr~=p.T and not p.off and not p.kind) then
                trace("event=GATE_RESULT seq=%d via=%s result=%s off_ms=%d T=%d",
                    p.seq,p.via,t-p.at>1.3 and "no_confirmed_cycle" or "threshold_changed",ms(p.off),p.T)
                q.pending=nil
            end
        end
        local raise=ack and ack.epoch==state.epoch and ack.on and finite(ack.hp) and ack.before<ack.hp and ack.value>ack.hp
        local fall=q.on and q.T==view.thr and finite(q.T) and view.itemOn and hp<q.T
            and (q.hp>q.T or (q.hp==q.T and q.side=="above"))
        if raise or (fall and not s.ramp and s.cap==q.cap) then
            local via=raise and ((ack.t>ack.issued and hp~=ack.hp) and "mixed" or "slider") or "health"
            if not q.pending then
                q.pending={at=raise and ack.t or t,via=via,seq=raise and ack.seq or state.seq,T=view.thr,
                    count=s.visible+s.inferred}
                trace("event=GATE seq=%d item=%s via=%s hp=%.1f T=%d",q.pending.seq,view.itemName,via,
                    raise and ack.hp or hp,view.thr)
            end
        end
        p=q.pending
        if p then
            if q.on and not view.itemOn and not p.off then p.off=t-p.at end
            local r=s.ramp
            if r and r.at>=p.at and r.kind~="activation" then
                p.kind=r.kind
                p.active=r.active-p.at
                if r.first then p.gain=r.first-p.at end
            end
            if s.visible+s.inferred>p.count and p.kind then
                trace("event=GATE_RESULT seq=%d item=%s via=%s result=%s off_ms=%d active_ms=%d gain_ms=%d full_ms=%d",
                    p.seq,view.itemName,p.via,p.kind,ms(p.off),ms(p.active),ms(p.gain),ms(t-p.at))
                q.pending=nil
            end
        end
        local side=nil
        if view.itemOn and finite(view.thr) then
            if hp>view.thr then side="above"
            elseif hp<view.thr then side="below"
            elseif q.on and q.T==view.thr and s.cap==q.cap then side=q.side end
        end
        q.t,q.on,q.hp,q.cap,q.T,q.side=t,view.itemOn,hp,s.cap,view.thr,side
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
            planner.sample(r,t,dt,step)
            trace("event=RECOVERY t=%.3f kind=%s item=%s steps=%d first_ms=%.0f full_ms=%.0f visible=%d inferred=%d",
                t,r.kind,view.itemName,r.steps,s.firstDelay*1000,s.duration*1000,s.visible,s.inferred)
            s.ramp=nil
        end
        return true
    end
    local function observeNet(s,hp,cap,t,dt)
        if not s.time then return end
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
        if changed then
            state.samples=nil
            s.pulse,s.regen=nil,nil
            if state.debug then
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
    local function gains(s,now,eta,c)
        local r=s.ramp
        local gain,net=0,0
        if r and r.active and s.on then
            local untilHit=now-r.active+eta
            local stop=stageAt(untilHit-(r.first and 0 or s.late or 0))
            if r.first then stop=min(stop,stageAt(now-r.first+step+eta)) end
            gain=max(0,granted(s,r,stop)-granted(s,r,r.stage))
        end
        if s.regen and now-s.pulse<=step+.001 then
            local pulses=max(0,math.floor((now+eta-s.pulse-.001)/step))
            if c and c.dotActive then
                -- Do not learn DoT losses as drain or project a heal through
                -- uncertain impacts. Delay the first credit by a server tick.
                if s.regen<=0 or (s.run or 0)<3 or s.hp>=s.cap or s.profileUnknown
                    or s.hurt or c.dotPartial or c.dotUnknown or c.incomplete or c.uncertainTime
                    or c.contactUncertain or c.barrierUncertain or c.brickDamage>0 then
                    return gain,0
                end
                pulses=clamp(math.floor((now+eta-s.pulse-c.tick-.001)/step),0,3)
            end
            net=s.regen*pulses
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
    local function projectBudget(c,s,last)
        if last==0 or c.need<=0 or not s or s.badFrame then return end
        -- Missing impact times, mixed barrier damage or uncertain contacts
        -- cannot justify a lower threshold. Preserve the raw estimate.
        if c.incomplete or c.uncertainTime or c.dotPartial or c.dotUnknown or c.contactUncertain
            or c.barrierUncertain or c.brickDamage>0 or c.resetUnknown or c.recentImpact
            or s.hp<=0 or s.cap<s.hp then return end
        local hp,cap=s.hp,s.cap
        local phys,magic,all=0,0,0
        local reserve=controls.margin:Get()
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
        local lossRate=not c.dotActive and s.on and not s.ramp and max(0,c.rate) or 0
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
        c.pressure,c.batches,c.shield,c.itemGrowth,c.healing,c.drain=c.need,0,0,0,0,0
        c.minProjected=s and s.hp or 0
        c.packet,c.packetCount,c.byHit,c.resetHP,c.restored,c.netGain=nil,0,nil,nil,nil,nil
        c.risk,c.gapRisk,c.uncertainTime,c.protect=nil,false,false,false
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
        elseif c.resetHP and c.resetHP<=damage and s.hp<=settings.THR_MAX+controls.margin:Get() then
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

-- Single-cycle alternatives. The native slider is the only actuator.
do
    local max,min,floor=math.max,math.min,math.floor
    local step=settings.ABUSE_RECOVER/6
    function planner.phase(c,d,stepSize,a,b,lo,hi)
        if c.phaseCount>=32 then c.phaseOverflow=true return end
        local i=c.phaseCount+1
        local r=c.phases[i] or {}
        c.phases[i],c.phaseCount=r,i
        r.damage,r.step,r.a,r.b,r.lo,r.hi=d,stepSize,a,b,lo,hi
    end
    -- Reuse the same bounded scratch space for all branches and replays.
    local groups,order={},{}
    local gen,last,n,total,hits,missing,overlap
    local function clear()
        gen=(gen or 0)+1
        last,n,total,hits,missing,overlap=0,0,0,0,false,false
    end
    local function put(dt,eta,dmg,kind,typed,shot,dot,net)
        if not finite(eta) or not finite(dmg) or (dmg<=0 and not net) then missing=true return end
        local i=recovery.bucket(eta,dt)
        if i>192 or hits>=192 then missing=true return end
        local g=groups[i]
        if not g then g={} groups[i]=g end
        if g.gen~=gen then
            g.gen,g.eta,g.damage,g.p,g.m,g.cover=gen,eta,0,0,0,0
            g.shot,g.dot,g.net=false,false,0
        end
        g.net=g.net+(net or 0)
        g.shot,g.dot=g.shot or shot,g.dot or dot
        if g.shot and g.dot then overlap=true end
        g.eta,g.damage=min(eta,g.eta),g.damage+dmg
        if kind=="phys" then g.p=g.p+typed elseif kind=="magic" then g.m=g.m+typed end
        if kind=="phys" or kind=="magic" or kind=="pure" then g.cover=g.cover+typed end
        last,total,hits=max(last,i),total+dmg,hits+(net and 0 or 1)
    end
    local function collect(c,mode)
        clear()
        local shot,largest
        for _,r in ipairs(c.rows) do
            if r.flight and finite(r.eta) then
                if mode=="burst" then
                    if not largest or r.window>largest then shot,largest=r.eta,r.window end
                else shot=min(shot or r.eta,r.eta) end
            end
            if finite(r.eta) and (mode or r.flight or r.kind=="dot") then
                local eta=r.eta
                if mode=="early" then eta=eta-(r.spread or 0)
                elseif mode=="late" then eta=eta+(r.spread or 0) end
                put(c.tick,max(0,eta),r.window,r.class,max(0,r.window-(r.extra or 0)),r.flight,r.kind=="dot")
            elseif not finite(r.eta) and r.kind~="dot" then missing=true end
        end
        if not mode then return end
        -- Each unknown-phase series replaces its untimed rows exactly once.
        for i=1,c.phaseCount do
            local r=c.phases[i]
            local start,count=r.a,r.hi
            if mode=="late" then
                start,count=r.b-(r.lo-1)*r.step,r.lo
            elseif (mode=="align" or mode=="burst") and shot and shot>=r.a and shot<=r.b then
                start=max(r.a,shot-floor((shot-r.a+.000001)/r.step)*r.step)
            end
            for j=0,count-1 do
                local at=start+j*r.step
                if at>r.b+.00001 then break end
                put(c.tick,at,r.damage,nil,0,false,true)
            end
        end
    end
    -- Compute barrier consumption once in time order. Each alternative
    -- receives the same post-barrier trace. No barrier credit in hit replays.
    local function prepare(c,s)
        local phys,magic,all=c.poolP,c.poolM,c.poolA
        local pulse=s.regen and (s.run or 0)>=3
            and s.pulse and c.now-s.pulse<=step+.001
        local prev=0
        for i=1,last do
            local g=groups[i]
            if g and g.gen==gen then
                local p,m=min(phys,g.p),min(magic,g.m)
                local a=min(all,max(0,g.cover-p-m))
                phys,magic,all=phys-p,magic-m,all-a
                g.loss=g.damage-p-m-a
                local gain,net=recovery.gains(s,c.now,g.eta,c)
                if not pulse then net=0 end
                g.gain,g.delta=gain,net-prev+g.net
                prev=net
                n=n+1
                order[n]=g
            end
        end
    end
    local function simulate(c,s,reset)
        local hp,cap,profile=s.hp,s.cap,s.profile
        local low,granted,used=hp,0,false
        for i=1,n do
            local g=order[i]
            if reset and not used and g.eta>=reset-.00001 then
                local old=c.granted+granted
                hp,cap=max(1,hp-old),cap-old
                low,granted,used=min(low,hp),0,true
            end
            local gain=used and profile[clamp(floor((g.eta-reset-.001)/step),0,6)] or g.gain
            cap=cap+gain-granted
            local delta=g.delta
            if used then delta=math.min(0,delta) end
            hp=min(cap,max(1,hp+gain-granted+delta))-g.loss
            if hp<=0 then return 0,0,g.eta end
            low,granted=min(low,hp),gain
        end
        return hp,low,nil
    end
    local function simulateHoldRaw(c,s)
        local hp,cap=s.hp,s.cap
        local granted=0
        for i=1,n do
            local g=order[i]
            local gain=g.gain
            cap=cap+gain-granted
            hp=min(cap,max(1,hp+gain-granted+g.delta))-g.damage
            if hp<=0 then return 0 end
            granted=gain
        end
        return hp
    end
    local function trial(c,s,r,delay)
        local at=delay+c.planWindow
        r.hp,r.low,r.dead=simulate(c,s,at)
        r.late=simulate(c,s,at+c.jitter)
        r.delay=delay
        r.worst=min(r.hp,r.late)
        r.fragile=(r.hp>0)~=(r.late>0)
    end
    local function compare(c,s,out,search)
        prepare(c,s)
        out.groups,out.hits,out.damage,out.overlap,out.missing=n,hits,total,overlap,missing
        out.hold=out.hold or {}
        local h=out.hold
        h.hp,h.low,h.dead=simulate(c,s)
        out.holdNoShield=simulateHoldRaw(c,s)
        out.bestHP,out.bestDelay,out.safeTicks,out.bestNow=h.hp,nil,0,h.hp
        out.now,out.nextTick,out.after=out.now or {},out.nextTick or {},out.after or {}
        trial(c,s,out.now,0)
        trial(c,s,out.nextTick,c.tick)
        trial(c,s,out.after,n>0 and (recovery.bucket(order[1].eta,c.tick)*c.tick) or c.tick)
        out.fragile=out.now.fragile
        if not search or n==0 then return end
        local untilHit=order[n].eta-c.planWindow
        local count=min(24,floor(untilHit/c.tick+.00001))
        if count>=24 and untilHit>=25*c.tick then out.missing=true end
        out.candidate=out.candidate or {}
        for k=0,count do
            local r=k==0 and out.now or k==1 and out.nextTick or out.candidate
            if k>1 then trial(c,s,r,k*c.tick) end
            out.bestNow=max(out.bestNow,r.hp,r.late)
            if r.fragile then out.fragile=true end
            if r.worst>0 and r.delay+c.jitter<untilHit then
                -- Check intermediate whole ticks too when jitter is large.
                for j=1,min(8,math.ceil(c.jitter/c.tick)-1) do
                    local alt=simulate(c,s,r.delay+c.planWindow+j*c.tick)
                    r.worst=min(r.worst,alt)
                    if r.worst<=0 then break end
                end
                if r.worst>0 then
                    out.safeTicks=out.safeTicks+1
                    if r.worst>out.bestHP then out.bestHP,out.bestDelay=r.worst,r.delay end
                end
            end
        end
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
            local known=c and c.plan and not c.plan.partial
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
        local a=state.episode
        if not a then return end
        local broken=t<a.last or t-a.last>max(.15,dt*2+.001)
        a.last=t
        if finite(hp) then a.low=min(a.low,hp) end
        if dead or broken or t>=a.stop then
            trace("event=EPISODE seq=%d item=%s outcome=%s start_hp=%.1f min_hp=%.1f hold=%.1f now=%.1f known=%.1f extra=%.1f contacts=%d writes=%d visible=%d inferred=%d",
                a.seq,a.item,broken and "gap" or dead and "death" or "alive_at_horizon",a.hp,a.low,a.hold,a.now,a.known,
                a.extra,(state.contacts or 0)-a.contacts,(state.requests or 0)-a.writes,
                max(0,(state.cycle and state.cycle.visible or 0)-a.visible),
                max(0,(state.cycle and state.cycle.inferred or 0)-a.inferred))
            state.episode=nil
        end
    end
    local function episode(c,p,s)
        if state.episode or p.known.hits==0 or (s.hp>settings.THR_MAX and p.known.hold.hp>0) then return end
        state.episode={seq=c.seq,item=view.itemName,hp=s.hp,low=s.hp,last=c.now,stop=c.now+c.horizon,
            known=p.confirmed,extra=max(0,c.need+c.dotExtra-p.confirmed),now=p.known.now.hp,hold=p.known.hold.hp,
            contacts=state.contacts or 0,writes=state.requests or 0,visible=s.visible,inferred=s.inferred}
        for i=1,min(n,12) do
            local g=order[i]
            trace("event=EPISODE_GROUP seq=%d at_ms=%d loss=%.1f raw=%.1f dot=%s flight=%s",
                c.seq,ms(g.eta),g.loss,g.damage,tostring(g.dot or false),tostring(g.shot or false))
        end
    end
    local function logPlan(c,p,blocked)
        local a,b=p.known,p.all
        local key=p.bound..tostring(blocked)..tostring(a.now.fragile)..tostring(a.now.dead~=nil)
            ..tostring(a.hold.dead~=nil)..tostring(p.overlap)..(p.reason or "-")..(c.phaseSource or "-")
        if state.planLog==key and c.now<(state.planAt or 0) then return end
        state.planLog,state.planAt=key,c.now+.3
        trace("event=PLAN seq=%d item=%s bound=%s control=%s known=%.1f possible_extra=%.1f groups=%d hold=%.1f now=%.1f next=%.1f after=%.1f delayed=%.1f best_ms=%d best_hp=%.1f safe_ticks=%d all_hp=%.1f early=%.1f late=%.1f aligned=%.1f overlap=%s window_ms=%d jitter_ms=%d slack_ms=%d calibrated=%s partial=%s deferred=%s clock=%s spread_ms=%d worst_hp=%.1f reason=%s effect=%s synced=%d",
            c.seq,view.itemName,p.bound,p.control,a.damage,p.potential,a.groups,a.hold.hp,a.now.hp,a.nextTick.hp,a.after.hp,a.now.late,
            ms(a.bestDelay),a.bestHP,a.safeTicks,b.now.hp,p.early,p.late,p.aligned,tostring(p.overlap),ms(c.planWindow),
            ms(c.jitter),c.first and c.planWindow and ms(c.first-c.planWindow) or -1,tostring(c.calibrated),tostring(p.partial),tostring(blocked),c.clockSource,ms(c.etaSpread),p.worstHP,
            p.reason or "-",c.dotUnknown or c.phaseSource or "-",c.syncedDots)
    end
    function planner.evaluate(c,low,high,t,want)
        local s=state.cycle
        if not s or s.badFrame or not s.on or s.profileUnknown or s.hp<=0 or s.hp>s.cap then return false end
        planner.window(c,s)
        if c.need<=0 and c.phaseCount==0 then return false end
        local noShieldInfo=false
        if not c.poolP then
            c.poolP,c.poolM,c.poolA=0,0,0
            if NPC.GetBarriers then
                local ok,x,y,z=pcall(recovery.pools,c.hero)
                if ok then c.poolP,c.poolM,c.poolA=x,y,z else noShieldInfo=true end
            else noShieldInfo=true end
        end
        local p=c.planBuffer or {known={},mixed={},slow={},sync={},burst={}}
        c.planBuffer=p
        c.granted=s.ramp and (s.ramp.stage==6 and s.profile[6] or s.profile[s.ramp.stage]+s.ramp.extra) or s.profile[6]
        p.bound,p.control=planner.control(s.hp,low,high,t)
        collect(c,nil)
        local a=p.known
        compare(c,s,a,true)
        p.confirmed=a.damage
        if state.debug then episode(c,p,s) end
        p.all=a
        if c.phaseCount>0 or a.hits<#c.rows or c.etaSpread>0 then
            collect(c,"early")
            compare(c,s,p.mixed,false)
            p.all=p.mixed
        end
        local b=p.all
        p.potential=max(0,b.damage-a.damage)
        p.early,p.late,p.aligned=b.now.hp,b.now.hp,b.now.hp
        p.overlap=b.overlap
        p.reason=c.phaseOverflow and "phase_limit" or c.dotUnknown and "unknown_effect"
            or c.resetUnknown and "hp_sync" or c.incomplete and "snapshot"
            or c.contactUncertain and "unconfirmed_contact"
            or (noShieldInfo or c.barrierUncertain or c.brickDamage>0) and "barrier"
            or c.phaseCount>0 and "tick_phase" or c.dotPartial and "dot_estimate"
            or c.uncertainTime and "untimed" or (a.missing or b.missing) and "coverage" or nil
        p.worstHP,p.holdFloor=min(a.now.worst,b.now.worst),min(a.hold.hp,b.hold.hp)
        p.holdNoShield=min(a.holdNoShield,b.holdNoShield)
        if c.phaseCount>0 or c.etaSpread>0 then
            collect(c,"late")
            compare(c,s,p.slow,false)
            collect(c,"align")
            compare(c,s,p.sync,false)
            p.late,p.aligned=p.slow.now.hp,p.sync.now.hp
            p.overlap=p.overlap or p.sync.overlap or p.slow.overlap
            p.worstHP=min(p.worstHP,p.slow.now.worst,p.sync.now.worst)
            p.holdFloor=min(p.holdFloor,p.slow.hold.hp,p.sync.hold.hp)
            p.holdNoShield=min(p.holdNoShield,p.slow.holdNoShield,p.sync.holdNoShield)
            if p.slow.missing or p.sync.missing then p.reason=p.reason or "coverage" end
            if c.phaseCount>0 and a.hits>1 then
                collect(c,"burst")
                compare(c,s,p.burst,false)
                if p.burst.missing then p.reason=p.reason or "coverage" end
                p.worstHP=min(p.worstHP,p.burst.now.worst)
                p.holdFloor=min(p.holdFloor,p.burst.hold.hp)
                p.holdNoShield=min(p.holdNoShield,p.burst.holdNoShield)
                p.overlap=p.overlap or p.burst.overlap
            end
        end
        p.partial=p.reason~=nil
        -- Native slider guard. Never suppress on estimates alone or barrier pools with unknown expiry.
        local blocked=not p.partial and not s.ramp and not c.recentImpact
            and p.bound=="crossable" and t>=low and t<s.hp and want>=s.hp
            and a.hits>=2 and p.holdFloor>0 and p.holdNoShield>0
            and a.now.dead~=nil and a.now.late<=0 and not a.missing
        p.blocked=blocked
        c.plan=p
        if state.debug then logPlan(c,p,blocked) end
        return blocked
    end
    -- Replay damage already taken (after mitigation) from a stable snapshot.
    -- Do not mix frames from different lives, shifts in max HP or a late hit.
    function planner.review(row,count,t,truncated,write)
        local s=state.cycle
        local function unsure(reason) write("DEATH_REVIEW","result=insufficient_data reason=%s",reason) end
        if not s or not s.on or s.ramp or s.badFrame or s.profileUnknown or truncated then return unsure("state") end
        local base,prev,idx
        for i=1,count do
            local r=row(i)
            if r.kind=="FRAME" and t-r.t<=.95 and r.t<=t then
                if r.epoch~=state.epoch or r.on~=true or r.native~=true or r.maxHP~=s.cap or r.cycle~="-"
                    or r.unsynced or (prev and (r.t-prev>.15 or r.t<prev)) then
                    base=nil
                elseif not base and r.win and r.horizon and t-r.t<=r.horizon+.001 and r.before and r.hp>0 then
                    base,idx=r,i
                end
                prev=r.t
            end
        end
        if not base or not prev or t-prev>.15 then return unsure("no_stable_window") end
        clear()
        local at,prior,acc=nil,base.t,0
        local previous,netSum,spent=base,0,0
        for i=idx+1,count do
            local r=row(i)
            if r.t<prior or r.t>t+.001 then return unsure("order") end
            prior=r.t
            if r.kind=="HIT" then
                if r.t<=base.t or not finite(r.damage) then return unsure("boundary") end
                put(base.dt,r.t-base.t,r.damage,nil,0,false,false)
                acc=acc+r.damage
                at=r.t
            else
                if not finite(r.hp) or r.hp<=0 or r.hp>r.maxHP then return unsure("frame") end
                -- Reconcile successive frames using only net changes observed
                -- here. Never infer passive gain from missing damage at death.
                local delta=r.hp-previous.hp+(acc-spent)
                local pulses=max(1,math.ceil((r.t-previous.t-.001)/step))
                if delta < -12*pulses or delta>max(25,base.maxHP*.015)*pulses then return unsure("hp_mismatch") end
                if delta~=0 then
                    put(base.dt,r.t-base.t,0,nil,0,false,false,delta)
                    netSum=netSum+delta
                end
                previous,spent=r,acc
            end
        end
        if not at or t-at>max(.075,2*base.dt) or acc-spent<previous.hp or missing then return unsure("missing_lethal_hit") end
        local c={now=base.t,tick=base.dt,planWindow=base.win,jitter=base.jitter,
            poolP=0,poolM=0,poolA=0,granted=s.profile[6],dotActive=true,replay=true}
        local out={}
        compare(c,{hp=base.hp,cap=base.maxHP,profile=s.profile},out,true)
        local bound=planner.bound(base.hp,base.low,base.high)
        if out.missing or out.hold.hp>0 or bound=="unknown" or bound=="edge" then return unsure("coverage") end
        local result
        local chosen=base
        if out.bestHP>0 then
            -- A suggested future time can outlive the slider's useful range.
            -- Report only the range observed at that time, never causation.
            for i=idx+1,count do
                local r=row(i)
                if r.t>base.t+out.bestDelay+.00001 then break end
                if r.kind=="FRAME" then chosen=r end
            end
            bound=planner.bound(chosen.hp,base.low,base.high)
            if bound=="edge" or bound=="unknown" then return unsure("slider_boundary") end
            result=bound=="crossable" and "possible_alternative" or "threshold_limited"
        elseif out.bestNow>0 then result="insufficient_data"
        else result="no_survivor_in_model" end
        local chosenLow=chosen.low or base.low
        local chosenHigh=chosen.high or base.high
        local chosenT=chosen.after or chosen.before or base.before
        local cBound,cCtrl=planner.control(chosen.hp,chosenLow,chosenHigh,chosenT)
        local lastActionableSeq=-1
        for i=idx,count do
            local r=row(i)
            if r.kind=="FRAME" then
                local _,rc=planner.control(r.hp,r.low or base.low,r.high or base.high,r.after or r.before)
                if rc=="raise_available" then lastActionableSeq=r.seq end
            end
        end
        write("DEATH_REVIEW","result=%s seq=%d item=%s bound=%s T=%d hp=%.1f hits=%d loss=%.1f window_ms=%d jitter_ms=%d best_ms=%d best_hp=%.1f scope=one_reset observed_net=%.1f final_loss=%.1f chosen_seq=%d chosen_hp=%.1f chosen_T=%d chosen_bound=%s control=%s raise_could_cross=%s last_actionable_seq=%d",
            result,base.seq,base.item,bound,base.before,base.hp,hits,total,ms(base.win),ms(base.jitter),ms(out.bestDelay),out.bestHP,
            netSum,acc-spent,chosen.seq,chosen.hp,chosenT,cBound,cCtrl,tostring(cCtrl=="raise_available"),lastActionableSeq)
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
    local window=controls.hold:Get()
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
        and state.lastStatus==view.status and state.lastNative==view.native then return end
    state.lastReason,state.lastStatus,state.lastNative=view.why,view.status,view.native
    state.reportAt=c.now+0.5
    if c.need>0 then
        trace("event=BUDGET seq=%d groups=%d gross=%.1f drain=%.1f regen=%.1f item=%.1f shield=%.1f estimate=%.1f target=%s min_hp=%s",
            c.seq,c.batches,c.need,c.drain,c.healing,c.itemGrowth,c.shield,c.pressure,tostring(view.target),
            c.batches>0 and tostring(math.floor(c.minProjected)) or "-")
    end
    if c.packet then
        trace("event=IMPACT t=%.3f eta_ms=%.0f hit_group=%d hit_dmg=%.1f hp_before=%.0f item_gain=%.0f net_gain=%.0f reset_hp=%.0f risk=%s partial=%s",
            c.now,c.first*1000,c.packetCount,c.packet,c.byHit,c.restored,c.netGain,c.resetHP or -1,c.risk or "-",
            tostring(c.uncertainTime or c.dotPartial or c.incomplete or (c.plan and c.plan.partial) or false))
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
    trace("seq=%d tick=%d t=%.3f owner=%s native=%s item=%s scan=%d/%d quick=%s seen=%d active=%d leader=%s/%s need=%.1f W=%.3f H=%.3f target=%s T=%s why=%s incomplete=%s bonus=%.1f",
        c.seq,c.tickId,c.now,view.status,tostring(view.native),view.itemName or "?",state.started,state.finished,
        tostring(c.quick),c.seen,#c.rows,c.leader or "-",c.source or "-",c.need,c.window,c.horizon,
        tostring(view.target),tostring(view.thr),view.why,tostring(c.incomplete),c.bonusDamage)
    trace("shadow only T(pair,barrier if retained,hold,withoutDoT,drain,linear,chase)=%d/%d/%s/%d/%d/%d/%d phaseHP=%.1f splashHP=%.1f oldScore=%d rate=%.1f",
        threshold(c.need+c.combo),threshold(c.need-c.shield),tostring(c.smooth),threshold(c.need-c.dotDamage),
        threshold(c.need+c.drain),threshold(c.need+c.linear),threshold(c.need+c.chase),c.phase,c.splash,old,c.rate)
end
local soundPrototype=false
local function checkSound(c)
    if not soundPrototype or not controls.pill:Get() or not view.thr or view.status~="ok"
        or not Menu.VisualsIsEnabled() or c.incomplete then return end
    local delta=view.thr-c.need
    if delta>0 then
        state.safeSince=state.safeSince or c.now
        if c.now-state.safeSince>=1 then state.armed=true end
    else
        if state.armed and c.impact and c.now>=(state.soundAt or -math.huge) then
            state.soundAt=c.now+3
            Engine.PlayVol("sounds/npc/courier/courier_acknowledge.vsnd_c",.1)
        end
        state.safeSince,state.armed=nil,false
    end
end

do
    local nextIndex,count,buffer,session=0,0,{},0
    local last,wrappedAt,late
    local current,ackSeq,ackValue,activeRisk
    local cap=384
    local function write(tag,fmt,...)
        Log.Write(("[Armlet Pro "..BUILD.."] event="..tag.." life="..session.." ")..string.format(fmt,...))
    end
    function history.reset()
        nextIndex,count,last,wrappedAt,late=0,0,nil,nil,nil
        current,ackSeq,ackValue,activeRisk=nil,nil,nil,nil
    end
    function history.ack(seq,value)
        ackSeq,ackValue=seq,value
    end
    function history.finish()
        local r=current
        if not r or r.seq~=state.seq or r.kind~="FRAME" then return end
        r.phase,r.decision,r.native,r.after=view.status,view.why,view.native,view.thr
        r.ackSeq,r.ackValue=ackSeq,ackValue
        r.request=lease.pending and lease.pending.seq
        if r.phase~="ok" and r.phase~="pending" then activeRisk=nil end
    end
    local function reserve(kind,now)
        nextIndex=nextIndex%cap+1
        local r=buffer[nextIndex]
        if not r then r={} buffer[nextIndex]=r end
        if count==cap then wrappedAt=r.t end
        count=math.min(cap,count+1)
        r.kind,r.t,r.seq=kind,now,state.seq
        r.rows=nil
        return r
    end
    function history.frame(now,hp,maxHP,tick)
        late=nil
        local r=reserve("FRAME",now)
        current=r
        r.riskStart,r.request,r.decision,r.ackSeq,r.ackValue=nil,nil,nil,nil,nil
        r.lethal,r.atRisk,r.hitRisk,r.evidence=nil,nil,nil,nil
        r.low,r.high,r.epoch=nil,nil,state.epoch
        r.win,r.jitter,r.dt,r.plan=nil,nil,nil,nil
        r.tick,r.hp,r.maxHP,r.prev=tick,hp,maxHP,last and now-last or 0
        r.on,r.native,r.before=view.itemOn,view.native,view.thr
        r.item,r.phase=view.itemName,view.status
        r.frame=number(GlobalVars.GetAbsFrameTime(),0)
        r.net=state.lastPing
        r.after,r.target,r.need,r.horizon,r.dot,r.bonus,r.why=nil,nil,nil,nil,nil,nil,nil
        local s=state.cycle
        local ramp=s and s.ramp
        r.unsynced=not s or s.badFrame or s.profileUnknown
        r.cycle=ramp and ramp.kind or "-"
        r.stage=ramp and ramp.stage or -1
        r.visible,r.inferred=s and s.visible or 0,s and s.inferred or 0
        r.firstGain,r.fullGain=s and s.firstDelay,s and s.duration
        if ramp then
            r.firstGain,r.fullGain=ramp.first and ramp.first-ramp.at,nil
        end
        r.contacts=state.contacts or 0
        last=now
    end
    local function describe(r)
        return string.format("%s/%s=%.1f@%s[bonus=%.1f,%s]",r.hidden and "hidden" or r.name or "-",
            r.src or "-",r.window,finite(r.eta) and string.format("%.0f",r.eta*1000) or "?",
            r.extra or 0,r.method or "-")
    end
    function history.forecast(c)
        local r=current
        if not r or r.kind~="FRAME" or r.seq~=c.seq then return end
        r.after,r.target,r.need,r.horizon=view.thr,view.target,c.need,c.horizon
        r.pressure,r.drain,r.healing,r.growth,r.shield=c.pressure,c.drain,c.healing,c.itemGrowth,c.shield
        r.dot,r.bonus,r.why,r.phase=c.dotDamage,c.bonusDamage,view.why,view.status
        r.spears,r.raw,r.mods,r.unknown=c.spears,c.spearRaw,c.spearMods,c.dotUnknown
        r.predictor=bonus.predictor()~=nil
        r.first,r.second,r.quick,r.incomplete=c.first,c.nextGroup,c.quick,c.incomplete
        r.low,r.high=state.range()
        r.win,r.jitter,r.dt=c.planWindow,c.jitter,c.tick
        if c.plan then
            local a=c.plan.known
            r.plan=string.format(" hold=%.1f now=%.1f next=%.1f after=%.1f best_ms=%d best_hp=%.1f bound=%s deferred=%s plan_reason=%s effect=%s synced=%d",
                a.hold.hp,a.now.hp,a.nextTick.hp,a.after.hp,planner.ms(a.bestDelay),a.bestHP,c.plan.bound,tostring(c.planBlocked),
                c.plan.reason or "-",c.dotUnknown or c.phaseSource or "-",c.syncedDots)
        end
        r.lethal,r.atRisk,r.hitRisk,r.evidence=c.firstLethalAt,c.hpAtRisk,c.damageAtRisk,c.evidence
        if not r.lethal and c.risk=="hit" and finite(c.packet) and finite(c.byHit) then
            r.lethal,r.atRisk,r.hitRisk,r.evidence=c.first,c.byHit,c.packet,"estimate"
        end
        if finite(r.lethal) and finite(r.atRisk) and finite(r.hitRisk) and r.atRisk<=r.hitRisk then
            r.riskStart=activeRisk~=state.epoch
            activeRisk=state.epoch
        elseif not c.quick then
            activeRisk=nil
        end
        r.packet,r.group,r.byHit,r.reset=c.packet,c.packetCount,c.byHit,c.resetHP
        r.gain,r.netGain,r.risk,r.partial=c.restored,c.netGain,c.risk,c.uncertainTime or c.dotPartial or c.incomplete
            or c.barrierUncertain or c.contactUncertain or (c.plan and c.plan.partial) or false
        r.net=state.lastPing
        if #c.rows==0 then return end
        local rows=r.list or {}
        r.list=rows
        r.rows=math.min(10,#c.rows)
        r.more=#c.rows-r.rows
        for i=1,r.rows do
            local x=c.rows[i]
            local v=rows[i] or {}
            rows[i]=v
            v.name,v.src,v.window,v.eta=x.name,x.src,x.window,x.eta
            v.hidden,v.extra,v.method=x.hidden,x.extra,x.method
        end
    end
    local function fields(d)
        local u,a=d.source,d.ability
        local name=valid(u) and Entity.IsNPC(u) and not Entity.IsDormant(u) and NPC.IsVisible(u)
            and NPC.GetUnitName(u) or "unknown"
        local ability=valid(a) and Entity.IsAbility(a) and Ability.GetName(a) or "unattributed"
        return name,ability
    end
    function history.hurt(d)
        if not finite(d.damage) or d.damage<=0 or GameRules.IsPaused() then return end
        local t=GameRules.GetGameTime()
        if not finite(t) then return end
        if state.dead and late and t>=late and t-late<=.12 then
            local u,a=fields(d)
            write("DEATH_LATE","t=%.3f src=%s ability=%s damage=%.1f",t,u,a,d.damage)
            return
        end
        if not state.enabledItem then return end
        local r=reserve("HIT",t)
        r.source,r.ability=fields(d)
        r.damage=d.damage
    end
    local function ms(x) return finite(x) and math.floor(x*1000+.5) or -1 end
    function history.death(hero,t)
        if not controls.history:Get() or count==0 then return false end
        local frames,hits,damage,minHP,maxGap=0,0,0,nil,0
        local start=t-2
        local first,window,lastFrame
        local function row(i) return buffer[(nextIndex-count+i-1)%cap+1] end
        for i=1,count do
            local r=row(i)
            if r.t>=start-.00001 and r.t<=t+.00001 then
                if r.kind=="FRAME" then
                    if r.epoch==state.epoch then
                        lastFrame=r
                        if r.lethal then
                            first=first or r
                            if r.riskStart then window=r end
                        end
                    end
                    frames=frames+1
                    if finite(r.hp) then minHP=math.min(minHP or r.hp,r.hp) end
                    maxGap=math.max(maxGap,r.prev)
                else hits,damage=hits+1,damage+r.damage end
            end
        end
        if frames+hits==0 then return end
        session=session+1
        write("DEATH","t=%.3f hero=%s hp=%s min_hp=%s frames=%d hits=%d observed=%.1f samples=%s max_gap_ms=%d last_gap_ms=%d truncated=%s",
            t,NPC.GetUnitName(hero),tostring(Entity.GetHealth(hero)),tostring(minHP),frames,hits,damage,
            hits>0 and "observed" or "unavailable_or_none",ms(maxGap),ms(last and t-last),
            tostring(wrappedAt~=nil and wrappedAt>=start))
        local w=window or first
        if w and lastFrame then
            local recovered=lastFrame.visible>w.visible or lastFrame.inferred>w.inferred
            local confirmed=w.request and ackSeq==w.request
            local reason="insufficient_data"
            if w.request and not confirmed and (not ackSeq or ackSeq<w.request) then
                reason="write_unconfirmed"
            elseif recovered then
                reason=lastFrame.visible>w.visible and "recovery_observed" or "recovery_inferred"
            elseif w.phase=="ok" and w.high and w.after==w.high then
                reason="at_limit"
            end
            write("DEATH_RISK","seq=%d t=%.3f hero_id=%s hp=%s T=%s range=%s..%s eta_ms=%d hp_before=%.1f hit=%.1f deficit=%.1f evidence=%s partial=%s ack_seq=%s ack_T=%s pending_seq=%s last_ack_seq=%s last_ack_T=%s contacts=%d visible=%d inferred=%d observation=%s",
                w.seq,w.t,tostring(state.heroId),tostring(w.hp),tostring(w.after),tostring(w.low),tostring(w.high),
                ms(w.lethal),w.atRisk,w.hitRisk,w.hitRisk-w.atRisk,w.evidence or "unknown",tostring(w.partial),
                tostring(w.ackSeq),tostring(w.ackValue),tostring(w.request),tostring(ackSeq),tostring(ackValue),
                math.max(0,(state.contacts or 0)-w.contacts),math.max(0,lastFrame.visible-w.visible),
                math.max(0,lastFrame.inferred-w.inferred),reason)
        else
            write("DEATH_RISK","observation=insufficient_data")
        end
        if not guard("review",planner.review,row,count,t,wrappedAt~=nil and wrappedAt>=t-.95,write) then
            write("DEATH_REVIEW","result=insufficient_data reason=review_error")
        end
        local summary={}
        for i=1,count do
            local r=row(i)
            if r.t>=start-.00001 and r.t<=t+.00001 then
                if r.kind=="HIT" then
                    write("DEATH_HIT","t=%.3f src=%s ability=%s damage=%.1f",r.t,r.source,r.ability,r.damage)
                else
                    local calc=""
                    if r.need then
                        for k=1,r.rows or 0 do summary[k]=describe(r.list[k]) end
                        calc=string.format(" T_after=%s target=%s why=%s H_ms=%d need=%.1f dot=%.1f bonus=%.1f spears=%d raw_stacks=%d spear_mods=%d first_ms=%d next_ms=%d quick=%s incomplete=%s unknown=%s sources=%s more=%d",
                            tostring(r.after),tostring(r.target),r.why,ms(r.horizon),r.need,r.dot,r.bonus,r.spears,r.raw,r.mods,
                            ms(r.first),ms(r.second),tostring(r.quick),tostring(r.incomplete),r.unknown or "-",
                            table.concat(summary,"|",1,r.rows or 0),r.rows and r.more or 0).." predictor="..tostring(r.predictor)
                        if r.packet then
                            calc=calc..string.format(" hit_group=%d hit_dmg=%.1f hp_before=%.0f item_gain=%.0f net_gain=%.0f reset_hp=%.0f risk=%s partial=%s",
                                r.group,r.packet,r.byHit,r.gain,r.netGain,r.reset or -1,r.risk or "-",tostring(r.partial))
                        end
                    end
                    if r.need and r.pressure then
                        calc=calc..string.format(" estimate=%.1f drain=%.1f regen=%.1f item_est=%.1f absorbed_est=%.1f",
                            r.pressure,r.drain,r.healing,r.growth,r.shield)
                    end
                    if not r.need then
                        calc=calc.." why="..tostring(r.decision).." T_after="..tostring(r.after).." forecast=none"
                    end
                    calc=calc..(r.plan or "")..string.format(" ramp=%s stage=%d visible=%d inferred=%d first_gain_ms=%d full_gain_ms=%d contacts=%d",
                        r.cycle,r.stage,r.visible,r.inferred,ms(r.firstGain),ms(r.fullGain),r.contacts)
                    write("DEATH_FRAME","t=%.3f seq=%d tick=%d gap_ms=%d frame_ms=%d net_ms=%d hp=%s max_hp=%s item=%s on=%s native=%s status=%s T=%s%s",
                        r.t,r.seq,r.tick,ms(r.prev),ms(r.frame),ms(r.net),tostring(r.hp),tostring(r.maxHP),r.item or "-",
                        tostring(r.on),tostring(r.native),r.phase or "-",tostring(r.before),calc)
                end
            end
        end
        write("DEATH_END","t=%.3f",t)
        return true
    end
    function history.afterDeath(t) late=t end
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
	local example={version=-1,visible=true,status="ok",itemOn=true,native=true,
		ctx={need=287,single=255,horizon=.726,window=.126,first=.22,nextGroup=.46,packet=255,byHit=562,rows={
			{name="tower",kind="tower",sourceID=-1,window=255,eta=.22},
			{name="creep",kind="creep",sourceID=-2,window=32,eta=.46}
		}}}
	local palette = {
		{22,22,22, 249,100,159, 134,153,252},
		{17,17,40, 190,133,255, 66,232,223},
		{34,19,24, 255,113,102, 255,198,84},
		{10,25,40, 93,192,255, 149,255,229},
		{24,18,41, 255,104,181, 125,149,255},
	}
	local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max
	local glyph = {heart="", warn="", skull="", up="", down="", tower="", creep=""}
	local status_text = {
		manual = {"Вручную", "Manual threshold"},
		waiting = {"Ожидание предмета", "Waiting for item"},
		paused = {"Пауза", "Paused"},
		dead = {"Герой мёртв", "Dead"},
		missing = {"Нет ползунка HP", "HP slider unavailable"},
		preview = {"Sabatons · порог вручную", "Sabatons · manual threshold"},
		pending = {"Ждём подтверждения порога", "Waiting for slider"},
		error = {"Ошибка записи порога", "Threshold write failed"},
		stale = {"Устарело", "Stale estimate"},
		conflict = {"Конфликт с другим скриптом", "Another script is active"},
		muted = {"Предметы недоступны", "Items muted"},
		swap = {"Смена предмета", "Swapping items"},
		ambiguous = {"Два предмета", "Two items"},
		disabled = {"Abuse выкл", "Abuse off"},
		unknown = {"Состояние Abuse неизвестно", "Abuse status unknown"},
		invalid = {"Проверь границы HP", "Check HP limits"},
		limits = {"Ручной порог выше максимума", "Manual floor above maximum"},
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
				local xSaved=hud.saveNumber("armlet_threshold","pill_x",state.pos.x)
				local ySaved=hud.saveNumber("armlet_threshold","pill_y",state.pos.y)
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
		font = Render.LoadFont("Inter", flag, Enum.FontWeight.NORMAL) or Render.LoadFont("Segoe UI", flag, 400)
		bold = Render.LoadFont("Inter", flag, Enum.FontWeight.BOLD) or font
		if not font or font==0 or not bold or bold==0 then return false end
		local ok, id = pcall(Render.LoadFont, "FontAwesomeEx", flag, 400)
		if ok and id and id ~= 0 then icons = id end
		col = {
			ink = Color(245,245,245), dim = Color(175,175,175), green = Color(111,214,111),
			gold = Color(247,202,99), red = Color(255,131,125), accent = Color(239,59,59),
			bg = Color(22,22,22,184), line = Color(38,38,38), sep = Color(44,44,48),
			white = Color(255,255,255), hint = Color(207,209,215), rating = Color(111,214,111),
			right = Color(22,22,22), tip = Color(255,255,255), track = Color(255,255,255,36),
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
		local size = (kind=="icon" and 14 or kind=="small" and 11 or kind=="info" and 12 or 13)*scale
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
				local title=mini and c.dotActive and (ru and "Риск " or "Risk ") or "! "
				label=title..(deficit==0 and "0" or "−"..ceil(deficit)).." HP"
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
		if not short then segment(ru and "Оценка" or "Rating", col.dim, false, true) end
		segment(value.."%",col.rating,true,short)
		if value<25 then icon(value==0 and "skull" or "warn",col.red,false,true,"!") end
	end

	local function headroom(c,t,ru,short)
		local d=t-c.need
		local text=d==0 and "0" or (d<0 and "-" or "+")..hp(math.abs(d))
		segment(d<0 and (ru and "Не хватает" or "Shortfall") or translate("at_txt_chance"),col.dim,false,true)
		if d<0 then text=hp(-d) end
		local color=d<=0 and col.red or d<controls.margin:Get() and col.gold or col.green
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
		if v~=example and v.native==true and v.status=="ok" and isMini then
			segment("Abuse",col.accent,true)
		else
			local change=notice and live
			local symbol=change and (v.thr>v.before and "up" or "down") or "heart"
			icon(symbol,col.accent,false,false,change and (v.thr>v.before and "↑" or "↓") or "♥")
		end
	end
	local function warning(v,c,ru,limit,mini,tight)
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
		if v.native==false then
			segment(ru and "Abuse выкл" or "Abuse off",col.gold,true,true)
			if mini and timedCount and width+round(10*scale)>limit then
				count,width=timedCount,timedWidth
				segment(ru and "Abuse выкл" or "Abuse off",col.gold,true,true)
			end
		end
		return true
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
		elseif live and complete and c.need==0 and not c.dotActive and not controls.score:Get() then
			segment(ru and "Угроз нет" or "No threats",col.hint,false,true)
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
				info=ru and "Порог вручную. Для авто выбери \"Применять порог для Sabatons\"" or "Manual threshold. Enable \"Use HP Threshold for Sabatons\" to automate."
			end
			if st=="preview" and not addDetail(info,tone,limit) then
				addDetail(ru and "Порог вручную" or "Manual threshold",tone,limit,true)
			elseif st~="preview" then
				addDetail(info,tone,limit,true)
			end
		end
		if v.native==false and st~="disabled" then
			addDetail(ru and "Abuse выкл" or "Abuse off",col.gold,limit)
			detailColor=col.gold
		elseif v.native==nil and st~="unknown" then
			addDetail(ru and "Нет данных об Abuse" or "Abuse unavailable",col.gold,limit)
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
			if explain and c.risk=="hit" and finite(c.barrierTotal) and c.barrierTotal>0 then
				addDetail((ru and "Без учёта щита " or "Excl. barrier ")..hp(c.barrierTotal).." HP",col.hint,limit)
			end
			if explain and c and c.plan and not state.drag then
				local p=c.plan
				if c.planBlocked then
					addDetail(ru and "Сброс опасен, ждём тик" or "Risky reset, waiting one tick",col.gold,limit)
				elseif p.bound=="below_min" then
					addDetail(ru and "HP ниже минимума" or "HP below minimum",col.hint,limit)
				elseif p.known.now.fragile then
					addDetail(ru and "Риск при задержке" or "Timing sensitive",col.gold,limit)
				elseif p.overlap then
					addDetail(ru and "Тик и удар рядом" or "Tick near impact",col.hint,limit)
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
		if st=="ok" and v.boots and short and not explain and not grid and controls.show_item_state:Get() then addDetail("Sabatons",col.dim,limit) end
		if st=="ok" and timer>0 and finite(v.target) and not danger(c) then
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
			if v.native==true then addDetail(ru and "Abuse вкл" or "Abuse on",col.dim,limit) end
		end
	end

	local function fixed(v,ru,limit)
		if v==example or v.status~="ok" then return end
		local n,w=count,width
		local low,high=state.range()
		local c=forecast(v)
		if v.native==true and high and v.thr==high and (v.why=="CLAMPED"
            or (v.target==high and c and finite(c.need) and (c.pressure or c.need)+controls.margin:Get()>high)) then
			segment(ru and "Достигнут максимум" or "Maximum reached",col.gold,true,true)
		elseif low and low==high then
			if controls.keep:Get() and controls.limits:Get()~=1 then
				segment((ru and "Ручной минимум " or "Manual floor ")..hp(low),col.gold,true,true)
			else segment((ru and "Один порог " or "Fixed HP ")..hp(low),col.gold,true,true) end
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
		elseif controls.score:Get() then key="score"
		elseif c.need==0 then key="quiet"
		else key="active" end
		if hud.infoAt and now<hud.infoAt then hud.infoUntil=nil end
		hud.infoAt=now
		if now<(hud.infoUntil or 0) and not resetRelevant(c) then
			-- A brief change of confidence must not flash the score for one
			-- frame. Never retain a number or "no threats" across a change.
			if hud.info=="partial" and (key=="quiet" or (key=="score" and not c.dotActive and c.need<v.thr)) then
				key="partial"
			elseif hud.info=="dot" and key=="spears" then key="dot" end
		end
		if key~=hud.info then
			hud.info,hud.infoUntil=key,now+.80
		end
		if key=="spears" then
			segment((ru and "Копья ×" or "Spears ×")..c.spears,c.need>=v.thr and col.red or col.gold,true,true)
		elseif key=="dot" then
			segment(ru and "Период. урон" or "DoT active",c.need>=v.thr and col.red or col.gold,true,true,nil,"info")
		elseif key=="partial" then
			segment(resetRelevant(c) and uncertainLabel(c,ru) or (ru and "Уточняю" or "Checking"),col.gold,true,true)
		elseif key=="score" then score(c,v.thr,ru,true)
		elseif key=="quiet" then segment(ru and "Угроз нет" or "No threats",col.hint,false,true)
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
			segment(hp(v.thr).." HP"..arrow,col.ink,true,false,5)
		end
		if live and c then
			local low,high=state.range()
			if low and low==high and not c.dotActive and st=="ok" then fixed(v,ru,limit)
			else miniInfo(v,c,ru,complete) end
		else
			local label,tone=nil,col.gold
			if st=="error" or st=="missing" or st=="conflict" or st=="manual" then
				label=status_text[st][ru and 1 or 2]
			elseif v.native==false then label=ru and "Abuse выкл" or "Abuse off"
			elseif st=="preview" then
				if complete and finite(v.target) then
					label=(ru and "Совет " or "Suggest ")..hp(v.target).." HP"
				else
					label=ru and "Порог вручную" or "Manual threshold"
				end
				tone=col.hint
			elseif st=="pending" then label=ru and "Проверка" or "Checking" tone=col.hint
			elseif st=="unknown" then label=ru and "Нет данных" or "No data"
			elseif status_text[st] then label=status_text[st][ru and 1 or 2]
			elseif c then label=uncertainLabel(c,ru)
			else label=ru and "Неполный расчёт" or "Incomplete" end
			segment(label,tone,true,count>1)
			if st=="manual" and v.native==false then
				segment(ru and "Abuse выкл" or "Abuse off",col.gold,true,true)
			end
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
		local preview=st=="preview"
		local live=finite(v.thr) and st=="ok" and v.native==true
		local complete=c and finite(c.need) and not uncertain(c) and not danger(c)
		if mini or st=="stale" or st=="swap" or st=="dead" or st=="ambiguous" or st=="waiting" then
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
		local intensity=style==0 and 0 or .13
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
		local edge=(intensity>0 and .35 or 0)+.16*focus
		col.line:Set(mix(46,a.r,edge),mix(46,a.g,edge),mix(50,a.b,edge),round(255*opacity))
		col.sep:Set(220,225,249,intensity>0 and 40 or 30)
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
		p1:Set(x,y)
		p2:Set(x+w,y+h)
		if blurOK and controls.pill_blur:Get() and blur>0.02 and Render.Blur then
			blurOK=pcall(Render.Blur,p1,p2,blur,opacity*opacity,r,flags)
		end
		fill(p1,p2,col.bg,decorated and col.right,r,flags)
		Render.Rect(p1,p2,col.line,r,flags,1)
		local inset=round(4*scale)
		if decorated then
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
		local start=hud.combat and x or x+floor((w-width-round((mini and 10 or 14)*scale))/2)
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
		if not v.visible and controls.example:Get() and Menu.Opened() and not (state.upd and state.upd.card_open) then v=example end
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
		meter=controls.meter:Get() and v.status=="ok" and v.native==true and finite(v.thr) and v.thr>0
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
		local nativeState=v.native
		local style=last_zoom~=zoom or last_screen~=limit or last_height~=screen.y or last_mask~=mask or last_ru~=ru
		if style or state.drag then hud.anchor,hud.rowWidth=nil,nil end
		if hud.mode~=v.status or not mini then hud.infoUntil,hud.info=nil,nil end
		local priority=style or hud.mode~=v.status or hud.alarm~=alarm or version==nil
			or hud.shownT~=v.thr or hud.busy~=hud.combat or hud.sync~=sync or hud.fatal~=fatal or hud.dots~=dots
			or hud.partial~=partial or hud.spears~=spears or hud.native~=nativeState
		local due=not hud.combat or now>=(hud.refresh or 0) or alarm=="hit" or state.drag
		if priority or (due and (version~=v.version or last_timer~=timer or last_notice~=notice or hud.wasRecent~=hud.recent)) then
			bodyH,panelH=fit(v,ru,compact,notice,timer,limit,floor(screen.y),mini,zoom)
			if not hud.refresh or now>=hud.refresh or style then hud.refresh=now+.2 end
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
			or not Menu.Opened() or not allowed(example) or (state.upd and state.upd.card_open)
			or state.view.visible or state.drag or state.swallow then return end
		local dt=clamp(number(GlobalVars.GetAbsFrameTime(),0),0,0.1)
		hud.draw(dt,true)
	end
end
installHud()

local function newLife()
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
    guard("release",release,reason)
    if reason~="OFF" then settling=nil end
    lease={}
    newLife()
    view.native,view.thr=nil,nil
end
local function publish(status,why,changed)
    local refresh=changed or view.status~=status or view.why~=why
        or view.native~=state.shownNative or view.thr~=state.shownT or view.itemOn~=state.shownOn
    view.status,view.why=status,why
    if controls.history:Get() then history.finish() end
    if refresh then
        if state.debug and view.native~=state.shownNative then
            trace("event=NATIVE seq=%d enabled=%s T=%s status=%s",state.seq,tostring(view.native),tostring(view.thr),status)
        end
        if state.debug and view.visible and (state.panelStatus~=status or state.panelItem~=view.itemName
            or state.shownOn~=view.itemOn or state.shownNative~=view.native or state.panelBoots~=controls.boots:Get()) then
            trace("event=PANEL seq=%d item=%s toggle=%s native=%s boots_auto=%s status=%s T=%s controller=%s",
                state.seq,view.itemName or "-",tostring(view.itemOn),tostring(view.native),
                tostring(controls.boots:Get()),status,tostring(view.thr),view.native==true and "native" or "none")
            state.panelStatus,state.panelItem,state.panelBoots=status,view.itemName,controls.boots:Get()
        end
        state.shownNative,state.shownT,state.shownOn=view.native,view.thr,view.itemOn
        view.version=view.version+1
    end
end
local function suspend(status,show)
    state.lastHP=nil
    if status~="paused" then state.cycle=nil end
    state.enabledItem=false
    state.due=nil
    view.visible=show and true or false
    interruptLower()
    if not view.visible or status=="swap" or status=="ambiguous" or status=="missing" then
        view.ctx,view.target=nil,nil
    end
    publish(status,"WAIT")
end
local function selectForm(hero,now,dt)
    local item,key,id,stamp=readForm(hero)
    if not item then
        if key=="absent" then
            if not state.form and not lease.own and not lease.pending then suspend("waiting",false) return end
            local tick=tickAt(now,dt)
            if not state.absence then state.absence=tick end
            if tick<=state.absence then suspend("swap",true) return end
            release("LOST_ITEM")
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
    if state.form~=key or state.formId~=id or not samePurchase or (stampChanged and not continuous) then
        state.epoch=state.epoch+1
        state.form,state.formId,state.formStamp=key,id,stamp
        state.toggle,state.fallback=nil,false
        invalidate()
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
    if boots and not controls.boots:Get() then
        if lease.own or lease.pending then release("PREVIEW") end
        if not controls.pill:Get() and not state.debug then suspend("preview",false) return end
    end
    if not view.thr and not boots then
        if not lease.missingSince and not state.lostLink then
            events.reset()
            state.lostLink=true
        end
        suspend("missing",true)
        return
    end
    state.lostLink=false
    local sec=special(item,"toggle_cooldown")
    if sec>0 then
        state.toggle,state.fallback=sec,false
    elseif not state.toggle then
        state.toggle=0.036
        state.fallback=true
    end
    state.invalidWindow=state.fallback==true
    state.enabledItem=true
    return true
end
-- Compare the two guards on this snapshot, without advancing timers or writing a widget.
local function compareDecision(c,t,want,high)
    if c.incomplete or c.dotUnknown then state.split,state.noThreatAt=nil,nil return end
    if c.quick or c.emergency then return end
    local quiet=c.need==0 and not c.dotActive and t==high
    if quiet and state.noThreatAt then
        state.atMaxQuiet=state.atMaxQuiet+clamp(c.now-state.noThreatAt,0,2*settings.TICK)
    end
    state.noThreatAt=quiet and c.now or nil
    local proposed=want
    local eligible=want<t and not c.recentImpact
        and state.lowerSince and c.now+1e-6>=math.max(state.lowerSince+controls.hold:Get(),state.lowerNext or 0)
    if eligible and controls.stable:Get() and state.bandEnd and state.bandStart
        and c.now-state.bandStart+1e-6>=controls.hold:Get() then
        for value,stop in pairs(state.bandEnd) do
            if value==state.bandLast or stop>c.now-controls.hold:Get()+1e-6 then
                proposed=math.min(high,math.max(proposed,value))
            end
        end
        if state.bandLast then proposed=math.min(high,math.max(proposed,state.bandLast)) end
    end
    local old=eligible and not c.legacyProtect and proposed or t
    local new=eligible and not c.protect and proposed or t
    local split=old~=new
    if split~=(state.split==true) then
        if split and new>old then state.prevented=state.prevented+1 end
        if split then state.compareAt=c.now end
        trace("event=GUARD_COMPARE seq=%d phase=%s previous=%s current=%s delta_ms=%.0f prevented=%d quiet_max_ms=%.0f requests=%d",
            c.seq,split and "diverge" or "agree",tostring(old),tostring(new),
            (c.now-(state.compareAt or c.now))*1000,state.prevented,state.atMaxQuiet*1000,state.requests)
        state.split=split
    end
end
local function decide(c)
    local low,high=state.range()
    local raw=threshold(c.pressure,c.need>0)
    local want=low and clamp(raw,low,high) or nil
    c.dotLower,c.dotUpper=nil,nil
    if low and (c.dotExtra or 0)>0 then
        c.dotLower=want
        c.dotUpper=clamp(threshold(c.pressure+c.dotExtra),low,high)
        if finite(view.thr) and want<view.thr then want=math.min(view.thr,c.dotUpper) end
    end
    view.target=want
    local status=permissions(c.hero)
    if status~="ok" then
        state.split,state.noThreatAt=nil,nil
        interruptLower()
        if status=="pending" then state.dirty=true end
        return status,"WAIT"
    end
    local t=view.thr
    local ok,defer=guard("planner",planner.evaluate,c,low,high,t,want)
    if ok and defer then
        c.planBlocked,view.target=true,t
        interruptLower()
        state.recheckAt=c.now+c.tick
        return status,"UNSAFE_RESET"
    end
    if c.debug then guard("guard comparison",compareDecision,c,t,want,high) end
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
        view.holdLeft=math.max(0,controls.hold:Get()-(c.now-state.lowerSince),(state.lowerNext or c.now)-c.now)
        why="HOLD"
        if view.holdLeft<1e-6 and want<t then
            why="LOWER"
            if stable then
                state.lowerNext=c.now+math.min(0.5,controls.hold:Get())
            else state.lowerSince=nil end
            commit(c,want,why)
        end
    else
        interruptLower()
        why=c.dotLower and c.dotLower<t and "DOT_RANGE"
            or c.pressure+controls.margin:Get()>high and c.need>0 and "CLAMPED"
            or want==high and "AT_MAX" or want==low and "FLOOR" or "EQUAL"
    end
    return permissions(c.hero),why
end

local function healthSignal(hp,cap,now)
    local old=state.lastHP
    local eligible=old and finite(hp) and finite(cap) and cap==state.lastMax
        and hp<=settings.THR_MAX+controls.margin:Get()
        and old-hp>=math.max(50,controls.margin:Get())
        and view.itemOn==state.lastOn and view.native==true and not lease.manual
        and view.thr and view.thr<settings.THR_MAX and now>=(state.emergencyAt or -math.huge)
    state.lastHP,state.lastMax,state.lastOn=hp,cap,view.itemOn
    return eligible
end
local function update()
    if not controls.enable:Get() then
        if settling then settleOff() end
        return
    end
    state.seq=state.seq+1
    local now=GameRules.GetGameTime()
    if not finite(now) then suspend("stale",view.visible) return end
    if state.lastNow and now<state.lastNow and state.lastNow-now<=tickInterval()+0.001 then now=state.lastNow end
    view.now=now
    if state.lastNow and now<state.lastNow-1e-6 then
        state.timing=nil
        newLife()
        trace("event=CLOCK_RESET")
    end
    state.lastNow=now
    local paused=GameRules.IsPaused()
    local hero=Heroes.GetLocal()
    if not valid(hero) or not Entity.IsHero(hero) then
        if settling and settling.phase=="pending_raise" and settling.lost then settling=nil end
        suspend("waiting",false)
        return
    end
    local who=index(hero)
    if state.heroId and state.heroId~=who then
        release("HERO_CHANGED")
        newLife()
    end
    state.heroId=who
    if not Entity.IsAlive(hero) then
        if settling and settling.phase=="pending_raise" and settling.lost then settling=nil end
        if not state.dead then
            if state.debug then guard("end episode",planner.observe,hero,now,0,Entity.GetMaxHealth(hero),tickInterval(),true) end
            local ok,recorded=guard("history flush",history.death,hero,now)
            newLife()
            if ok and recorded then history.afterDeath(now) end
            state.dead=true
        end
        suspend("dead",false)
        return
    end
    state.dead=false
    if paused then suspend("paused",view.visible) return end
    local dt,tickValid=tickInterval()
    local tick=tickAt(now,dt)
    if settling then settleOff() end
    if state.upd and state.upd.reload_wait then
        observe()
        publish("pending","WAIT")
        return
    end
    observe()
    view.native=readMenu("Enable",false)
    pollLegacy(now)
    if not selectForm(hero,now,dt) then return end
    local hp,cap=Entity.GetHealth(hero),Entity.GetMaxHealth(hero)
    if not guard("recovery",recovery.watch,hero,hp,cap,now,dt) then state.cycle=nil end
    guard("observation",planner.monitor,now,hp,dt,hero)
    if state.debug then guard("episode",planner.observe,hero,now,hp,cap,dt,false)
    else state.episode,state.receipt=nil,nil end
    if controls.history:Get() then guard("history frame",history.frame,now,hp,cap,tick) end
    local expired=state.fullTime and now-state.fullTime>math.max(3*settings.TICK,4*dt)+1e-6
    if expired then
        interruptLower()
        state.due=nil
    end
    if state.wake and now>=state.wake-1e-6 then state.dirty=true end
    local full=not state.due or now>=state.due-1e-6
    local signal=healthSignal(hp,cap,now)
    local emergency=not full and signal and state.lastWrite~=tick
    local recheck=state.recheckAt and now>=state.recheckAt-.001
    if recheck then state.dirty=true end
    local corrected=state.contactDirty or state.recoveryDirty or recheck
    local shotUrgent=state.shotDirty and not lease.pending and state.lastWrite~=tick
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
            view.holdLeft=math.max(0,controls.hold:Get()-(now-state.lowerSince),(state.lowerNext or now)-now)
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
        scan(c)
        rememberSources(c)
        local step=tickValid and math.max(1,math.floor(settings.TICK/dt+.5))*dt or settings.TICK
        local last=state.due or now
        state.due=last+math.max(1,math.floor((now-last+1e-6)/step)+1)*step
        state.fullTime=now
        if not c.incomplete then state.lastGood=now end
    elseif emergency then
        state.emergencyAt=now+2*settings.TICK
        scan(c)
        rememberSources(c)
        trace("event=HEALTH_RECHECK seq=%d hp=%s",c.seq,state.lastHP)
    elseif corrected or c.impact or c.dotDirty or (view.ctx and view.ctx.dotActive) then
        refreshSources(c)
    end
    local ok=guard("periodic",periodic.collect,c)
    if not ok then
        c.incomplete,c.dotActive,c.dotPartial,c.dotUnknown=true,true,true,"read"
    end
    state.wake=c.wake
    state.failedAt=nil
    state.lastCalc=state.clock
    trend(c)
    recovery.predict(c)
    state.finished=state.finished+1
    if c.quick and not corrected and not c.impact and not c.dotDirty and not c.dotActive and not c.incomplete and view.ctx and not view.ctx.quick then
        publish(permissions(hero),view.why)
        c.hero=nil
        return
    end
    local status,why=decide(c)
    c.hero=nil
    view.ctx=c
    publish(status,why,true)
    if controls.history:Get() then guard("history forecast",history.forecast,c) end
    if state.debug then guard("trace",diagnostics,c) end
    if soundPrototype then guard("sound",checkSound,c) end
end
local function availability()
    local on=controls.enable:Get()
    local pill=on and controls.pill:Get()
    for _,key in ipairs({"hold","margin","radius","keep","stable","boots","debug","pill","limits","dot","onhit","history"}) do
        widgets[key]:Disabled(not on)
    end
    local manual=on and controls.limits:Get()==1
    widgets.min_hp:Disabled(not manual)
    widgets.max_hp:Disabled(not manual)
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
    state.debug=controls.debug:Get()
    if name=="debug" then
        state.heartbeat,state.launchAt,state.panelStatus=nil,nil,nil
        state.split,state.noThreatAt=nil,nil
        state.requests,state.prevented,state.atMaxQuiet=0,0,0
    end
    if name=="enable" then
        if value then
            local carry=settling
            local now=GameRules.GetGameTime()
            settling=nil
            lease={}
            newLife()
            if carry and finite(now) and now>=carry.when and now<=carry.deadline
                and index(Heroes.GetLocal())==carry.heroId then
                local seen,w=readMenu("HP Threshold",true)
                if w==carry.widget then
                    view.thr=seen
                    if carry.phase=="returning" and seen==carry.before then
                        settling=carry
                        lease={widget=w,stable=true,seen=seen}
                    elseif carry.phase=="pending_raise" then
                        if seen==carry.before then
                            lease={widget=w,stable=true,seen=seen,base=carry.base,
                                pending={seq=state.seq,before=carry.before,want=carry.want,
                                    reason="RESUME",when=carry.when,deadline=carry.deadline}}
                        elseif seen==carry.want then
                            lease={widget=w,stable=true,seen=seen,own=seen,base=carry.base}
                        end
                    end
                end
            end
            observe()
        else stop("OFF") end
    elseif name=="hold" or name=="margin" or name=="keep" or name=="stable" or name=="radius" or name=="boots"
        or name=="limits" or name=="min_hp" or name=="max_hp" or name=="dot" or name=="onhit" then
        if name=="limits" then availability() end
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
    elseif not view.thr and not lease.missingSince then return end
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
    if not controls.enable:Get() or not data or not data.target then return end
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
function script.OnUnitAnimation(data)
    if state.debug or (controls.pill:Get() and controls.pill_cause:Get()) then
        guard("animation",receive,events.animation,data)
    end
end
function script.OnUnitAnimationEnd(data)
    if state.debug or (controls.pill:Get() and controls.pill_cause:Get()) then
        guard("end",receive,events.animationEnd,data)
    end
end
function script.OnLinearProjectileCreate(data)
    if state.debug then guard("linear",receive,events.linearCreate,data) end
end
function script.OnLinearProjectileDestroy(data)
    if state.debug then guard("end linear",receive,events.linearDestroy,data) end
end
function script.OnUnitInventoryUpdated(u)
    if controls.enable:Get() and u==Heroes.GetLocal() then state.due=nil end
end
local function modifierChanged(u,m)
    if not controls.enable:Get() or u~=Heroes.GetLocal() then return end
    if events.hasShots() then state.dirty=true end
    if state.enabledItem and m then guard("modifier",periodic.changed,m) end
end
function script.OnEntityHurt(data)
    if controls.enable:Get() and data and data.target==Heroes.GetLocal() then
        if state.cycle and data.source~=data.target and finite(data.damage) and data.damage>0 then
            state.cycle.hurt=true
            state.samples=nil
        end
        if events.hasShots() then guard("impact",events.hurt,data) end
        if controls.history:Get() then guard("history hit",history.hurt,data) end
        guard("bonus hit",bonus.hurt,data)
        guard("hurt",periodic.hurt,data)
    end
end
script.OnModifierCreate=modifierChanged
script.OnModifierDestroy=modifierChanged
script.OnModifierUpdate=modifierChanged
local function recoverFailure()
    local now=GameRules.GetGameTime()
    if not finite(now) or GameRules.IsPaused() or not controls.enable:Get() then return end
    state.failedAt=state.failedAt or now
    local dt=tickInterval()
    if now-state.failedAt<math.max(3*settings.TICK,4*dt) then return end
    if not lease.base or not lease.own or lease.pending or lease.manual or lease.own>=lease.base then return end
    local u=Heroes.GetLocal()
    if not readyHero(u) or index(u)~=state.heroId or not sameForm(u) then return end
    if view.boots and not controls.boots:Get() then return end
    local w=observe()
    if w and not lease.manual and lease.own==view.thr and permissions(u)=="ok" then
        setThreshold(w,lease.base,"RECOVER_BASE")
    end
end
local function heartbeat()
    local now=view.now
    if state.heartbeat and now>=state.heartbeat and now-state.heartbeat<0.5 then return end
    state.heartbeat=now
    trace("event=HEARTBEAT update=%d scan=%d/%d phase=%s status=%s native=%s T=%s",
        state.seq,state.started,state.finished,view.why,view.status,tostring(view.native),tostring(view.thr))
end
function script.OnUpdate()
    local ok=guard("update",update)
    if not ok then
        interruptLower()
        state.due=nil
        guard("recover",recoverFailure)
        publish("stale","FAULT")
    end
    if state.debug and controls.enable:Get() then guard("heartbeat",heartbeat) end
end
function script.OnDraw()
    if not controls.enable:Get() and not state.swallow then return end
    local dt=clamp(number(GlobalVars.GetAbsFrameTime(),0),0,0.1)
    state.clock=state.clock+dt
    if view.visible and state.lastCalc and state.clock-state.lastCalc>0.5
        and (view.status=="ok" or view.status=="preview") and not GameRules.IsPaused() then
        view.status="stale"
        view.version=view.version+1
    end
    if controls.pill:Get() or state.swallow then
        local ok=guard("draw",hud.draw,dt)
        if not ok then hud.reset() end
    end
end
local R = {
	font_b = nil,
	font_n = nil,
	imgs = {},
	tsz_cache = {},
	tsz_count = 0,
}
state.upd = {
	st = "idle",
	latest = nil,
	err = nil,
	start_clock = os.clock(),
	busy_since = 0,
	next_tick = 0,
	last_tick = 0,
	first = true,
	reload_at = nil,
	pending_reload = false,
	reload_reason = nil,
	reload_wait = false,
	reload_wait_since = 0,
	notified = nil,
	auto_shown = nil,
	last_lang = nil,
	last_mode = nil,
	checked_latest = false,
	dup_warn = nil,
	layout_cache = nil,
	card_open = false,
	card_mode = "whatsnew",
	card_opened_at = 0,
	card_rect = nil,
	btns = {},
	mouse_down = false,
	remote_notes = nil,
	post_checked = false,
	scroll = 0,
	max_scroll = 0,
	req_id = 0,
}

function H.clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

function H.dist2d(a, b)
	if not a or not b then return 999999 end
	local dx, dy = a.x - b.x, a.y - b.y
	return math.sqrt(dx * dx + dy * dy)
end

function H.ensure_render()
	if not R.font_b or R.font_b == 0 then
		R.font_b = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
		if not R.font_b or R.font_b == 0 then
			R.font_b = Render.LoadFont("Segoe UI", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
		end
	end
	if not R.font_n or R.font_n == 0 then
		R.font_n = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
		if not R.font_n or R.font_n == 0 then
			R.font_n = Render.LoadFont("Segoe UI", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL) or R.font_b
		end
	end
end

function H.img(path)
	if not path then return nil end
	local h = R.imgs[path]
	if h == nil then
		local loaded = Render.LoadImage(path)
		h = (type(loaded) == "number" and loaded > 0) and loaded or false
		R.imgs[path] = h
	end
	return h ~= false and h or nil
end

function H.text_size(font, sz, txt)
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

function H.primary_color()
	if Menu and Menu.Style then
		local c = Menu.Style("primary")
		if c then return c end
	end
	return Color(255, 78, 165, 255)
end

function H.upd_script_path()
	local sdir = H.upd_scripts_dir()
	if debug and type(debug.getinfo) == "function" then
		local ok, info = pcall(debug.getinfo, 1, "S")
		local src = ok and info and info.source
		if type(src) == "string" and src:sub(1, 1) == "@" then
			local cand = src:sub(2):gsub("\\", "/")
			local base = cand:match("([^/]+)$")
			if cand ~= "" and cand:find("%.lua$") and base and not H.upd_is_browser_dup_name(base) then
				if sdir and H.upd_read_file(sdir .. "/" .. base) ~= nil then
					return sdir .. "/" .. base
				end
				if H.upd_read_file(cand) ~= nil then
					return cand
				end
			end
		end
	end
	local files = H.upd_scan_files(true)
	if #files == 1 and not H.upd_is_browser_dup_name(files[1].name) then
		return files[1].path
	end
	if sdir then
		return sdir .. "/" .. K.UPD_FILE
	end
	return nil
end

function H.upd_refresh_ui()
	if not ui_upd.upd_status then
		return
	end
	local u = state.upd
	local st = u.st
	local cur = K.VERSION
	local lat = u.latest or cur
	local mode = ui_upd.upd_mode and ui_upd.upd_mode:Get() or 0
	local text = cur
	if u.conflict then
		text = string.format(translate("at_upd_st_conflict"), cur)
	elseif (u.dup_warn or 0) > 0 then
		text = string.format(translate("at_upd_st_dup"), cur, u.dup_warn)
	elseif u.checked_latest then
		text = string.format(translate("at_upd_st_idle"), cur)
	elseif mode == 2 then
		text = string.format(translate("at_upd_st_off"), cur)
	end
	if st == "checking" then
		text = string.format(translate("at_upd_st_checking"), cur)
	elseif st == "downloading" then
		text = string.format(translate("at_upd_st_downloading"), lat)
	elseif st == "avail" then
		text = string.format(translate("at_upd_st_avail"), lat)
	elseif st == "ready" then
		text = string.format(translate("at_upd_st_ready"), lat)
	elseif st == "err" then
		text = string.format(translate("at_upd_st_err"), cur)
	elseif st == "staged" then
		text = translate("at_upd_st_staged")
	elseif st == "deferred" then
		text = translate("at_upd_st_deferred")
	elseif st == "nowrite" then
		text = translate("at_upd_st_failed")
	end
	u.last_lang = localization.GetLanguage()
	u.last_mode = mode
	ui_upd.upd_status:ForceLocalization(text)
	ui_upd.upd_status:Name(text)
	if ui_upd.upd_reload then
		ui_upd.upd_reload:Visible(u.pending_reload == true)
	end
end

function H.upd_mirror_url(mirror, ref, file)
	local url = mirror.base .. ref .. "/" .. file
	if mirror.bust and ref == "main" and os and type(os.time) == "function" then
		url = url .. "?t=" .. tostring(math.floor(os.time()))
	end
	return url
end

function H.upd_fetch(urls, idx, timeout_sec, validate_fn, on_done, is_stale_fn)
	if is_stale_fn and is_stale_fn() then
		return
	end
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
		if is_stale_fn and is_stale_fn() then
			return
		end
		local body = res and res.response or nil
		local ok = res and tonumber(res.code) == 200 and type(body) == "string" and #body > 0
		local rejection
		if ok and validate_fn then
			local checked, valid, why = pcall(validate_fn, body)
			ok = checked and valid == true
			if not ok then rejection = checked and why or "validation_failed" end
		end
		if ok then
			on_done(true, body)
			return
		end
		if idx < #urls then
			H.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else
			local err = res and (res.error_message or tostring(res.code or "err")) or "err"
			on_done(false, rejection or err)
		end
	end, K.DB_KEY .. "_upd_" .. tostring(idx))
	if not completed and (not ran or sent == false) then
		completed = true
		if idx < #urls then
			H.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else
			on_done(false, "send_fail")
		end
	end
end

function H.upd_parse_changelog(body, target_ver)
	if type(body) ~= "string" or #body == 0 then
		return nil
	end
	local ru_list, en_list = {}, {}
	local tgt_v = H.upd_parse_ver(target_ver)
	local in_target = false
	local matched_any = false
	local seen_header = false
	local cur_lang = nil
	for raw in body:gmatch("[^\r\n]+") do
		local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
		local hdr = line:match("^%[(.-)%]$")
		if hdr then
			seen_header = true
			local hv = H.upd_parse_ver(hdr)
			if tgt_v and hv and H.upd_ver_cmp(hv, tgt_v) == 0 then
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
	if #ru_list == 0 then
		ru_list = en_list
	end
	if #en_list == 0 then
		en_list = ru_list
	end
	return { ru = ru_list, en = en_list }
end

function H.upd_fetch_changelog(target_ver, on_done, is_stale_fn)
	local urls = {}
	for _, m in ipairs(K.UPD_MIRRORS) do
		urls[#urls + 1] = H.upd_mirror_url(m, target_ver, "changelog.txt")
	end
	for _, m in ipairs(K.UPD_MIRRORS) do
		urls[#urls + 1] = H.upd_mirror_url(m, "main", "changelog.txt")
	end
	H.upd_fetch(urls, 1, 6, function(body)
		return type(body) == "string" and #body > 0 and not body:find("^%s*<")
	end, function(ok, body)
		if ok then
			on_done(H.upd_parse_changelog(body, target_ver))
		else
			on_done(nil)
		end
	end, is_stale_fn)
end

function H.upd_open_card(mode, manual)
	if not manual and not H.upd_lobby() then return end
	local u = state.upd
	u.card_generation = (u.card_generation or 0) + 1
	u.card_open, u.card_manual = true, manual == true
	u.card_mode = mode or "whatsnew"
	u.card_opened_at = os.clock()
	u.pressed, u.card_rect, u.btns = nil, nil, {}
	u.scroll = 0
	u.max_scroll = 0
	u.sb_rect = nil
	u.sb_drag = nil
end

function H.upd_wrap_lines(font, fsz, text, max_w)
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
	if cur ~= "" then
		lines[#lines + 1] = cur
	end
	if #lines == 0 then
		lines[1] = ""
	end
	return lines
end

function H.upd_notes_for_card()
	local u = state.upd
	local lang = localization.GetLanguage()
	local is_ru = (lang == "ru")
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		if u.remote_notes then
			local list = is_ru and u.remote_notes.ru or u.remote_notes.en
			if list and #list > 0 then
				return list
			end
		end
		return { translate("at_upd_card_fallback") }
	end
	local local_list = is_ru and K.CHANGELOG.ru or K.CHANGELOG.en
	if local_list and #local_list > 0 then
		return local_list
	end
	return K.CHANGELOG.en or { translate("at_upd_card_fallback") }
end

function H.upd_sections_for_card()
	local u = state.upd
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		return { { ver = tostring(u.latest or K.VERSION), items = H.upd_notes_for_card() } }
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
		if #out > 0 then
			return out
		end
	end
	return { { ver = K.VERSION, items = H.upd_notes_for_card() } }
end

function H.upd_get_layout(text_w)
	local u = state.upd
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
	local sections = H.upd_sections_for_card()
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
			local lines = H.upd_wrap_lines(R.font_n, 13, s_items[b_i], text_w)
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

function H.upd_dl_mark(active)
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if not has_db then return end
	local k = "__better_dl_" .. K.DB_KEY
	if active then
		local now_ep = (os and type(os.time) == "function") and os.time() or math.floor(os.clock())
		db[k] = tostring(now_ep)
		local idx_s = db["__better_uc_ids"]
		if type(idx_s) ~= "string" or idx_s == "" then
			db["__better_uc_ids"] = K.DB_KEY
		elseif not (("," .. idx_s .. ","):find("," .. K.DB_KEY .. ",", 1, true)) then
			db["__better_uc_ids"] = idx_s .. "," .. K.DB_KEY
		end
	elseif db[k] ~= nil then
		db[k] = nil
	end
end

function H.upd_any_other_downloading()
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if not has_db then return false end
	local now_ep = (os and type(os.time) == "function") and os.time() or math.floor(os.clock())
	local ids = { "invoker_pro", "tinker_pro", "arc_pro", "chen_pro", "meepo_pro", "techies_pro", "rubick_pro", "armlet_pro" }
	local idx_s = db["__better_uc_ids"]
	if type(idx_s) == "string" and idx_s ~= "" then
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
			local raw = db["__better_dl_" .. id]
			local ts = tonumber(raw)
			if ts and math.abs(now_ep - ts) <= 15 then
				return true
			elseif ts and math.abs(now_ep - ts) > 30 then
				db["__better_dl_" .. id] = nil
			end
		end
	end
	return false
end

function H.upd_mode()
	return ui_upd.upd_mode and ui_upd.upd_mode:Get() or 0
end

function H.upd_lobby()
	if lease.own ~= nil or lease.pending or settling then return false end
	if not Engine or type(Engine.IsInGame) ~= "function" then return false end
	local ok, playing = pcall(Engine.IsInGame)
	return ok and playing == false
end

function H.upd_hint(key)
	if Render and type(Render.CenteredNotification) == "function" then
		Render.CenteredNotification(translate("at_upd_hint_" .. key), 7.0)
	end
end

function H.upd_stop(st, reason, hint)
	local u = state.upd
	u.req_id = u.req_id + 1
	if u.st == "downloading" then H.upd_dl_mark(false) end
	u.st, u.err, u.request_mode, u.reload_at = st, reason, nil, nil
	u.pressed = nil
	if reason and Log and type(Log.Write) == "function" then
		Log.Write("[Armlet Pro] update " .. st .. " " .. tostring(reason))
	end
	H.upd_refresh_ui()
	if hint then H.upd_hint(hint) end
end

function H.upd_schedule_reload(reason, delay)
	local u = state.upd
	u.pending_reload = true
	u.ready_id = u.req_id
	u.reload_reason = reason
	u.reload_at = delay and (os.clock() + delay) or nil
	u.reload_wait = false
	H.upd_refresh_ui()
end

function H.upd_mode_changed()
	if not H.upd_owner() then return end
	local u = state.upd
	local mode = H.upd_mode()
	if u.pending_reload and ((u.reload_reason ~= "dedup" and mode ~= 1) or (u.reload_reason == "dedup" and mode == 2)) then
		-- Cancelling auto-reload leaves the verified installation available manually.
		u.reload_at, u.pressed = nil, nil
		H.upd_refresh_ui()
	elseif u.request_mode ~= nil and not u.request_manual and mode ~= u.request_mode then
		if not u.card_manual then
			u.card_open = false
			H.upd_stack_clear()
		end
		H.upd_stop(u.pending_reload and "ready" or "idle", "mode_changed")
	else
		if mode ~= 1 and u.reload_reason ~= "dedup" then u.reload_at = nil end
		H.upd_refresh_ui()
	end
end

-- Both the request generation and the script generation must still be live.
function H.upd_valid(id)
	local u = state.upd
	if id ~= u.req_id or not H.upd_owner() then return false end
	if not u.request_manual and (H.upd_mode() ~= u.request_mode or u.request_mode == 2) then
		H.upd_mode_changed()
		return false
	end
	if not u.request_manual and not H.upd_lobby() then
		H.upd_stop("deferred", "not_lobby", nil)
		return false
	end
	return true
end

function H.upd_install(target_ver, manual)
	local u = state.upd
	local mode = H.upd_mode()
	if not H.upd_owner() or u.pending_reload or u.st == "downloading" then return end
	if not manual and mode ~= 1 then return end
	local target = H.upd_parse_ver(target_ver)
	if not target or target_ver ~= u.latest or H.upd_ver_cmp(target, H.upd_parse_ver(K.VERSION)) <= 0 then return end
	if not manual and not H.upd_lobby() then
		H.upd_stop("deferred", "not_lobby", nil)
		return
	end
	local path = H.upd_script_path()
	if not path then
		H.upd_stop("nowrite", "no_scripts_dir", "failed")
		return
	end
	u.req_id = u.req_id + 1
	local my_id = u.req_id
	u.request_manual, u.request_mode = manual == true, mode
	u.st, u.err, u.busy_since = "downloading", nil, os.clock()
	u._dl_hb_at = u.busy_since
	H.upd_dl_mark(true)
	H.upd_refresh_ui()
	local urls = {}
	for _, m in ipairs(K.UPD_MIRRORS) do
		urls[#urls + 1] = H.upd_mirror_url(m, target_ver, K.UPD_FILE)
	end
	local function permitted()
		return H.upd_valid(my_id) and u.st == "downloading" and u.latest == target_ver
	end
	H.upd_fetch(urls, 1, 15, function(body)
		return H.upd_validate_script(body, target_ver)
	end, function(ok, body)
		if not permitted() then return end
		if not ok then
			H.upd_stop("err", body or "download", "failed")
			return
		end
		if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
		local target_path = path
		local orig_bytes = H.upd_strip_bom(H.upd_read_file(target_path))
		local ran, wrote, why = pcall(H.upd_write_file, target_path, body, permitted)
		local verified = ran and wrote == true and H.upd_read_file(target_path) == body
		if not verified and permitted() and not (ran and why == "staged") then
			local fname = (target_path and target_path:match("([^/]+)$")) or K.UPD_FILE
			local rel_path = "scripts/" .. fname
			if rel_path ~= target_path and H.upd_path_safe(rel_path) then
				local rel_before = H.upd_read_file(rel_path)
				local ran2, wrote2, why2 = pcall(H.upd_write_file, rel_path, body, permitted)
				if ran2 and wrote2 == true and H.upd_read_file(rel_path) == body then
					local after_target = H.upd_read_file(target_path)
					if after_target == body or (after_target == nil and orig_bytes == nil) then
						path = rel_path
						verified = true
					else
						local restored = false
						if rel_before == nil then
							if H.upd_path_safe(rel_path) and os and type(os.remove) == "function" then
								pcall(os.remove, rel_path)
								restored = H.upd_read_file(rel_path) == nil
							end
						elseif H.upd_path_safe(rel_path) and os and type(os.rename) == "function"
							and H.upd_read_file(rel_path .. ".backup") == rel_before then
							if os and type(os.remove) == "function" then
								local ok_r, res_r = pcall(os.rename, rel_path .. ".backup", rel_path)
								if not (ok_r and res_r) then
									pcall(os.remove, rel_path)
									ok_r, res_r = pcall(os.rename, rel_path .. ".backup", rel_path)
								end
								restored = ok_r and res_r == true and H.upd_read_file(rel_path) == rel_before
							end
						end
						if not restored and rel_before ~= nil and H.upd_path_safe(rel_path) and io and type(io.open) == "function" then
							local fr = io.open(rel_path, "wb")
							if fr then
								local ok_w, res_w = pcall(function() return fr:write(rel_before) end)
								local ok_f, res_f = pcall(function() return fr:flush() end)
								local ok_c, res_c = pcall(function() return fr:close() end)
								restored = ok_w and res_w ~= nil and ok_f and res_f ~= false and ok_c and res_c ~= false
									and H.upd_read_file(rel_path) == rel_before
							end
						end
						if not restored and Log and type(Log.Write) == "function" then
							Log.Write("[" .. K.SCRIPT_TITLE .. "] Failed to roll back fallback copy: " .. rel_path)
						end
						if H.upd_path_safe(rel_path .. ".tmp") and os and type(os.remove) == "function" then
							pcall(os.remove, rel_path .. ".tmp")
						end
						ran, wrote, why = true, false, "path_mismatch"
					end
				elseif ran2 and why2 == "staged" then
					ran, wrote, why = ran2, wrote2, why2
				end
			end
		end
		if my_id ~= u.req_id or not H.upd_owner() then return end
		if not verified then
			local staged = ran and why == "staged"
			H.upd_stop(staged and "staged" or "nowrite", tostring(ran and why or wrote),
				staged and "staged" or "failed")
			return
		end
		local path_low = path:lower()
		local kept_name_low = (path:match("([^/]+)$") or K.UPD_FILE):lower()
		local all_files = H.upd_scan_files(true)
		for i = 1, #all_files do
			local f = all_files[i]
			if f.path:lower() ~= path_low and (f.name or ""):lower() ~= kept_name_low and not f.is_canon then
				local fb = H.upd_strip_bom(H.upd_read_file(f.path))
				if fb ~= nil and (fb == body or (orig_bytes ~= nil and fb == orig_bytes)) then
					if H.upd_path_safe(f.path) and os and type(os.remove) == "function" then
						pcall(os.remove, f.path)
					end
					if H.upd_read_file(f.path) == nil and Log and type(Log.Write) == "function" then
						Log.Write("[" .. K.SCRIPT_TITLE .. "] Cleaned duplicate after update: " .. f.name)
					end
				elseif Log and type(Log.Write) == "function" then
					Log.Write("[" .. K.SCRIPT_TITLE .. "] Kept differing script copy after update: " .. f.name .. " (" .. f.ver .. ")")
				end
			end
		end
		H.upd_dl_mark(false)
		H.inventory = nil
		H.upd_kv_set("upd_post_ver", target_ver)
		u.st = "ready"
		local auto = not manual and H.upd_mode() == 1 and H.upd_lobby()
		if u.card_open then u.card_mode = "ready" end
		H.upd_schedule_reload("update", auto and 1.5 or nil)
		if Render and type(Render.CenteredNotification) == "function" then
			local key = auto and "at_upd_toast_ready" or "at_upd_toast_ready_manual"
			Render.CenteredNotification(string.format(translate(key), target_ver), 5.0)
		end
	end, function() return not permitted() end)
end

function H.upd_reload(manual)
	local u = state.upd
	if not H.upd_owner() or not u.pending_reload or u.ready_id ~= u.req_id then return end
	if not manual then
		if u.reload_reason == "dedup" then
			if H.upd_mode() == 2 then
				u.reload_at = nil
				return
			end
		elseif u.request_manual or u.request_mode ~= 1 or H.upd_mode() ~= 1 then
			u.reload_at = nil
			return
		end
	end
	if not manual then
		if not H.upd_lobby() or H.upd_any_other_downloading() then
			u.reload_at = os.clock() + 1.0
			return
		end
	elseif H.upd_any_other_downloading() then
		u.reload_at = nil
		H.upd_hint("deferred")
		return
	end
	if manual and type(release) == "function" and (lease.own ~= nil or lease.pending) then
		pcall(release, "OFF")
	end
	if manual and (lease.own ~= nil or lease.pending or settling) then
		u.reload_wait = true
		u.reload_wait_since = os.clock()
		H.upd_hint("deferred")
		H.upd_refresh_ui()
		return
	end
	if u.reload_reason == "dedup" and os and type(os.time) == "function" then
		local now_ts = os.time()
		if now_ts > 0 then H.upd_kv_set("dup_reload_at", now_ts) end
	end
	local prev_reason = u.reload_reason
	u.reload_at, u.pending_reload, u.card_open = nil, false, false
	u.ready_id, u.reload_reason, u.reload_wait = nil, nil, false
	H.upd_stack_clear()
	H.upd_refresh_ui()
	local ok, result = pcall(Engine.ReloadScriptSystem)
	if (not ok or result == false) and H.upd_owner() then
		u.pending_reload, u.ready_id, u.reload_reason = true, u.req_id, prev_reason
		u.reload_at, u.reload_wait = nil, false
		H.upd_hint("reload")
		H.upd_refresh_ui()
	end
end

function H.upd_check(manual)
	local u = state.upd
	local mode = H.upd_mode()
	if not H.upd_owner() or u.st == "downloading" or u.st == "checking" or u.pending_reload then return end
	if not manual and not H.upd_lobby() then return end
	if not manual and (mode == 2 or u.st == "staged") then return end
	if type(K.UPD_MIRRORS) ~= "table" or #K.UPD_MIRRORS == 0 then return end
	if manual and (u.dup_warn or u.st == "nowrite") then H.upd_dedup_on_load(true) end
	if u.pending_reload then return end
	u.req_id = u.req_id + 1
	local my_id = u.req_id
	u.request_manual, u.request_mode = manual == true, mode
	u.st, u.err, u.busy_since, u.checked_latest = "checking", nil, os.clock(), false
	if u.card_mode == "avail" then
		u.card_open, u.pressed = false, nil
		H.upd_stack_clear()
	end
	H.upd_refresh_ui()
	local urls = {}
	for _, m in ipairs(K.UPD_MIRRORS) do
		urls[#urls + 1] = H.upd_mirror_url(m, "main", "version.txt")
	end
	local function stale() return not H.upd_valid(my_id) end
	H.upd_fetch(urls, 1, 6, function(body)
		return H.upd_parse_ver(body) ~= nil and not body:find("<")
	end, function(ok, body)
		if stale() or u.st ~= "checking" then return end
		local rv_t = ok and H.upd_parse_ver(body)
		local cv_t = H.upd_parse_ver(K.VERSION)
		if not rv_t or not cv_t then
			H.upd_stop("err", body or "version", manual and "failed" or nil)
			return
		end
		local rv = string.format("v%d.%d.%d", rv_t[1], rv_t[2], rv_t[3])
		if H.upd_ver_cmp(rv_t, cv_t) <= 0 then
			u.checked_latest, u.st, u.latest = true, "idle", nil
			H.upd_refresh_ui()
			if manual and Render and type(Render.CenteredNotification) == "function" then
				Render.CenteredNotification(string.format(translate("at_upd_toast_latest"), K.VERSION), 4.0)
			end
			return
		end
		local function skipped()
			return not manual and mode == 0 and rv == tostring(H.upd_kv_get("upd_skip_ver", ""))
		end
		if skipped() then
			u.st, u.latest = "idle", nil
			H.upd_refresh_ui()
			return
		end
		u.latest, u.remote_notes = rv, nil
		if not manual and mode == 1 then
			H.upd_install(rv, false)
			return
		end
		u.st = "avail"
		H.upd_refresh_ui()
		H.upd_fetch_changelog(rv, function(notes)
			if stale() or skipped() or u.st ~= "avail" then return end
			u.remote_notes = notes
			if manual or u.auto_shown ~= rv then
				u.auto_shown = rv
				H.upd_open_card("avail", manual)
			elseif u.notified ~= rv then
				u.notified = rv
				if Render and type(Render.CenteredNotification) == "function" then
					Render.CenteredNotification(string.format(translate("at_upd_toast_avail"), rv), 6.0)
				end
			end
		end, stale)
	end, stale)
end

function H.upd_dedup_on_load(force)
	if not H.upd_owner() then return end
	H.upd_loaded()
	local u = state.upd
	local removed, locked, need_reload = H.upd_consolidate_files(force)
	local inv = H.inventory
	local warn_n = (inv and inv.extras or locked) or 0
	u.dup_warn = (warn_n > 0) and warn_n or nil
	u.conflict = (locked > 0)
	if locked > 0 and Render and type(Render.CenteredNotification) == "function" then
		Render.CenteredNotification(string.format(translate("at_upd_toast_dedup_lock"), locked), 9.0)
	end
	if removed > 0 then
		if need_reload then
			H.upd_kv_set("dup_cleaned", tostring(removed))
			local now_ts = (os and type(os.time) == "function") and os.time() or 0
			local last_ts = tonumber(H.upd_kv_get("dup_reload_at", 0)) or 0
			if now_ts == 0 or (now_ts - last_ts) >= 60 then
				H.upd_schedule_reload("dedup", H.upd_mode() ~= 2 and 1.0 or nil)
			elseif Render and type(Render.CenteredNotification) == "function" then
				Render.CenteredNotification(string.format(translate("at_upd_toast_dedup"), removed), 7.0)
			end
		elseif Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(translate("at_upd_toast_dedup"), removed), 7.0)
		end
	end
	local prev_cleaned = tonumber(H.upd_kv_get("dup_cleaned", "")) or 0
	if prev_cleaned > 0 and not (u.pending_reload and u.reload_reason == "dedup") then
		H.upd_kv_set("dup_cleaned", nil)
		if Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(translate("at_upd_toast_dedup"), prev_cleaned), 7.0)
		end
	end
end

function H.upd_tick()
	local u = state.upd
	local clk = os.clock()
	if not H.upd_owner() then return end
	if u.reload_wait then
		if settling then pcall(settleOff) end
		if not u.pending_reload or u.ready_id ~= u.req_id then
			u.reload_wait = false
		elseif lease.own == nil and not lease.pending and not settling then
			u.reload_wait = false
			H.upd_reload(true)
			return
		elseif clk - (u.reload_wait_since or clk) > 2.0 then
			u.reload_wait = false
			H.upd_hint("reload")
			H.upd_refresh_ui()
		end
	end
	if clk - (u.last_tick or 0) < 0.05 then return end
	u.last_tick = clk
	local mode = H.upd_mode()
	if u.last_mode ~= mode then
		H.upd_mode_changed()
	elseif u.last_lang ~= localization.GetLanguage() then
		H.upd_refresh_ui()
	end
	local lobby = H.upd_lobby()
	if u.st == "downloading" or u.st == "checking" then
		if not H.upd_valid(u.req_id) then return end
		if clk - u.busy_since > (u.st == "downloading" and 125 or 30) then
			H.upd_stop("err", "timeout", u.request_manual and "failed" or nil)
		elseif u.st == "downloading" and clk - u._dl_hb_at >= 1.5 then
			u._dl_hb_at = clk
			H.upd_dl_mark(true)
		end
	end
	if not lobby then return end
	if not u.post_checked then
		u.post_checked = true
		if tostring(H.upd_kv_get("upd_post_ver", "")) == K.VERSION then
			H.upd_kv_set("upd_post_ver", nil)
			H.upd_open_card("done")
		end
	end
	if u.pending_reload and u.reload_at and clk >= u.reload_at then
		H.upd_reload(false)
		return
	end
	if mode == 2 or u.pending_reload or u.card_open then return end
	if (u.first and clk - u.start_clock >= 2.0) or (not u.first and clk >= u.next_tick) then
		u.first, u.next_tick = false, clk + K.UPD_CHECK_SEC
		H.upd_check(false)
	end
end

function H.upd_draw_btn(id, bx, by, bw, bh, label, accent_fill, e, ac)
	local hov = Input.IsCursorInRect(bx, by, bw, bh)
	local u = state.upd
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
	local tsz = H.text_size(R.font_b, 12, label)
	Render.Text(R.font_b, 12, label, Vec2(bx + math.floor((bw - tsz.x) * 0.5), by + math.floor((bh - tsz.y) * 0.5)), txt)
end

function H.upd_stack_clear()
	local reg = _G and _G.__better_upd_cards
	if type(reg) == "table" and reg[K.DB_KEY] ~= nil then
		reg[K.DB_KEY] = nil
	end
	local u = state.upd
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if has_db and (not u or u._stack_db_at ~= 0) then
		if db["__better_uc_" .. K.DB_KEY] ~= nil then
			db["__better_uc_" .. K.DB_KEY] = nil
		end
	end
	if u then
		u._stack_db_at = 0
		u._stack_db_h = 0
		u._stack_op_ep = 0
	end
end

function H.upd_stack_collect(clk)
	local out = {}
	local seen = {}
	local now_ep = (os and type(os.time) == "function") and os.time() or math.floor(clk)
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if has_db then
		local ids = { "invoker_pro", "tinker_pro", "arc_pro", "chen_pro", "meepo_pro", "techies_pro", "rubick_pro", "armlet_pro", K.DB_KEY }
		local idx_s = db["__better_uc_ids"]
		if type(idx_s) == "string" and idx_s ~= "" then
			for tok in idx_s:gmatch("[^,]+") do
				if tok ~= "" then
					ids[#ids + 1] = tok
				end
			end
		end
		for i = 1, #ids do
			local id = ids[i]
			if not seen[id] then
				local raw = db["__better_uc_" .. id]
				if type(raw) == "string" and raw ~= "" then
					local hs, os_s, ts_s = raw:match("^(%d+)|([%d%.]+)|(%d+)$")
					local h_v, op_v, ts_v = tonumber(hs), tonumber(os_s), tonumber(ts_s)
					if h_v and op_v and ts_v and math.abs(now_ep - ts_v) <= 3 then
						seen[id] = true
						out[#out + 1] = { id = id, h = h_v, opened_at = op_v }
					elseif ts_v and math.abs(now_ep - ts_v) > 8 then
						db["__better_uc_" .. id] = nil
					end
				end
			end
		end
	end
	local reg = _G and _G.__better_upd_cards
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

function H.upd_stack_pos(w, h, scr, clk, opened_at)
	local now_ep = (os and type(os.time) == "function") and os.time() or math.floor(clk)
	local op_ep = state.upd and state.upd._stack_op_ep
	if not op_ep or op_ep <= 0 then
		op_ep = now_ep
		if state.upd then state.upd._stack_op_ep = op_ep end
	end
	if _G then
		if type(_G.__better_upd_cards) ~= "table" then
			_G.__better_upd_cards = {}
		end
		_G.__better_upd_cards[K.DB_KEY] = { id = K.DB_KEY, w = w, h = h, opened_at = op_ep, ts = clk }
	end
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if has_db and state.upd then
		local h_i = math.floor(h)
		if (clk - (state.upd._stack_db_at or 0)) >= 0.45 or state.upd._stack_db_h ~= h_i then
			if (state.upd._stack_db_at or 0) == 0 then
				local idx_s = db["__better_uc_ids"]
				local cur_i = (type(idx_s) == "string") and idx_s or ""
				if not ("," .. cur_i .. ","):find("," .. K.DB_KEY .. ",", 1, true) then
					db["__better_uc_ids"] = (cur_i == "") and K.DB_KEY or (cur_i .. "," .. K.DB_KEY)
				end
			end
			state.upd._stack_db_at = clk
			state.upd._stack_db_h = h_i
			db["__better_uc_" .. K.DB_KEY] = string.format("%d|%.2f|%d", h_i, op_ep, now_ep)
		end
	end
	local list = H.upd_stack_collect(clk)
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

function H.upd_is_top_card(clk)
	local list = H.upd_stack_collect(clk)
	if #list == 0 then return true end
	return list[#list].id == K.DB_KEY
end

function H.upd_draw_card()
	local u = state.upd
	if not u.card_open then
		H.upd_stack_clear()
		if u.card_rect ~= nil then
			u.card_rect = nil
			u.btns = {}
			u.sb_rect = nil
			u.sb_drag = nil
		end
		return
	end
	if (not u.card_manual or u.card_mode == "done") and not H.upd_lobby() then
		u.card_open = false
		u.pressed = nil
		H.upd_stack_clear()
		u.card_rect = nil
		u.btns = {}
		u.sb_rect = nil
		u.sb_drag = nil
		return
	end
	H.ensure_render()
	local scr = Render.ScreenSize()
	local ac = H.primary_color()
	local clk = os.clock()
	local t = H.clamp((clk - (u.card_opened_at or clk)) / 0.18, 0, 1)
	local inv_t = 1 - t
	local e = 1 - inv_t * inv_t * inv_t

	local w = 368
	local pad = 16
	local text_w = w - pad * 2 - 26
	local layout = H.upd_get_layout(text_w)
	local wrapped_secs = layout.sections
	local multi_ver = layout.multi_ver
	local content_h = layout.content_h
	local max_view_h = math.max(150, math.min(310, math.floor(scr.y * 0.42)))
	local view_h = math.min(content_h, max_view_h)
	u.max_scroll = math.max(0, content_h - view_h)
	u.scroll = H.clamp(u.scroll or 0, 0, u.max_scroll)

	local is_dl = (u.st == "downloading")
	local is_ready = u.pending_reload == true
	local is_avail = u.card_mode == "avail" and not is_ready and u.st ~= "staged"
	local failure_key = (u.st == "staged" and "at_upd_st_staged")
		or (u.st == "deferred" and "at_upd_st_deferred")
		or ((u.st == "nowrite" or u.st == "err") and "at_upd_st_failed")
	local extra_h = (is_dl or is_ready or failure_key) and 28 or 0
	local header_h = 46
	local footer_h = 30
	local h = pad + header_h + 10 + view_h + extra_h + 10 + footer_h + pad

	local px_s, py_s = H.upd_stack_pos(w, h, scr, clk, u.card_opened_at or clk)
	local px = px_s
	local py = math.floor(py_s + (1 - e) * 8)
	u.card_rect = { x = px, y = py, w = w, h = h }
	u.btns = {}

	Render.FilledRect(Vec2(px - 2, py + 3), Vec2(px + w + 2, py + h + 5), Color(0, 0, 0, math.floor(110 * e)), 12, Enum.DrawFlags.RoundCornersAll)
	Render.FilledRect(Vec2(px, py), Vec2(px + w, py + h), Color(15, 16, 20, math.floor(244 * e)), 10, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(px, py), Vec2(px + w, py + h), Color(255, 255, 255, math.floor(26 * e)), 10, Enum.DrawFlags.RoundCornersAll, 1)

	local ih = H.img(K.ICON_PATH)
	local ix = px + pad
	local iy = py + pad + 2
	if type(ih) == "number" and ih > 0 then
		Render.Image(ih, Vec2(ix, iy), Vec2(24, 24), Color(255, 255, 255, math.floor(255 * e)), 5, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
	end

	local tx = ix + 34
	Render.Text(R.font_b, 14, translate("at_upd_card_title"), Vec2(tx, py + pad - 1), Color(242, 244, 248, math.floor(255 * e)))
	local sub_key = "at_upd_card_sub_cur"
	if u.card_mode == "done" or is_ready then
		sub_key = "at_upd_card_sub_done"
	elseif is_avail then
		sub_key = "at_upd_card_sub_avail"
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
	local psz = H.text_size(R.font_b, 11, pill_text)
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
				local new_ty = H.clamp(cur_my - (u.sb_drag.grab or 0), trk_y0, trk_y0 + travel)
				u.scroll = H.clamp(((new_ty - trk_y0) / travel) * u.max_scroll, 0, u.max_scroll)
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
	Render.PushClip(Vec2(px + pad, body_top), Vec2(px + w - pad, body_bot), false)
	for s_i = 1, #wrapped_secs do
		local sec = wrapped_secs[s_i]
		if sec.y0 > vis_bot then
			break
		end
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
				if b.y0 > vis_bot then
					break
				end
				if b.y1 >= vis_top then
					local by = base_y + b.y0
					Render.FilledCircle(Vec2(px + pad + 4, by + 8), 2.5, col_dot)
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
	Render.PopClip()

	if u.sb_rect then
		local sb = u.sb_rect
		local sb_hov = (u.sb_drag ~= nil) or Input.IsCursorInRect(sb.x, sb.y, sb.w, sb.h)
		Render.FilledRect(Vec2(sb.trk_x, sb.trk_y0), Vec2(sb.trk_x + 6, sb.trk_y0 + sb.trk_h), Color(255, 255, 255, math.floor((sb_hov and 28 or 18) * e)), 3, Enum.DrawFlags.RoundCornersAll)
		Render.FilledRect(Vec2(sb.trk_x, sb.th_y), Vec2(sb.trk_x + 6, sb.th_y + sb.th_h), Color(ac.r, ac.g, ac.b, math.floor((sb_hov and 245 or 185) * e)), 3, Enum.DrawFlags.RoundCornersAll)
	end

	local fy_base = body_bot
	if is_dl then
		Render.Text(R.font_n, 12, translate("at_upd_card_dl"), Vec2(px + pad, fy_base), Color(180, 186, 198, math.floor(240 * e)))
		local bar_y = fy_base + 17
		local bar_w = w - pad * 2
		Render.FilledRect(Vec2(px + pad, bar_y), Vec2(px + pad + bar_w, bar_y + 4), Color(255, 255, 255, math.floor(20 * e)), 2, Enum.DrawFlags.RoundCornersAll)
		local seg_w = math.floor(bar_w * 0.35)
		local travel = bar_w - seg_w
		local phase = (clk * 1.4) % 1
		local sx = px + pad + math.floor(travel * phase)
		Render.FilledRect(Vec2(sx, bar_y), Vec2(sx + seg_w, bar_y + 4), Color(ac.r, ac.g, ac.b, math.floor(235 * e)), 2, Enum.DrawFlags.RoundCornersAll)
	elseif is_ready then
		Render.Text(R.font_n, 12, translate("at_upd_card_ready"), Vec2(px + pad, fy_base + 4), Color(94, 224, 140, math.floor(245 * e)))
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
		H.upd_draw_btn("reload", px + pad, fy, bw1, footer_h, translate("at_upd_btn_reload"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + bw1 + 8, fy, bw2, footer_h, translate("at_upd_btn_later"), "soft", e, ac)
	elseif is_dl then
		H.upd_draw_btn("later", px + pad, fy, inner_w, footer_h, translate("at_upd_btn_later"), "soft", e, ac)
	elseif is_avail then
		local gap = 6
		local bw3 = math.floor((inner_w - gap * 2) * 0.30)
		local bw2 = math.floor((inner_w - gap * 2) * 0.28)
		local bw1 = inner_w - gap * 2 - bw2 - bw3
		H.upd_draw_btn("update", px + pad, fy, bw1, footer_h, translate("at_upd_btn_update"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + bw1 + gap, fy, bw2, footer_h, translate("at_upd_btn_later"), "soft", e, ac)
		H.upd_draw_btn("skip", px + pad + bw1 + gap + bw2 + gap, fy, bw3, footer_h, translate("at_upd_btn_skip"), "ghost", e, ac)
	else
		H.upd_draw_btn("ok", px + pad, fy, inner_w, footer_h, translate("at_upd_btn_ok"), "soft", e, ac)
	end
end

function H.upd_button_at(mx, my)
	for _, b in ipairs(state.upd.btns) do
		if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then return b.id end
	end
end

function H.upd_on_key(data)
	local u = state.upd
	if not data then return true end
	if u.card_open and (not u.card_manual or u.card_mode == "done") and not H.upd_lobby() then
		u.card_open, u.pressed, u.sb_drag, u.card_rect = false, nil, nil, nil
		H.upd_stack_clear()
	end
	if not u.card_open then
		if u.mouse_down and data.key == Enum.ButtonCode.KEY_MOUSE1 and data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
			u.mouse_down, u.sb_drag, u.pressed = false, nil, nil
			return false
		end
		return true
	end
	if data.key == Enum.ButtonCode.KEY_ESCAPE and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		if not H.upd_is_top_card(os.clock()) then
			return true
		end
		u.reload_at = nil
		u.pressed = nil
		u.mouse_down = false
		u.card_open = false
		H.upd_stack_clear()
		u.sb_drag = nil
		return false
	end
	local mx, my = Input.GetCursorPos()
	local r = u.card_rect
	local inside = r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
	local is_scroll_up = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_UP)
		or (data.key == Enum.ButtonCode.KEY_MWHEELUP and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	local is_scroll_down = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_DOWN)
		or (data.key == Enum.ButtonCode.KEY_MWHEELDOWN and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	if (is_scroll_up or is_scroll_down) and inside then
		if (u.max_scroll or 0) > 0 then
			local step = is_scroll_up and -42 or 42
			u.scroll = H.clamp((u.scroll or 0) + step, 0, u.max_scroll)
		end
		return false
	end
	local not_in_game = not (Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame())
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN and (u.max_scroll or 0) > 0 and (inside or (not_in_game and H.upd_is_top_card(os.clock()))) then
		if data.key == Enum.ButtonCode.KEY_UP or data.key == Enum.ButtonCode.KEY_DOWN
			or data.key == Enum.ButtonCode.KEY_PAGEUP or data.key == Enum.ButtonCode.KEY_PAGEDOWN
		then
			local kstep = (data.key == Enum.ButtonCode.KEY_UP) and -34
				or (data.key == Enum.ButtonCode.KEY_DOWN) and 34
				or (data.key == Enum.ButtonCode.KEY_PAGEUP) and -140
				or 140
			u.scroll = H.clamp((u.scroll or 0) + kstep, 0, u.max_scroll)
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
				local new_ty = H.clamp(my - sb.th_h * 0.5, sb.trk_y0, sb.trk_y0 + sb.travel)
				u.scroll = H.clamp(((new_ty - sb.trk_y0) / sb.travel) * u.max_scroll, 0, u.max_scroll)
				u.sb_drag = { grab = sb.th_h * 0.5 }
			end
			u.mouse_down = true
			return false
		end
		if inside then
			u.mouse_down = true
			local id = H.upd_button_at(mx, my)
			if id then
				u.pressed = { id=id, gen=u.card_generation, mode=u.card_mode, st=u.st, req=u.req_id,
					ver=u.latest, policy=H.upd_mode(), lobby=H.upd_lobby() }
			end
			return false
		end
		return true
	elseif data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if not u.mouse_down then return true end
		local p = u.pressed
		u.mouse_down, u.pressed, u.sb_drag = false, nil, nil
		-- Always consume the matching release, even after dragging outside.
		if not p or not inside or p.id ~= H.upd_button_at(mx, my)
			or p.gen ~= u.card_generation or p.mode ~= u.card_mode or p.st ~= u.st
			or p.req ~= u.req_id or p.ver ~= u.latest or p.policy ~= H.upd_mode() then return false end
		if p.id == "close" or p.id == "later" or p.id == "ok" or p.id == "skip" then
			if p.id == "skip" and u.latest then H.upd_kv_set("upd_skip_ver", u.latest) end
			u.reload_at, u.card_open = nil, false
			H.upd_stack_clear()
		elseif p.id == "update" or p.id == "reload" then
			if p.id == "reload" then
				H.upd_reload(true)
			elseif u.latest then
				H.upd_install(u.latest, true)
			end
		end
		return false
	end
	return true
end

if ui_upd.upd_mode then ui_upd.upd_mode:SetCallback(H.upd_mode_changed) end
if ui_upd.upd_check then
	ui_upd.upd_check:SetCallback(function()
		H.upd_check(true)
	end)
end
if ui_upd.upd_changelog then
	ui_upd.upd_changelog:SetCallback(function()
		local u = state.upd
		if u.card_open then
			u.card_open = false
			H.upd_stack_clear()
			return
		end
		local mode = u.pending_reload and "ready" or ((u.st == "avail") and "avail" or "whatsnew")
		H.upd_open_card(mode, true)
	end)
end
if ui_upd.upd_reload then
	ui_upd.upd_reload:SetCallback(function() H.upd_reload(true) end)
end

function script.OnKeyEvent(event)
    if (state.upd.card_open or state.upd.mouse_down) and H.upd_on_key(event) == false then return false end
    if not state.swallow and (not controls.enable:Get() or not controls.pill:Get()) then return true end
    local ok,pass=guard("key",hud.key,event)
    if not ok then hud.reset() return true end
    return pass
end
function script.OnUpdateEx()
    H.upd_tick()
end
function script.OnFrame()
    guard("update card",H.upd_draw_card)
    guard("preview",hud.drawPreview)
end
function script.OnScriptsLoaded()
    H.upd_dedup_on_load()
    H.upd_refresh_ui()
end
function script.OnGameEnd()
    state.timing=nil
    stop("END")
    hud.reset(true)
    state.clock,state.seq=0,0
    state.dead,state.heartbeat=false,nil
    errors={}
end
newLife()
guard("preset",state.applyPreset)
state.debug=controls.debug:Get()
trace("event=PROFILE onhit=%s history=%s dot=%s keep=%s limits=%s recovery=true",tostring(controls.onhit:Get()),
    tostring(controls.history:Get()),tostring(controls.dot:Get()),tostring(controls.keep:Get()),tostring(controls.limits:Get()))
for name,w in pairs(widgets) do
    w:SetCallback(function() guard("option "..name,option,name) end)
end
availability()
if controls.enable:Get() then guard("bind",observe) end
H.upd_claim()
return script
