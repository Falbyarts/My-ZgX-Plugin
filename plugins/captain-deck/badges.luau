--!strict
-- Captain Deck v2 — sidebar badges, slash row, and the monitoring composer strip.

local Badge = require("@ds/badge")
local Button = require("@ds/button")
local Icon = require("@ds/icon")
local Status = require("@ds/status")

return function(zeron: any, client: any): any
	local M = {}
	local show_sidebar = zeron.setting("show_sidebar_badges")

	local function trim(s: any): string
		if type(s) ~= "string" then return "" end
		return (string.gsub(s, "^%s*(.-)%s*$", "%1"))
	end

	local function collapse_line(s: any): string
		return trim((string.gsub(tostring(s or ""), "%s+", " ")))
	end

	local function draft_text(): string
		local ok, d = pcall(zeron.draft)
		if ok and type(d) == "table" and type(d.text) == "string" then return d.text end
		return ""
	end

	local function matches_slash(txt: string): boolean
		if txt == "" then return false end
		local q = string.match(txt, "^/([%w_%-]*)$") or string.match(txt, "%s/([%w_%-]*)$")
		if q ~= nil then
			if q == "" then return true end
			local lq = string.lower(q)
			return string.find("captain", lq, 1, true) ~= nil
				or string.find("captain-deck", lq, 1, true) ~= nil
				or string.find("deck", lq, 1, true) ~= nil
		end
		for _, cmd in { "captain", "captain%-deck", "deck" } do
			if string.match(txt, `^%s*/{cmd}%s+$`) or string.match(txt, `^(.-)%s+/{cmd}%s+$`) then
				return true
			end
		end
		return false
	end

	local function strip_trailing_slash(txt: string): string
		if string.match(txt, "^%s*/[%w_%-]*%s*$") then
			return ""
		end
		local before = string.match(txt, "^(.-)%s+/[%w_%-]*%s*$")
		if before ~= nil then
			return before
		end
		return txt
	end

	local function status_kind(s: any): string
		return client.status_kind(s) :: any
	end

	-- 1. Sidebar badge — after .session-title keeps native inline rename intact.
	M.SidebarBadge = ui.component(function(props: { session_id: string, panel: any? }): Node
		local sid = props.session_id
		local panel = props.panel
		local function key(): string
			if show_sidebar:get() == false or sid == "" then return "" end
			local s = client.state:get()
			if type(s) ~= "table" then return "" end
			local cap = if type(s.captains) == "table" then s.captains[sid] else nil
			if cap then
				local sum = client.crew_summary(sid)
				return `cap:{tostring(cap.status)}:{sum.total}:{sum.attention}`
			end
			local w = if type(s.workers) == "table" then s.workers[sid] else nil
			if w then return `w:{tostring(w.role)}:{tostring(w.status)}` end
			return ""
		end
		return ui.presence(key, function(_k: string): Node
			if show_sidebar:get() == false then return ui.div { w = 0, h = 0, hidden = true } end
			local cap = client.captain_of(sid)
			if cap then
				local sum = client.crew_summary(sid)
				local is_done = client.status_kind(cap.status) == "done"
				local label = if sum.total > 0 then `Captain · {sum.total}` else "Captain"
				local tip = `Captain · {cap.name or "Misi"} ({client.status_label(cap.status)})\n{sum.completed}/{sum.total} worker selesai · Klik untuk buka Crew Inspector`
				return ui.row {
					class = "captain-deck-sidebar-badge",
					shrink = 0,
					cursor = "pointer",
					tooltip = tip,
					on_click = function()
						client.focus_chat:set(sid)
						pcall(zeron.open, { session = sid })
						client.open_inspector(panel, sid)
					end,
					Badge.Badge {
						label,
						tone = if is_done then "neutral" else "accent",
						size = "sm",
						dot = sum.running > 0 or sum.attention > 0,
						tabular = true,
					},
				}
			end
			local w = client.worker_of(sid)
			if w then
				local role = trim(w.role) ~= "" and trim(w.role) or "worker"
				local parent = if type(w.captain_id) == "string" then client.captain_of(w.captain_id) else nil
				local tip = `{role} · {collapse_line(w.task)}\nCaptain: {parent and parent.name or "Captain"}`
				return ui.row {
					class = "captain-deck-sidebar-badge",
					shrink = 0,
					cursor = "pointer",
					tooltip = tip,
					on_click = function()
						local target = if type(w.captain_id) == "string" and w.captain_id ~= "" then w.captain_id else sid
						client.focus_chat:set(target)
						pcall(zeron.open, { session = sid })
						client.open_inspector(panel, target)
					end,
					Badge.Badge { `↳ {role}`, tone = "neutral", size = "sm", tabular = true },
				}
			end
			return ui.div { w = 0, h = 0, hidden = true }
		end)
	end)

	-- 2. Hover card row.
	M.CardRow = ui.component(function(props: { session_id: string }): Node
		local sid = props.session_id
		return ui.presence(function(): string
			local cap = client.captain_of(sid)
			if cap then return `c:{tostring(cap.status)}` end
			local w = client.worker_of(sid)
			if w then return `w:{tostring(w.status)}` end
			return ""
		end, function(k: string): Node
			if k == "" then return ui.div { w = 0, h = 0, hidden = true } end
			local cap = client.captain_of(sid)
			if cap then
				local sum = client.crew_summary(sid)
				return ui.row {
					class = "captain-deck-card-row",
					gap = "$space.2",
					items = "center",
					Status.StatusIcon { kind = status_kind(cap.status), size = 14 },
					ui.text { `Captain · {sum.total} crew · {sum.attention} perlu perhatian`, text_size = "$font.size.xs", color = "$text.secondary" },
				}
			end
			local w = client.worker_of(sid)
			return ui.row {
				class = "captain-deck-card-row",
				gap = "$space.2",
				items = "center",
				Status.StatusIcon { kind = status_kind(w.status), size = 14 },
				ui.text { `{w.role or "worker"} · {collapse_line(w.task)}`, text_size = "$font.size.xs", color = "$text.secondary", truncate = true },
			}
		end)
	end)

	-- 3. Slash command row — opens Crew Inspector.
	M.SlashCommandRow = ui.component(function(props: { empty_fallback: boolean? }?): Node
		local empty_fallback = type(props) == "table" and props.empty_fallback == true
		return ui.show(function(): boolean return matches_slash(draft_text()) end, ui.button {
			class = "captain-deck-slash-row",
			role = "option",
			h = 32,
			w_full = true,
			shrink = 0,
			px = "$space.2",
			gap = "$space.2",
			items = "center",
			justify = "start",
			rounded = "$zeron.menu.row_radius",
			bg = if empty_fallback then "$hover" else "#00000000",
			hover = { bg = "$hover" },
			active = { bg = "$pressed" },
			focus = { outline = 0, border = 0 },
			focus_on_press = false,
			cursor = "pointer",
			on_click = function()
				local cleaned = strip_trailing_slash(draft_text())
				pcall(zeron.compose, cleaned, { replace = true })
				client.open_inspector_for_active(zeron.context("panel"))
			end,
			ui.row {
				w = 18, h = 18, shrink = 0, items = "center", justify = "center",
				Icon { name = "command", size = 16, color = "$accent" },
			},
			ui.text { "/captain", shrink = 0, text_size = "$font.size.md", color = "$text.primary" },
			ui.text {
				"Buka Crew Inspector · pantau atau mulai misi Captain",
				grow = 1, min_w = 0, truncate = true,
				text_size = "$font.size.sm", color = "$text.tertiary",
			},
			ui.text {
				if empty_fallback then "Klik / Ctrl+Shift+O" else "Ctrl+Shift+O",
				shrink = 0, font = "$font.mono", text_size = "$font.size.xs", color = "$text.tertiary",
			},
		})
	end)

	-- 4. Composer orchestrator strip — monitoring only (no human decision buttons).
	M.ComposerOrchestratorStrip = ui.component(function(props: { session_id: any, panel: any? }): Node
		local panel = props.panel
		local function get_sid(): string
			local raw = props.session_id
			if type(raw) == "function" then
				local ok, val = pcall(raw)
				return if ok and type(val) == "string" then val else ""
			end
			return if type(raw) == "string" then raw else ""
		end

		local function resolve_panel(): any
			if type(panel) == "table" and type(panel.open_tab) == "function" then return panel end
			local ok, p = pcall(zeron.context, "panel")
			return if ok then p else nil
		end

		local function key(): string
			local sid = get_sid()
			if sid == "" then return "" end
			local dismissed = tostring(client.is_strip_dismissed(sid))
			local cap = client.captain_of(sid)
			local w = client.worker_of(sid)
			if cap then
				local sum = client.crew_summary(sid)
				local att = client.collect_attention_items(sid, sid)
				return `c:{cap.chat_id}:{tostring(cap.status)}:{sum.total}:{sum.completed}:{sum.attention}:{#att}:{dismissed}`
			end
			if w then return `w:{w.chat_id}:{tostring(w.status)}:{tostring(w.captain_id)}:{dismissed}` end
			return ""
		end

		return ui.presence(key, function(k: string): Node
			if k == "" then return ui.div { w = 0, h = 0, hidden = true } end
			local sid = get_sid()
			if sid == "" then return ui.div { w = 0, h = 0, hidden = true } end
			if client.is_strip_dismissed(sid) then
				local cap = client.captain_of(sid)
				local w = client.worker_of(sid)
				local label = if cap then `Tampilkan strip · {cap.name or "Captain"}` elseif w then `Tampilkan strip · {w.role or "worker"}` else "Tampilkan strip Captain"
				return ui.row {
					w_full = true, justify = "end", pointer_events = "auto",
					Button {
						tone = "secondary",
						size = "xs",
						tooltip = "Tampilkan kembali bar status Captain Deck",
						on_click = function() client.show_strip(sid) end,
						label,
					},
				}
			end
			local cap = client.captain_of(sid)
			local w = if not cap then client.worker_of(sid) else nil
			local target_captain = if cap then sid elseif type(w) == "table" and type(w.captain_id) == "string" then w.captain_id else sid
			local sum = client.crew_summary(target_captain)
			local attention = client.collect_attention_items(target_captain, sid)
			local title: string
			local kind: string
			local status_txt: string
			if cap then
				title = `Captain · {cap.name or "Misi"}`
				kind = client.status_kind(cap.status)
				status_txt = client.status_label(cap.status)
			else
				title = `Worker · {w and w.role or "worker"}`
				kind = client.status_kind(w and w.status)
				status_txt = client.status_label(w and w.status)
			end
			return ui.column {
				class = "captain-deck-strip",
				w_full = true,
				gap = "$space.1",
				px = "$space.2",
				py = "$space.2",
				rounded = "$radius.lg",
				bg = "$popover.bg",
				border = 1,
				border_color = if #attention > 0 then "$warning" else "$border",
				shadow = "$zeron.composer.shadow",
				pointer_events = "auto",
				ui.row {
					w_full = true, gap = "$space.2", items = "center",
					Status.StatusIcon { kind = kind :: any, size = 14 },
					ui.text { title, shrink = 0, text_size = "$font.size.xs", weight = "$font.weight.semibold", color = "$text.primary" },
					Badge.Badge { status_txt, tone = client.status_tone(if cap then cap.status else (w and w.status)) :: any, size = "sm" },
					ui.text {
						(function(): string
							if not cap then return "Worker aktif di bawah pantauan Captain" end
							local hm = client.format_harness_model(cap.harness, cap.model)
							return if hm ~= "" then `{sum.completed}/{sum.total} worker selesai · {hm}` else `{sum.completed}/{sum.total} worker selesai`
						end)(),
						grow = 1, min_w = 0, truncate = true, text_size = "$font.size.xs", color = "$text.tertiary",
					},
					Button {
						tone = "secondary",
						size = "xs",
						tooltip = "Buka panel Crew Inspector untuk memantau misi & worker",
						on_click = function() client.open_inspector(resolve_panel(), target_captain) end,
						"Buka Inspector",
					},
					Button {
						tone = "ghost",
						size = "xs",
						tooltip = "Sembunyikan bar ini sementara (data & chat tidak dihapus)",
						on_click = function() client.dismiss_strip(sid) end,
						"Sembunyikan strip",
					},
				},
				ui.row {
					w_full = true, gap = "$space.1", items = "center",
					ui.text {
						if #attention > 0 then `{#attention} hal perlu perhatian · Captain menangani otomatis (klik Buka Inspector untuk detail)` else "Tidak ada kendala · Captain memantau seluruh worker",
						grow = 1, min_w = 0, truncate = true,
						text_size = "$font.size.xs",
						color = if #attention > 0 then "$warning" else "$text.tertiary",
					},
				},
			}
		end)
	end)

	return M
end
