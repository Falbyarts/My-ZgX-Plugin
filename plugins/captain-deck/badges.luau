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
		for _, cmd in { "captain", "captain%-deck", "deck" } do
			if string.match(txt, `^%s*/{cmd}%s+$`) or string.match(txt, `^(.-)%s+/{cmd}%s+$`) then
				return true
			end
		end
		return false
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
				local label = if sum.total > 0 then `Captain · {sum.total}` else "Captain"
				return ui.row {
					class = "captain-deck-sidebar-badge",
					shrink = 0,
					cursor = "pointer",
					tooltip = "Buka Crew Inspector untuk Captain ini",
					on_click = function()
						client.focus_chat:set(sid)
						pcall(zeron.open, { session = sid })
						client.open_inspector(panel, sid)
					end,
					Badge.Badge {
						label,
						tone = "accent",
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
				pcall(zeron.compose, "", { replace = true })
				client.open_inspector_for_active(zeron.context("panel"))
			end,
			ui.row {
				w = 18, h = 18, shrink = 0, items = "center", justify = "center",
				Icon { name = "command", size = 16, color = "$accent" },
			},
			ui.text { "/captain", shrink = 0, text_size = "$font.size.md", color = "$text.primary" },
			ui.text {
				"Buka Crew Inspector · pantau Captain & Crew",
				grow = 1, min_w = 0, truncate = true,
				text_size = "$font.size.sm", color = "$text.tertiary",
			},
			ui.text {
				if empty_fallback then "Space / Ctrl+Shift+O" else "Ctrl+Shift+O",
				shrink = 0, font = "$font.mono", text_size = "$font.size.xs", color = "$text.tertiary",
			},
		})
	end)

	-- 4. Composer orchestrator strip — monitoring only (no human decision buttons).
	M.ComposerOrchestratorStrip = ui.component(function(props: { session_id: string, panel: any? }): Node
		local sid = props.session_id
		local panel = props.panel
		local function resolve_panel(): any
			if type(panel) == "table" and type(panel.open_tab) == "function" then return panel end
			local ok, p = pcall(zeron.context, "panel")
			return if ok then p else nil
		end

		local function key(): string
			local cap = client.captain_of(sid)
			local w = client.worker_of(sid)
			if cap then
				local sum = client.crew_summary(sid)
				local att = client.collect_attention_items(sid, sid)
				return `c:{cap.chat_id}:{tostring(cap.status)}:{sum.total}:{sum.attention}:{#att}`
			end
			if w then return `w:{w.chat_id}:{tostring(w.status)}:{tostring(w.captain_id)}` end
			return ""
		end

		return ui.presence(key, function(k: string): Node
			if k == "" then return ui.div { w = 0, h = 0, hidden = true } end
			if client.is_strip_dismissed(sid) then
				local cap = client.captain_of(sid)
				local w = client.worker_of(sid)
				local label = if cap then `Captain · {cap.name or ""}` elseif w then `Crew · {w.role or "worker"}` else "Captain"
				return ui.row {
					w_full = true, justify = "end", pointer_events = "auto",
					Button { tone = "ghost", size = "xs", on_click = function() client.show_strip(sid) end, `↑ {label}` },
				}
			end
			local cap = client.captain_of(sid)
			local target_captain = if cap then sid elseif type(client.worker_of(sid)) == "table" then client.worker_of(sid).captain_id else sid
			local sum = client.crew_summary(target_captain)
			local attention = client.collect_attention_items(target_captain, sid)
			local title: string
			local kind: string
			if cap then
				title = `Captain · {cap.name or "Misi"}`
				kind = client.status_kind(cap.status)
			else
				local w = client.worker_of(sid)
				title = `Crew · {w and w.role or "worker"}`
				kind = client.status_kind(w and w.status)
			end
			return ui.column {
				class = "captain-deck-strip",
				w_full = true,
				gap = "$space.1",
				px = "$space.2",
				py = "$space.1",
				pointer_events = "auto",
				ui.row {
					w_full = true, gap = "$space.2", items = "center",
					Status.StatusIcon { kind = kind :: any, size = 14 },
					ui.text { title, shrink = 0, text_size = "$font.size.xs", weight = "$font.weight.semibold", color = "$text.primary" },
					ui.text {
						if cap then `{sum.completed}/{sum.total} crew · {client.format_harness_model(cap.harness, cap.model)}` else "Worker aktif di bawah Captain",
						grow = 1, min_w = 0, truncate = true, text_size = "$font.size.xs", color = "$text.tertiary",
					},
					Button { tone = "ghost", size = "xs", on_click = function() client.open_inspector(resolve_panel(), target_captain) end, "Inspector" },
					Button { tone = "ghost", size = "xs", on_click = function() client.dismiss_strip(sid) end, "Hide" },
				},
				ui.row {
					w_full = true, gap = "$space.1", items = "center",
					ui.text {
						if #attention > 0 then `{#attention} hal perlu perhatian Captain` else "Tidak ada blocker · Captain memantau crew",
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
