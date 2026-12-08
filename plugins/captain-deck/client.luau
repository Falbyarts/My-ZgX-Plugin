--!strict
-- Captain Deck v2 — window-side client bridge and shared selectors.

local zeron = require("./zeron")("captain-deck")

return function(_zeron: any): any
local M = {}

M.state = ui.state("captain-deck.state.v2", {
	rev = 1,
	captains = {},
	workers = {},
	events = {},
} :: any)

M.loading = ui.state("captain-deck.loading.v2", true)
M.service_err = ui.state("captain-deck.service_err.v2", nil :: any)
M.focus_chat = ui.state("captain-deck.focus.v2", "")

local HARNESSES = {
	{ id = "opencode", label = "OpenCode" },
	{ id = "claude-code", label = "Claude Code" },
	{ id = "pi", label = "Pi" },
	{ id = "antigravity", label = "Antigravity" },
}
M.harnesses = ui.state("captain-deck.harnesses.v2", HARNESSES :: any)

M.strip_height = ui.state("captain-deck.strip_height.v2", 0)
M.strip_dismissed = ui.state("captain-deck.strip_dismissed.v2", {} :: any)

local svc = zeron.service()

local function trim(s: any): string
	if type(s) ~= "string" then return "" end
	return (string.gsub(s, "^%s*(.-)%s*$", "%1"))
end

local function non_empty(s: any): string?
	local t = trim(s)
	return if t ~= "" then t else nil
end

local function collapse(s: any, n: number?): string
	local t = trim((string.gsub(tostring(s or ""), "%s+", " ")))
	local lim = n or 160
	if #t <= lim then return t end
	return string.sub(t, 1, lim - 1) .. "…"
end

function M.set_strip_height(h: number)
	M.strip_height:set(math.max(0, math.floor(h)))
end

function M.is_strip_dismissed(sid: string): boolean
	if sid == "" then return false end
	local map = M.strip_dismissed:get()
	return type(map) == "table" and map[sid] == true
end

function M.dismiss_strip(sid: string)
	if sid == "" then return end
	local map = M.strip_dismissed:get()
	if type(map) ~= "table" then map = {} end
	map[sid] = true
	M.strip_dismissed:set(map)
end

function M.show_strip(sid: string)
	if sid == "" then return end
	local map = M.strip_dismissed:get()
	if type(map) ~= "table" then map = {} end
	map[sid] = nil
	M.strip_dismissed:set(map)
end

local function default_target(): { device: string?, fallback_project: string? }
	local device: string? = nil
	local project: string? = nil
	pcall(function()
		local s = zeron.context("session")
		if type(s) == "table" then
			device = non_empty(s.device)
			project = non_empty(s.project)
		end
	end)
	if not device or not project then
		pcall(function()
			local sessions = zeron.sessions()
			if type(sessions) == "table" then
				local best = -1
				for _, s in sessions do
					if type(s) == "table" then
						local up = tonumber(s.updated or s.updated_at) or 0
						if (non_empty(s.device) or non_empty(s.project)) and up > best then
							best = up
							device = non_empty(s.device) or device
							project = non_empty(s.project) or project
						end
					end
				end
			end
		end)
	end
	return { device = device, fallback_project = project }
end

local function apply_state(s: any)
	if type(s) == "table" then
		M.state:set(s)
		M.service_err:set(nil)
		M.loading:set(false)
	end
end

svc:on("state", apply_state)

function M.refresh()
	local p = svc:call("get_state", {}, { timeout = 120 })
	if p and type(p.after) == "function" then
		p:after(function(s: any)
			apply_state(s)
		end, function(err: any)
			M.service_err:set(tostring(err))
			M.loading:set(false)
		end)
	end
end

function M.call(method: string, args: any?, on_ok: ((any) -> ())?, on_err: ((any) -> ())?): any
	local oks: { (any) -> () } = {}
	local errs: { (any) -> () } = {}
	if type(on_ok) == "function" then table.insert(oks, on_ok) end
	if type(on_err) == "function" then table.insert(errs, on_err) end
	local settled: string? = nil
	local settled_val: any = nil
	local chain: any = {}
	function chain.after(_self: any, fok: ((any) -> ())?, ferr: ((any) -> ())?): any
		if settled == "ok" then
			if type(fok) == "function" then pcall(fok, settled_val) end
		elseif settled == "err" then
			if type(ferr) == "function" then pcall(ferr, settled_val) end
		else
			if type(fok) == "function" then table.insert(oks, fok) end
			if type(ferr) == "function" then table.insert(errs, ferr) end
		end
		return chain
	end
	local a = if type(args) == "table" then args else {}
	if method == "create_captain" or method == "spawn_worker" or method == "launch_workflow" then
		local target = default_target()
		if not non_empty(a.device) and target.device then a.device = target.device end
		if not non_empty(a.fallback_project) and target.fallback_project then a.fallback_project = target.fallback_project end
	end
	local p = svc:call(method, a, { timeout = 120 })
	if p and type(p.after) == "function" then
		p:after(function(res: any)
			settled = "ok"
			settled_val = res
			M.service_err:set(nil)
			ui.after(400, M.refresh)
			for _, fn in oks do pcall(fn, res) end
		end, function(err: any)
			settled = "err"
			settled_val = err
			zeron.toast(`Captain Deck: {collapse(zeron.reason(err), 40)} — {collapse(err, 120)}`)
			for _, fn in errs do pcall(fn, err) end
		end)
	end
	return chain
end

function M.captain_of(sid: string): any
	if sid == "" then return nil end
	local s = M.state:get()
	if type(s) ~= "table" or type(s.captains) ~= "table" then return nil end
	return s.captains[sid]
end

function M.worker_of(sid: string): any
	if sid == "" then return nil end
	local s = M.state:get()
	if type(s) ~= "table" or type(s.workers) ~= "table" then return nil end
	return s.workers[sid]
end

function M.crew_of(cid: string): { any }
	local out = {}
	local s = M.state:get()
	if type(s) ~= "table" or type(s.workers) ~= "table" then return out end
	for _, w in s.workers do
		if w.captain_id == cid then table.insert(out, w) end
	end
	table.sort(out, function(a, b)
		return (tonumber(a.created_at) or 0) < (tonumber(b.created_at) or 0)
	end)
	return out
end

function M.captains_list(): { any }
	local out = {}
	local s = M.state:get()
	if type(s) ~= "table" or type(s.captains) ~= "table" then return out end
	for _, cap in s.captains do table.insert(out, cap) end
	table.sort(out, function(a, b)
		return (tonumber(a.updated_at) or 0) > (tonumber(b.updated_at) or 0)
	end)
	return out
end

function M.crew_summary(cid: string): { [string]: number }
	local result = { total = 0, running = 0, completed = 0, awaiting = 0, errored = 0, attention = 0 }
	for _, w in M.crew_of(cid) do
		result.total += 1
		local st = tostring(w.status or "")
		if st == "running" then result.running += 1 end
		if st == "completed" or st == "done" then result.completed += 1 end
		if st == "awaiting_input" then result.awaiting += 1 end
		if st == "errored" or st == "limited" then result.errored += 1 end
		if st == "awaiting_input" or st == "errored" or st == "limited" then result.attention += 1 end
	end
	local cap = M.captain_of(cid)
	if cap and type(cap.needs_you) == "table" then
		for _, item in cap.needs_you do
			if not item.resolved then
				result.attention += 1
				break
			end
		end
	end
	return result
end

function M.attention_items(cid: string): { any }
	local out = {}
	local cap = M.captain_of(cid)
	if cap then
		if cap.status == "awaiting_input" then
			table.insert(out, { kind = "captain", chat_id = cap.chat_id, captain_id = cid, title = "Captain butuh input", detail = cap.mission or "" })
		end
		if type(cap.needs_you) == "table" then
			for id, item in cap.needs_you do
				if not item.resolved then
					table.insert(out, { kind = "needs_you", id = id, chat_id = item.worker_chat or "", captain_id = cid, title = item.title or "Needs You", detail = item.detail or "" })
				end
			end
		end
	end
	for _, w in M.crew_of(cid) do
		if w.status == "awaiting_input" then
			local p = type(w.pending_input) == "table" and w.pending_input or {}
			table.insert(out, { kind = "worker", chat_id = w.chat_id, captain_id = cid, title = w.role .. " butuh keputusan", detail = p.title or w.task or "" })
		elseif w.status == "errored" or w.status == "limited" then
			table.insert(out, { kind = "worker_error", chat_id = w.chat_id, captain_id = cid, title = w.role .. " error", detail = collapse(w.last_reply, 160) })
		end
	end
	return out
end

function M.collect_attention_items(cid: string, current_sid: string?): { any }
	local items = M.attention_items(cid)
	if current_sid and current_sid ~= "" then
		table.sort(items, function(a, b)
			if a.chat_id == current_sid and b.chat_id ~= current_sid then return true end
			if b.chat_id == current_sid and a.chat_id ~= current_sid then return false end
			return tostring(a.kind) < tostring(b.kind)
		end)
	end
	return items
end

function M.status_kind(status: any): string
	local s = tostring(status or "")
	if s == "done" or s == "completed" then return "done" end
	if s == "awaiting_input" then return "input" end
	if s == "errored" or s == "limited" or s == "interrupted" then return "failed" end
	if s == "running" then return "working" end
	return "waiting"
end

function M.status_tone(status: any): string
	local k = M.status_kind(status)
	if k == "done" then return "success" end
	if k == "failed" then return "danger" end
	if k == "input" then return "warning" end
	return "neutral"
end

function M.short_model(model: any): string
	local s = non_empty(model)
	if not s then return "default" end
	if #s <= 24 then return s end
	return string.sub(s, 1, 23) .. "…"
end

function M.format_harness_model(h: any, m: any): string
	local hh = non_empty(h) or "default"
	local mm = M.short_model(m)
	if mm == "default" then return hh end
	return `{hh} · {mm}`
end

function M.harness_options(include_auto: boolean?): { any }
	local out = {}
	if include_auto ~= false then
		table.insert(out, { label = "Auto (harness default)", value = "" })
	end
	for _, h in HARNESSES do
		table.insert(out, { label = h.label, value = h.id })
	end
	return out
end

function M.models_for(_harness: any): { any }
	-- v2 tidak melakukan probe: model mengikuti default harness saat kosong.
	return { { label = "Harness default", value = "" } }
end

function M.efforts_for(_harness: any): { any }
	return {
		{ label = "Auto", value = "" },
		{ label = "Low", value = "low" },
		{ label = "Medium", value = "medium" },
		{ label = "High", value = "high" },
	}
end

function M.session_title(sid: string): string
	if sid == "" then return "Chat" end
	local ok, s = pcall(function() return zeron.context_of("session", sid) end)
	if ok and type(s) == "table" then
		local t = non_empty(s.title)
		if t then return t end
	end
	return "Chat " .. string.sub(sid, 1, 8)
end

function M.open_inspector(panel: any?, captain_id: string)
	if type(captain_id) ~= "string" or captain_id == "" then return end
	M.focus_chat:set(captain_id)
	local cap = M.captain_of(captain_id)
	local title = if cap and non_empty(cap.name) then `Crew · {cap.name}` else "Crew Inspector"
	local tab_spec = {
		kind = "captain-inspector",
		title = title,
		icon = "users-group-rounded",
		data = { key = `captain:{captain_id}`, captain_id = captain_id },
	}
	local opened = false
	if type(panel) == "table" and type(panel.open_tab) == "function" then
		opened = pcall(panel.open_tab, tab_spec)
	end
	if opened then return end
	ui.after(80, function()
		pcall(function()
			local current = zeron.context("panel")
			if type(current) == "table" and type(current.open_tab) == "function" then
				current.open_tab(tab_spec)
			end
		end)
	end)
end

function M.open_inspector_for_active(panel: any?)
	local sid = non_empty(M.focus_chat:peek())
	if not sid then
		pcall(function()
			local route = zeron.live("route")()
			if type(route) == "table" and route.name == "session" then sid = non_empty(route.session) end
		end)
	end
	if not sid then
		pcall(function()
			local s = zeron.context("session")
			if type(s) == "table" then sid = non_empty(s.id) end
		end)
	end
	local captain_id: string? = nil
	if sid then
		if M.captain_of(sid) then
			captain_id = sid
		else
			local w = M.worker_of(sid)
			if w then captain_id = non_empty(w.captain_id) end
		end
	end
	if not captain_id then
		local first = M.captains_list()[1]
		if first then captain_id = non_empty(first.chat_id) end
	end
	if not captain_id then
		zeron.toast("Belum ada Captain aktif. Jalankan misi atau promosikan satu chat dulu.")
		return
	end
	M.open_inspector(panel, captain_id)
end

M.refresh()
ui.after(1200, M.refresh)

return M
end
