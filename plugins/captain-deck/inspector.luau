--!strict
-- Captain Deck v2 — Crew Inspector: selaras 100% dengan tema, surface, komponen, & Model/Reasoning Card bawaan Zeron.

local Badge = require("@ds/badge")
local Button = require("@ds/button")
local EffortSlider = require("@ds/effort_slider")
local Icon = require("@ds/icon")
local SearchField = require("@ds/search_field")
local SectionTitle = require("@ds/section_title")
local Select = require("@ds/select")
local Status = require("@ds/status")
local TextArea = require("@ds/text_area")
local TextField = require("@ds/text_field")

local ROLES = {
	{ value = "builder", label = "Builder (Pembuat)" },
	{ value = "reviewer", label = "Reviewer (Pemeriksa)" },
	{ value = "worker", label = "Worker (Umum)" },
	{ value = "verifier", label = "Verifier (Penguji)" },
}

local WORKFLOW_MODES = {
	{ value = "fanout", label = "Parallel Swarm (Banyak worker sekaligus)" },
	{ value = "build_review", label = "Build → Review (Kerjakan lalu periksa otomatis)" },
}

local GUARD_MODES = {
	{ value = "follow_harness", label = "Tanya bila ragu (Ikuti izin chat)" },
	{ value = "ask_first", label = "Selalu klarifikasi dulu sebelum spawn" },
	{ value = "autonomous", label = "Langsung jalankan (Otonom / Full access)" },
}

local STARRED_TAB = "*starred"
local MAX_VISIBLE_MODELS = 50

return function(zeron: any, client: any): any
	local function trim(s: any): string
		if type(s) ~= "string" then return "" end
		return (string.gsub(s, "^%s*(.-)%s*$", "%1"))
	end

	local function rule(): Node
		return ui.div { w_full = true, h = 1, shrink = 0, bg = "$border.subtle" }
	end

	-- Kartu native Zeron: selaras di atas $zeron.panel.tint tanpa kotak hitam kontras kasar.
	local function group_card(children: { any }, border_color: string?): Node
		local props: any = {
			w_full = true,
			p = "$space.3",
			gap = "$space.2",
			rounded = "$radius.xl",
			bg = "$zeron.secondary.bg",
			border = 1,
			border_color = border_color or "$border.subtle",
		}
		for i, child in children do
			props[i] = child
		end
		return ui.column(props)
	end

	local function provider_icon(harness_id: any, size: number?): Node?
		local code = client.provider_svg(harness_id)
		if not code then return nil end
		local s = size or 15
		return ui.svg { code = code, w = s, h = s, shrink = 0 }
	end

	-- Kartu Model & Penalaran inline bergaya persis ModelPicker bawaan Zeron ($surface.overlay + flush SearchField + EffortSlider).
	local InlineModelCard = ui.component(function(props: {
		title: string,
		pick: any,
		effort: any,
	}): Node
		local pick_state = props.pick
		local effort_state = props.effort
		local active_tab = ui.use_state("antigravity")
		local search_q = ui.use_state("")

		local function harness_label(id: string): string
			if id == STARRED_TAB then return "Favorit" end
			for _, h in client.picker_harnesses() do
				if h.id == id then return h.label end
			end
			return id
		end

		local function pick_model(m: any)
			pick_state:set(m.value)
			if type(m.efforts) == "table" and #m.efforts > 0 then
				local cur_e = effort_state:peek()
				local valid = false
				for _, l in m.efforts do
					if l.value == cur_e then valid = true; break end
				end
				if not valid then
					local mid = m.efforts[math.ceil(#m.efforts / 2)]
					effort_state:set(if mid then mid.value else m.efforts[1].value)
				end
			else
				effort_state:set(nil)
			end
		end

		local function selected_model(): any
			return client.find_picker_model(pick_state:get())
		end

		local function selected_efforts(): { any }
			local m = selected_model()
			if m and type(m.efforts) == "table" then
				return m.efforts
			end
			return {}
		end

		local function tab_btn(id: string, label: string, glyph: Node): Node
			return ui.button {
				role = "tab",
				tooltip = label,
				w = 32,
				h = 32,
				shrink = 0,
				relative = true,
				items = "center",
				justify = "center",
				rounded = "$radius.md",
				bg = "#00000000",
				hover = { bg = "$hover" },
				active = { bg = "$pressed" },
				cursor = "pointer",
				on_click = function()
					active_tab:set(id)
					if id ~= STARRED_TAB then
						client.ensure_models(id, false)
					end
				end,
				glyph,
				ui.show(function(): boolean return active_tab:get() == id end, ui.div {
					absolute = true,
					left = 6,
					right = 6,
					bottom = -2,
					h = 2,
					rounded = "$radius.full",
					bg = "$accent",
				}),
			}
		end

		return ui.column {
			w_full = true,
			rounded = "$radius.xl",
			bg = "$surface.overlay",
			border = 1,
			border_color = "$border.subtle",
			overflow = "hidden",

			-- 1. Bar tab provider asli (hanya provider aktif di Zeron, sama seperti ModelPicker bawaan)
			ui.presence(function(): string
				local avail = client.available_harnesses()
				local ids = {}
				for _, h in avail do table.insert(ids, h.id) end
				local sel = tostring(pick_state:get() or "")
				local eff = tostring(effort_state:get() or "")
				return `tabs:{table.concat(ids, ",")}:{sel}:{eff}`
			end, function(): Node
				local avail = client.available_harnesses()
				local m = selected_model()
				local cur_e = effort_state:get()
				local eff_lbl = ""
				if m and type(m.efforts) == "table" and cur_e then
					for _, l in m.efforts do
						if l.value == cur_e then eff_lbl = l.label; break end
					end
				end

				-- Jika tab aktif saat ini ternyata provider tidak terpasang, otomatis pindah ke provider pertama yang tersedia.
				local cur_tab = active_tab:peek()
				if cur_tab ~= STARRED_TAB then
					local found = false
					for _, h in avail do
						if h.id == cur_tab then found = true; break end
					end
					if not found and #avail > 0 then
						ui.after(0, function() active_tab:set(avail[1].id) end)
					end
				end

				local row_nodes: { any } = {
					w_full = true,
					h = 36,
					px = "$space.2",
					gap = "$zeron.space.hair",
					items = "center",
					tab_btn(
						STARRED_TAB,
						"Model Favorit",
						Icon {
							name = function()
								return if active_tab:get() == STARRED_TAB then "star-bold" else "star"
							end,
							size = 15,
							color = function()
								return if active_tab:get() == STARRED_TAB then "$text.primary" else "$text.tertiary"
							end,
						}
					),
				}
				for _, h in avail do
					local ico = provider_icon(h.id, 16)
					if ico then
						table.insert(row_nodes, tab_btn(h.id, h.label, ico))
					end
				end
				table.insert(row_nodes, ui.div { grow = 1, min_w = 0 })
				if m then
					table.insert(row_nodes, ui.row {
						shrink = 1,
						min_w = 0,
						gap = "$space.1",
						items = "center",
						ui.text {
							if eff_lbl ~= "" then `{m.label} · {eff_lbl}` else m.label,
							truncate = true,
							text_size = "$font.size.xs",
							color = "$text.secondary",
						},
						Button {
							tone = "ghost",
							size = "xs",
							tooltip = "Reset ke model bawaan Zeron",
							on_click = function()
								pick_state:set(nil)
								effort_state:set(nil)
							end,
							"×",
						},
					})
				else
					table.insert(row_nodes, ui.text {
						props.title,
						shrink = 0,
						text_size = "$font.size.xs",
						color = "$text.tertiary",
					})
				end
				return ui.row(row_nodes)
			end),

			rule(),

			-- 2. SearchField native Zeron (quiet = true, flush dengan divider seperti ModelPicker asli)
			ui.div {
				w_full = true,
				px = "$space.1",
				SearchField {
					value = search_q,
					placeholder = `Cari model…`,
					size = "sm",
					quiet = true,
					w_full = true,
				},
			},

			rule(),

			-- 3. Daftar model asli dari Zeron (scrollable ringkas, langsung termuat dari cache boot)
			ui.scroll {
				w_full = true,
				h = 156,
				fade = { 8, 8 },
				fade_overflow = true,
				ui.presence(function(): string
					local t = active_tab:get()
					local q = string.lower(trim(search_q:get()))
					local cur = tostring(pick_state:get() or "")
					local tab_loading = if t == STARRED_TAB then tostring(client.is_catalog_loading()) else tostring(client.is_harness_loading(t))
					local models = client.picker_models()
					local favs = client.model_favorites:get()
					local fav_n = 0
					if type(favs) == "table" then
						for _, v in favs do if v == true then fav_n += 1 end end
					end
					return `list:{t}:{q}:{cur}:{tab_loading}:{#models}:{fav_n}`
				end, function(): Node
					local t = active_tab:get()
					local q = string.lower(trim(search_q:get()))
					local cur = tostring(pick_state:get() or "")
					local all = client.picker_models()
					local filtered: { any } = {}
					for _, m in all do
						local tab_ok = if t == STARRED_TAB then client.is_favorite_model(m.value) else (m.harness == t)
						if tab_ok then
							local q_ok = q == ""
								or string.find(string.lower(m.label), q, 1, true) ~= nil
								or string.find(string.lower(m.id or ""), q, 1, true) ~= nil
							if q_ok then
								table.insert(filtered, m)
							end
						end
					end

					if #filtered == 0 then
						local is_this_loading = if t == STARRED_TAB then client.is_catalog_loading() else client.is_harness_loading(t)
						local msg = if is_this_loading
							then `Memuat model {harness_label(t)}…`
							elseif t == STARRED_TAB then "Belum ada model favorit — klik bintang pada model untuk menyimpan."
							elseif q ~= "" then `Tidak ada model yang cocok dengan "{q}".`
							else `Tidak ada model tersedia untuk {harness_label(t)}.`
						return ui.column {
							w_full = true,
							p = "$space.3",
							gap = "$space.2",
							ui.text { msg, w_full = true, wrap = true, text_size = "$font.size.xs", color = "$text.tertiary" },
							if not is_this_loading and t ~= STARRED_TAB and q == "" then
								ui.row {
									Button {
										tone = "ghost",
										size = "xs",
										on_click = function() client.ensure_models(t, true) end,
										"Muat ulang",
									},
								}
							else nil,
						}
					end

					local rows: { any } = { w_full = true, p = "$space.1", gap = 2 }
					local shown_n = math.min(#filtered, MAX_VISIBLE_MODELS)
					for idx = 1, shown_n do
						local m = filtered[idx]
						local is_sel = cur == m.value
						local is_fav = client.is_favorite_model(m.value)
						table.insert(rows, ui.row {
							w_full = true,
							h = 30,
							px = "$space.2",
							gap = "$space.2",
							items = "center",
							rounded = "$radius.md",
							bg = if is_sel then "$zeron.selected.flat.bg" else "#00000000",
							hover = { bg = if is_sel then "$zeron.selected.flat.bg" else "$hover" },
							ui.button {
								grow = 1,
								min_w = 0,
								h = 28,
								gap = "$space.2",
								items = "center",
								justify = "start",
								bg = "#00000000",
								cursor = "pointer",
								on_click = function()
									pick_model(m)
								end,
								provider_icon(m.harness, 15),
								ui.text {
									m.label,
									grow = 1,
									min_w = 0,
									truncate = true,
									text_size = "$font.size.sm",
									weight = if is_sel then "$font.weight.medium" else "$font.weight.normal",
									color = if is_sel then "$text.primary" else "$text.secondary",
								},
							},
							ui.button {
								w = 24,
								h = 24,
								shrink = 0,
								items = "center",
								justify = "center",
								rounded = "$radius.sm",
								bg = "#00000000",
								hover = { bg = "$pressed" },
								cursor = "pointer",
								tooltip = if is_fav then "Hapus dari favorit" else "Simpan ke favorit",
								on_click = function()
									client.toggle_favorite_model(m.value)
								end,
								Icon {
									name = if is_fav then "star-bold" else "star",
									size = 13,
									color = if is_fav then "$text.primary" else "$text.tertiary",
								},
							},
						})
					end
					if #filtered > shown_n then
						table.insert(rows, ui.text {
							`Menampilkan {shown_n} dari {#filtered} model — ketik di kolom cari untuk menyaring.`,
							w_full = true,
							px = "$space.2",
							py = "$space.1",
							wrap = true,
							text_size = "$font.size.xs",
							color = "$text.tertiary",
						})
					end
					return ui.column(rows)
				end),
			},

			-- 4. Slider ASCII Tingkat Penalaran (Reasoning / Effort) asli Zeron, menyatu mulus di dasar kartu
			ui.show(function(): boolean
				return #selected_efforts() > 0
			end, ui.column {
				w_full = true,
				rule(),
				ui.div {
					w_full = true,
					px = "$space.3",
					py = "$space.2",
					EffortSlider {
						value = effort_state,
						levels = selected_efforts,
						title = "PENALARAN",
						on_change = function(v: string)
							effort_state:set(v)
						end,
					},
				},
			}),
		}
	end)

	return ui.component(function(props: { tab: any }): Node
		local tab = props.tab
		local data = if type(tab) == "table" and type(tab.data) == "table" then tab.data else {}
		local initial_cid = if type(data.captain_id) == "string" then data.captain_id else ""

		ui.on_mount(function()
			client.ensure_all_models(false)
		end)

		local selected_cid = ui.use_state(initial_cid)
		local show_launch = ui.use_state(false)
		local launch_mode = ui.use_state("fanout")
		local launch_guard = ui.use_state("follow_harness")
		local launch_stage_tab = ui.use_state("builder")
		local launch_task = ui.use_state("")
		local launch_subtasks = ui.use_state("")
		local launch_pick = ui.use_state(nil :: string?)
		local launch_effort = ui.use_state(nil :: string?)
		local launch_rev_pick = ui.use_state(nil :: string?)
		local launch_rev_effort = ui.use_state(nil :: string?)
		local launching = ui.use_state(false)

		local show_spawn = ui.use_state(false)
		local rules_expanded = ui.use_state(false)
		local digest_expanded = ui.use_state(false)
		local steer_target = ui.use_state("")
		local steer_text = ui.use_state("")
		local confirm_remove = ui.use_state(false)
		local confirm_detach = ui.use_state("")

		local sp_role = ui.use_state("worker")
		local sp_pick = ui.use_state(nil :: string?)
		local sp_effort = ui.use_state(nil :: string?)
		local sp_task = ui.use_state("")
		local sp_prompt = ui.use_state("")

		local function resolve_captain_id(): string
			local cur = selected_cid:get()
			if cur ~= "" and client.captain_of(cur) then return cur end
			if initial_cid ~= "" then
				if client.captain_of(initial_cid) then return initial_cid end
				local w = client.worker_of(initial_cid)
				if w and type(w.captain_id) == "string" and client.captain_of(w.captain_id) then
					return w.captain_id
				end
			end
			local list = client.captains_list()
			if #list > 0 then
				return tostring(list[1].chat_id or "")
			end
			return ""
		end

		local function field(label: string, node: Node): Node
			return ui.column {
				w_full = true,
				gap = "$space.1",
				ui.text { label, text_size = "$font.size.xs", weight = "$font.weight.medium", color = "$text.tertiary" },
				node,
			}
		end

		local function promote_current_chat()
			local sid = client.active_session_id()
			if sid == "" then
				zeron.toast("Buka salah satu chat terlebih dahulu untuk dijadikan Captain.")
				return
			end
			client.call("promote_captain", {
				chat_id = sid,
				name = client.session_title(sid),
				mission = "Misi aktif di chat ini",
				execution_mode = "follow_harness",
			}, function()
				selected_cid:set(sid)
				zeron.toast(zeron.s("toast.promoted"))
			end)
		end

		local function launch_mission()
			local task_txt = trim(launch_task:get())
			if task_txt == "" then
				zeron.toast("Isi tujuan misi terlebih dahulu.")
				return
			end
			if launching:get() then return end
			launching:set(true)
			local ph, pm = client.parse_picker_value(launch_pick:peek())
			local sh, sm = client.parse_picker_value(launch_rev_pick:peek())
			client.call("launch_workflow", {
				kind = launch_mode:get(),
				execution_mode = launch_guard:get(),
				task = task_txt,
				subtasks = trim(launch_subtasks:get()),
				primary_harness = ph,
				primary_model = pm,
				primary_effort = trim(launch_effort:peek() or ""),
				secondary_harness = sh,
				secondary_model = sm,
				secondary_effort = trim(launch_rev_effort:peek() or ""),
			}, function(res: any)
				launching:set(false)
				launch_task:set("")
				launch_subtasks:set("")
				show_launch:set(false)
				if type(res) == "table" and type(res.captain_id) == "string" and res.captain_id ~= "" then
					selected_cid:set(res.captain_id)
					if res.awaiting_clarification == true then
						pcall(zeron.open, { session = res.captain_id })
						zeron.toast("Captain aktif — klarifikasi misi dulu sebelum menjalankan worker.")
						return
					end
				end
				zeron.toast(zeron.s("toast.workflow_launched"))
			end, function()
				launching:set(false)
			end)
		end

		local function spawn_worker(captain_id: string)
			local prompt = trim(sp_prompt:get())
			if prompt == "" then
				zeron.toast("Isi instruksi worker terlebih dahulu.")
				return
			end
			local wh, wm = client.parse_picker_value(sp_pick:peek())
			client.call("spawn_worker", {
				captain_id = captain_id,
				role = sp_role:get(),
				task = trim(sp_task:get()),
				prompt = prompt,
				harness = wh,
				model = wm,
				effort = trim(sp_effort:peek() or ""),
			}, function()
				sp_prompt:set("")
				sp_task:set("")
				show_spawn:set(false)
				zeron.toast(zeron.s("toast.worker_spawned"))
			end)
		end

		local function build_mission_form(is_empty_view: boolean): Node
			local is_build_review = launch_mode:get() == "build_review"
			local editing_rev = is_build_review and launch_stage_tab:get() == "reviewer"
			return ui.column {
				w_full = true,
				gap = "$space.2",
				SectionTitle {
					if is_empty_view then "MULAI MISI BARU" else "BUAT MISI CAPTAIN BARU",
					trail = if not is_empty_view then
						Button {
							tone = "ghost",
							size = "xs",
							on_click = function() show_launch:set(false) end,
							"Tutup",
						}
					else nil,
				},
				group_card({
					field("Jenis Alur", Select { value = launch_mode, options = WORKFLOW_MODES, size = "sm", w_full = true }),
					field("Keamanan & Klarifikasi Misi", Select { value = launch_guard, options = GUARD_MODES, size = "sm", w_full = true }),
					field("Tujuan Misi", TextArea {
						value = launch_task,
						placeholder = "Jelaskan apa yang ingin dikerjakan oleh tim AI…",
						rows = 3,
						max_rows = 6,
						size = "sm",
						w_full = true,
					}),
					if not is_build_review then
						field("Daftar Subtugas (opsional, 1 baris = 1 worker, maks 8)", TextArea {
							value = launch_subtasks,
							placeholder = "Contoh:\n1. Periksa tampilan tombol\n2. Cek efisiensi kode",
							rows = 3,
							max_rows = 6,
							size = "sm",
							w_full = true,
						})
					else nil,
					if is_build_review then
						ui.row {
							w_full = true,
							gap = "$space.1",
							items = "center",
							Button {
								tone = if not editing_rev then "secondary" else "ghost",
								size = "xs",
								on_click = function() launch_stage_tab:set("builder") end,
								"1 · Builder",
							},
							Button {
								tone = if editing_rev then "secondary" else "ghost",
								size = "xs",
								on_click = function() launch_stage_tab:set("reviewer") end,
								"2 · Reviewer",
							},
						}
					else nil,
					if editing_rev then
						InlineModelCard { title = "Model Reviewer", pick = launch_rev_pick, effort = launch_rev_effort }
					else
						InlineModelCard {
							title = if is_build_review then "Model Builder" else "Model & Penalaran",
							pick = launch_pick,
							effort = launch_effort,
						},
					ui.row {
						w_full = true,
						justify = "end",
						gap = "$space.2",
						pt = "$space.1",
						if not is_empty_view then
							Button {
								tone = "ghost",
								size = "sm",
								on_click = function() show_launch:set(false) end,
								"Batal",
							}
						else nil,
						Button {
							tone = "primary",
							size = "sm",
							on_click = launch_mission,
							if launching:get() then "Memulai…" else "Mulai Misi",
						},
					},
				}),
			}
		end

		return ui.scroll {
			w_full = true,
			h_full = true,
			fade = { 12, 12 },
			fade_overflow = true,
			ui.column {
				w_full = true,
				p = "$space.3",
				gap = "$space.4",
				ui.presence(function(): string
					local s = client.state:get()
					local rev = if type(s) == "table" then (tonumber(s.rev) or 0) else 0
					local active_cid = resolve_captain_id()
					local cap = if active_cid ~= "" then client.captain_of(active_cid) else nil
					local att_count = if cap then #client.collect_attention_items(active_cid, active_cid) else 0
					local cur_sid = client.active_session_id()
					return table.concat({
						"v6",
						tostring(rev),
						active_cid,
						tostring(cap and cap.status or "none"),
						tostring(show_launch:get()),
						launch_mode:get(),
						launch_guard:get(),
						launch_stage_tab:get(),
						tostring(launching:get()),
						tostring(show_spawn:get()),
						tostring(rules_expanded:get()),
						tostring(digest_expanded:get()),
						steer_target:get(),
						tostring(confirm_remove:get()),
						confirm_detach:get(),
						tostring(att_count),
						cur_sid,
					}, "|")
				end, function(_key: string): Node
					local captains = client.captains_list()
					local active_cid = resolve_captain_id()
					local cap = if active_cid ~= "" then client.captain_of(active_cid) else nil
					local s = client.state:get()
					local token_saver_on = not (type(s) == "table" and type(s.prefs) == "table" and s.prefs.token_saver == false)
					local clarity_guard_on = not (type(s) == "table" and type(s.prefs) == "table" and s.prefs.clarity_guard == false)

					-- Kondisi kosong: bersih, tenang, dan konsisten dengan gaya panel kanan Zeron.
					if not cap then
						local cur_sid = client.active_session_id()
						return ui.column {
							w_full = true,
							gap = "$space.4",
							ui.column {
								w_full = true,
								gap = "$space.2",
								SectionTitle { "CAPTAIN DECK" },
								group_card({
									ui.text {
										"Belum ada misi Captain aktif.",
										w_full = true,
										wrap = true,
										text_size = "$font.size.md",
										weight = "$font.weight.semibold",
										color = "$text.primary",
									},
									ui.text {
										"Satu Captain mengatur worker AI secara paralel, menanyakan klarifikasi bila misi belum jelas, lalu merangkum hasilnya di sini.",
										w_full = true,
										wrap = true,
										text_size = "$font.size.sm",
										color = "$text.secondary",
									},
									ui.row {
										w_full = true,
										flex_wrap = true,
										items = "center",
										gap = "$space.2",
										pt = "$space.1",
										if cur_sid ~= "" then
											Button {
												tone = "secondary",
												size = "sm",
												tooltip = "Jadikan chat yang sedang terbuka sebagai Captain",
												on_click = promote_current_chat,
												"Jadikan chat ini Captain",
											}
										else nil,
										Badge.Badge {
											if token_saver_on then "Hemat token" else "Token normal",
											tone = "neutral",
											size = "sm",
										},
										Badge.Badge {
											if clarity_guard_on then "Guard kejelasan" else "Guard nonaktif",
											tone = "neutral",
											size = "sm",
										},
									},
								}),
							},
							build_mission_form(true),
						}
					end

					local crew = client.crew_of(active_cid)
					local sum = client.crew_summary(active_cid)
					local attention = client.collect_attention_items(active_cid, active_cid)
					local mission_txt = trim(cap.mission or "")
					local rules_txt = trim(cap.rules or "")
					local rules_long = #rules_txt > 110
					local digest = trim(cap.digest or "")
					local digest_long = #digest > 180
					local digest_short = if digest_long then (string.sub(digest, 1, 179) .. "…") else digest
					local cap_hm = client.format_harness_model(cap.harness, cap.model)
					local cap_ico = provider_icon(cap.harness, 14)
					local cap_guard_label = if cap.execution_mode == "autonomous"
						then "Otonom"
						elseif clarity_guard_on then "Guard kejelasan"
						else "Guard nonaktif"

					local out: { any } = {}

					-- Pemilih Captain hanya tampil bila ada lebih dari 1 Captain.
					if #captains > 1 then
						local nav_row: { any } = { w_full = true, gap = "$space.1", flex_wrap = true, items = "center" }
						for _, c in captains do
							local is_sel = c.chat_id == active_cid
							local st_lbl = client.status_label(c.status)
							table.insert(nav_row, Button {
								tone = if is_sel then "secondary" else "ghost",
								size = "xs",
								tooltip = `Pantau Captain "{c.name or "Misi"}" ({st_lbl})`,
								on_click = function()
									selected_cid:set(c.chat_id)
									confirm_remove:set(false)
									confirm_detach:set("")
									steer_target:set("")
								end,
								`{c.name or "Captain"} · {st_lbl}`,
							})
						end
						table.insert(out, ui.row(nav_row))
					end

					-- 1. Header Captain
					table.insert(out, group_card({
						ui.row {
							w_full = true, gap = "$space.2", items = "center",
							Status.StatusIcon { kind = client.status_kind(cap.status) :: any, size = 15 },
							ui.text { cap.name or "Captain", grow = 1, min_w = 0, truncate = true, text_size = "$font.size.md", weight = "$font.weight.semibold", color = "$text.primary" },
							Badge.Badge { client.status_label(cap.status), tone = client.status_tone(cap.status) :: any, size = "sm" },
							Badge.Badge { `{sum.total} worker`, tone = "neutral", size = "sm" },
						},
						ui.row {
							w_full = true, gap = "$space.1", items = "center", flex_wrap = true,
							cap_ico,
							ui.text {
								(function(): string
									local parts = {}
									if cap_hm ~= "" then table.insert(parts, cap_hm) end
									table.insert(parts, if token_saver_on then "Hemat token" else "Token normal")
									table.insert(parts, cap_guard_label)
									return table.concat(parts, " · ")
								end)(),
								grow = 1,
								min_w = 0,
								wrap = true,
								text_size = "$font.size.xs",
								color = "$text.tertiary",
							},
						},
						rule(),
						ui.row {
							w_full = true, gap = "$space.1", items = "center", flex_wrap = true,
							Button {
								tone = "secondary",
								size = "xs",
								tooltip = "Buka percakapan Captain ini",
								on_click = function() pcall(zeron.open, { session = active_cid }) end,
								"Buka chat",
							},
							Button {
								tone = if show_launch:get() then "secondary" else "ghost",
								size = "xs",
								tooltip = "Mulai misi Captain baru",
								on_click = function()
									local next_v = not show_launch:get()
									show_launch:set(next_v)
									if next_v then client.ensure_all_models(false) end
								end,
								if show_launch:get() then "Tutup form" else "+ Misi Baru",
							},
							ui.div { grow = 1, min_w = 0 },
							Button {
								tone = "ghost",
								size = "xs",
								tooltip = "Hapus dari daftar pantauan (chat asli tetap aman)",
								on_click = function() confirm_remove:set(not confirm_remove:get()) end,
								"Hapus",
							},
						},
						if confirm_remove:get() then
							ui.column {
								w_full = true,
								gap = "$space.2",
								pt = "$space.1",
								rule(),
								ui.text {
									"Hapus Captain ini dari pantauan? Chat asli tetap aman di sidebar.",
									w_full = true,
									wrap = true,
									text_size = "$font.size.xs",
									color = "$text.secondary",
								},
								ui.row {
									w_full = true,
									justify = "end",
									gap = "$space.2",
									Button {
										tone = "ghost",
										size = "xs",
										on_click = function() confirm_remove:set(false) end,
										"Batal",
									},
									Button {
										tone = "danger",
										size = "xs",
										on_click = function()
											confirm_remove:set(false)
											client.call("remove_captain", { chat_id = active_cid }, function()
												selected_cid:set("")
												zeron.toast("Captain dihapus dari pantauan (chat tetap aman).")
											end)
										end,
										"Ya, hapus",
									},
								},
							}
						else nil,
					}))

					-- Form Misi Baru (bila dibuka)
					if show_launch:get() then
						table.insert(out, build_mission_form(false))
					end

					-- 2. Misi, Aturan Bersama & Ringkasan Hasil
					if mission_txt ~= "" or rules_txt ~= "" or digest ~= "" then
						local info_children: { any } = {}
						if mission_txt ~= "" then
							table.insert(info_children, ui.column {
								w_full = true, gap = "$space.1",
								ui.text { "Misi", text_size = "$font.size.xs", weight = "$font.weight.medium", color = "$text.tertiary" },
								ui.text { mission_txt, w_full = true, wrap = true, text_size = "$font.size.sm", color = "$text.primary" },
							})
						end
						if rules_txt ~= "" then
							if #info_children > 0 then table.insert(info_children, rule()) end
							table.insert(info_children, ui.column {
								w_full = true, gap = "$space.1",
								ui.row {
									w_full = true, items = "center", gap = "$space.2",
									ui.text { "Aturan Bersama", grow = 1, text_size = "$font.size.xs", weight = "$font.weight.medium", color = "$text.tertiary" },
									if rules_long then
										Button {
											tone = "ghost",
											size = "xs",
											on_click = function() rules_expanded:set(not rules_expanded:get()) end,
											if rules_expanded:get() then "Ringkas" else "Lihat",
										}
									else nil,
								},
								ui.text {
									if (not rules_long) or rules_expanded:get() then rules_txt else (string.sub(rules_txt, 1, 109) .. "…"),
									w_full = true,
									wrap = true,
									text_size = "$font.size.xs",
									color = "$text.secondary",
								},
							})
						end
						if digest ~= "" then
							if #info_children > 0 then table.insert(info_children, rule()) end
							table.insert(info_children, ui.column {
								w_full = true, gap = "$space.1",
								ui.row {
									w_full = true, items = "center", gap = "$space.2",
									ui.text { "Ringkasan Hasil", grow = 1, text_size = "$font.size.xs", weight = "$font.weight.medium", color = "$text.tertiary" },
									if digest_long then
										Button {
											tone = "ghost",
											size = "xs",
											on_click = function() digest_expanded:set(not digest_expanded:get()) end,
											if digest_expanded:get() then "Ringkas" else "Baca semua",
										}
									else nil,
								},
								ui.text {
									if digest_expanded:get() then digest else digest_short,
									w_full = true,
									wrap = true,
									text_size = "$font.size.sm",
									color = "$text.secondary",
								},
							})
						end
						table.insert(out, ui.column {
							w_full = true,
							gap = "$space.2",
							SectionTitle { "RINGKASAN MISI" },
							group_card(info_children),
						})
					end

					-- 3. Status Perhatian
					if #attention == 0 then
						table.insert(out, ui.row {
							w_full = true,
							items = "center",
							gap = "$space.2",
							px = "$space.3",
							py = "$space.2",
							rounded = "$radius.xl",
							bg = "$zeron.secondary.bg",
							border = 1,
							border_color = "$border.subtle",
							Status.StatusIcon { kind = "done", size = 14 },
							ui.text {
								"Semua berjalan lancar · Tidak ada kendala",
								grow = 1,
								min_w = 0,
								wrap = true,
								text_size = "$font.size.xs",
								color = "$text.secondary",
							},
						})
					else
						local att_children: { any } = {
							ui.text {
								"Captain menangani izin aman secara otomatis, dan menanyakan hal berisiko ke kamu. Klik Buka chat untuk melihat detail.",
								w_full = true,
								wrap = true,
								text_size = "$font.size.xs",
								color = "$text.tertiary",
							},
						}
						for i, item in attention do
							if i > 8 then break end
							local target_chat = if type(item.chat_id) == "string" and item.chat_id ~= "" then item.chat_id else active_cid
							table.insert(att_children, rule())
							table.insert(att_children, ui.row {
								w_full = true, gap = "$space.2", items = "center",
								Status.StatusIcon { kind = "input", size = 12 },
								ui.column {
									grow = 1, min_w = 0, gap = 2,
									ui.text { item.title or "Perlu perhatian", w_full = true, wrap = true, text_size = "$font.size.sm", color = "$text.primary" },
									if trim(item.detail or "") ~= "" then
										ui.text { item.detail, w_full = true, wrap = true, text_size = "$font.size.xs", color = "$text.tertiary" }
									else nil,
								},
								Button {
									tone = "secondary",
									size = "xs",
									on_click = function() pcall(zeron.open, { session = target_chat }) end,
									"Buka chat",
								},
							})
						end
						table.insert(out, ui.column {
							w_full = true,
							gap = "$space.2",
							SectionTitle { `PERLU PERHATIAN ({#attention})` },
							group_card(att_children, "$warning"),
						})
					end

					-- 4. Daftar Worker + Tambah Worker
					local worker_section: { any } = {
						w_full = true,
						gap = "$space.2",
						SectionTitle {
							`DAFTAR WORKER ({sum.total})`,
							trail = Button {
								tone = if show_spawn:get() then "ghost" else "secondary",
								size = "xs",
								tooltip = if show_spawn:get() then "Tutup form tambah worker" else "Tambahkan worker baru",
								on_click = function()
									local next_v = not show_spawn:get()
									show_spawn:set(next_v)
									if next_v then client.ensure_all_models(false) end
								end,
								if show_spawn:get() then "Batal" else "+ Tambah Worker",
							},
						},
					}

					if show_spawn:get() then
						table.insert(worker_section, group_card({
							field("Peran Worker", Select { value = sp_role, options = ROLES, size = "sm", w_full = true }),
							InlineModelCard { title = "Model & Penalaran", pick = sp_pick, effort = sp_effort },
							field("Ringkasan Tugas", TextField { value = sp_task, placeholder = "Contoh: Audit tombol UI", size = "sm", w_full = true }),
							field("Instruksi Worker", TextArea { value = sp_prompt, placeholder = "Tulis instruksi lengkap untuk worker…", rows = 3, max_rows = 6, size = "sm", w_full = true }),
							ui.row {
								w_full = true,
								justify = "end",
								gap = "$space.2",
								pt = "$space.1",
								Button {
									tone = "ghost",
									size = "sm",
									on_click = function() show_spawn:set(false) end,
									"Batal",
								},
								Button {
									tone = "primary",
									size = "sm",
									on_click = function() spawn_worker(active_cid) end,
									"Jalankan Worker",
								},
							},
						}))
					end

					if #crew == 0 then
						table.insert(worker_section, group_card({
							ui.text {
								"Belum ada worker di misi ini. Klik + Tambah Worker di atas untuk mulai.",
								w_full = true,
								wrap = true,
								text_size = "$font.size.sm",
								color = "$text.tertiary",
							},
						}))
					end

					for _, w in crew do
						local is_steering = steer_target:get() == w.chat_id
						local is_confirming_detach = confirm_detach:get() == w.chat_id
						local is_active = w.status == "running" or w.status == "awaiting_input"
						local w_hm = client.format_harness_model(w.harness, w.model)
						local w_ico = provider_icon(w.harness, 14)
						local w_task = trim(w.task or "")
						local w_reply = trim(w.last_reply or "")

						local worker_children: { any } = {
							ui.row {
								w_full = true, gap = "$space.2", items = "center",
								Status.StatusIcon { kind = client.status_kind(w.status) :: any, size = 14 },
								ui.text { w.role or "worker", grow = 1, min_w = 0, truncate = true, text_size = "$font.size.sm", weight = "$font.weight.semibold", color = "$text.primary" },
								Badge.Badge { client.status_label(w.status), tone = client.status_tone(w.status) :: any, size = "sm" },
							},
						}
						if w_hm ~= "" or w_ico then
							table.insert(worker_children, ui.row {
								w_full = true, gap = "$space.1", items = "center",
								w_ico,
								ui.text {
									if w_hm ~= "" then w_hm else tostring(w.harness or ""),
									grow = 1,
									min_w = 0,
									truncate = true,
									text_size = "$font.size.xs",
									color = "$text.tertiary",
								},
							})
						end
						if w_task ~= "" then
							table.insert(worker_children, ui.text {
								w_task,
								w_full = true,
								wrap = true,
								text_size = "$font.size.sm",
								color = "$text.secondary",
							})
						end
						if w_reply ~= "" then
							table.insert(worker_children, ui.text {
								`{zeron.s("inspector.latest_reply")}: {w_reply}`,
								w_full = true,
								wrap = true,
								text_size = "$font.size.xs",
								color = "$text.tertiary",
							})
						end

						table.insert(worker_children, rule())

						local actions: { any } = {
							w_full = true,
							gap = "$space.1",
							flex_wrap = true,
							items = "center",
							Button {
								tone = "secondary",
								size = "xs",
								tooltip = "Buka percakapan worker ini",
								on_click = function() pcall(zeron.open, { session = w.chat_id }) end,
								"Buka chat",
							},
							Button {
								tone = if is_steering then "secondary" else "ghost",
								size = "xs",
								tooltip = "Kirim petunjuk langsung ke worker ini",
								on_click = function() steer_target:set(if is_steering then "" else w.chat_id) end,
								if is_steering then "Tutup arahan" else "Arahkan",
							},
							Button {
								tone = "ghost",
								size = "xs",
								tooltip = "Jalankan ulang tugas worker ini",
								on_click = function()
									client.call("retry_worker", { chat_id = w.chat_id }, function()
										zeron.toast(zeron.s("toast.worker_retried"))
									end)
								end,
								"Ulangi",
							},
						}
						if is_active then
							table.insert(actions, Button {
								tone = "danger",
								size = "xs",
								tooltip = "Hentikan kerja worker ini sekarang",
								on_click = function()
									client.call("stop_worker", { chat_id = w.chat_id }, function()
										zeron.toast(zeron.s("toast.worker_stopped"))
									end)
								end,
								"Hentikan",
							})
						end
						table.insert(actions, ui.div { grow = 1, min_w = 0 })
						table.insert(actions, Button {
							tone = "ghost",
							size = "xs",
							tooltip = "Lepas worker dari pantauan Captain (chat tetap aman)",
							on_click = function() confirm_detach:set(if is_confirming_detach then "" else w.chat_id) end,
							"Lepas",
						})
						table.insert(worker_children, ui.row(actions))

						if is_confirming_detach then
							table.insert(worker_children, ui.column {
								w_full = true,
								gap = "$space.2",
								pt = "$space.1",
								rule(),
								ui.text {
									"Lepas worker dari pantauan? Chat asli tetap aman.",
									w_full = true,
									wrap = true,
									text_size = "$font.size.xs",
									color = "$text.secondary",
								},
								ui.row {
									w_full = true,
									justify = "end",
									gap = "$space.2",
									Button {
										tone = "ghost",
										size = "xs",
										on_click = function() confirm_detach:set("") end,
										"Batal",
									},
									Button {
										tone = "danger",
										size = "xs",
										on_click = function()
											confirm_detach:set("")
											client.call("detach_worker", { chat_id = w.chat_id }, function()
												zeron.toast(zeron.s("toast.worker_detached"))
											end)
										end,
										"Ya, lepas",
									},
								},
							})
						end

						if is_steering then
							table.insert(worker_children, ui.column {
								w_full = true,
								gap = "$space.2",
								pt = "$space.1",
								rule(),
								TextField { value = steer_text, placeholder = zeron.s("inspector.steer_placeholder"), size = "sm", w_full = true },
								ui.row {
									w_full = true,
									justify = "end",
									gap = "$space.2",
									Button {
										tone = "ghost",
										size = "xs",
										on_click = function() steer_target:set("") end,
										"Batal",
									},
									Button {
										tone = "primary",
										size = "xs",
										on_click = function()
											local txt = trim(steer_text:get())
											if txt == "" then
												zeron.toast("Tulis arahan terlebih dahulu.")
												return
											end
											client.call("message_chat", { chat = w.chat_id, text = txt, mode = "steer" }, function()
												steer_text:set("")
												steer_target:set("")
												zeron.toast(zeron.s("toast.message_sent"))
											end)
										end,
										"Kirim arahan",
									},
								},
							})
						end

						table.insert(worker_section, group_card(worker_children))
					end

					table.insert(out, ui.column(worker_section))

					local body: any = { w_full = true, gap = "$space.4" }
					for i, node in out do
						body[i] = node
					end
					return ui.column(body)
				end),
			},
		}
	end)
end
