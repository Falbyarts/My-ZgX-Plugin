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
	{ id = "antigravity", label = "Antigravity", mark = "antigravity" },
	{ id = "claude-code", label = "Claude Code", mark = "claude" },
	{ id = "opencode", label = "OpenCode", mark = "opencode" },
	{ id = "pi", label = "Pi", mark = "pi" },
}
M.harnesses = ui.state("captain-deck.harnesses.v2", HARNESSES :: any)
M.models_cache = ui.state("captain-deck.models.v2", {} :: any)
M.models_loading = ui.state("captain-deck.models_loading.v2", {} :: any)
M.model_favorites = ui.state("captain-deck.model_favorites.v2", {} :: any)
-- Selalu bersihkan flag loading saat reload agar tidak pernah macet di status "Memuat".
M.models_loading:set({})

local PROVIDER_SVGS: { [string]: string } = {
	antigravity = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="12 17 87 80"><defs><radialGradient id="ag_green" cx="28" cy="40" r="32" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#34A853" stop-opacity="0.95"/><stop offset="100%" stop-color="#34A853" stop-opacity="0"/></radialGradient><radialGradient id="ag_yellow" cx="50" cy="21" r="25" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#FBBC04" stop-opacity="0.98"/><stop offset="100%" stop-color="#FBBC04" stop-opacity="0"/></radialGradient><radialGradient id="ag_red" cx="74" cy="34" r="32" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#FC413D" stop-opacity="0.96"/><stop offset="100%" stop-color="#FC413D" stop-opacity="0"/></radialGradient><radialGradient id="ag_blue" cx="56" cy="84" r="46" gradientUnits="userSpaceOnUse"><stop offset="0%" stop-color="#3186FF" stop-opacity="0.95"/><stop offset="65%" stop-color="#3186FF" stop-opacity="0.6"/><stop offset="100%" stop-color="#3186FF" stop-opacity="0"/></radialGradient></defs><path d="M89.6992 93.695C94.3659 97.195 101.366 94.8617 94.9492 88.445C75.6992 69.7783 79.7825 18.445 55.8659 18.445C31.9492 18.445 36.0325 69.7783 16.7825 88.445C9.78251 95.445 17.3658 97.195 22.0325 93.695C40.1159 81.445 38.9492 59.8617 55.8659 59.8617C72.7825 59.8617 71.6159 81.445 89.6992 93.695Z" fill="#3186FF"/><path d="M89.6992 93.695C94.3659 97.195 101.366 94.8617 94.9492 88.445C75.6992 69.7783 79.7825 18.445 55.8659 18.445C31.9492 18.445 36.0325 69.7783 16.7825 88.445C9.78251 95.445 17.3658 97.195 22.0325 93.695C40.1159 81.445 38.9492 59.8617 55.8659 59.8617C72.7825 59.8617 71.6159 81.445 89.6992 93.695Z" fill="url(#ag_green)"/><path d="M89.6992 93.695C94.3659 97.195 101.366 94.8617 94.9492 88.445C75.6992 69.7783 79.7825 18.445 55.8659 18.445C31.9492 18.445 36.0325 69.7783 16.7825 88.445C9.78251 95.445 17.3658 97.195 22.0325 93.695C40.1159 81.445 38.9492 59.8617 55.8659 59.8617C72.7825 59.8617 71.6159 81.445 89.6992 93.695Z" fill="url(#ag_red)"/><path d="M89.6992 93.695C94.3659 97.195 101.366 94.8617 94.9492 88.445C75.6992 69.7783 79.7825 18.445 55.8659 18.445C31.9492 18.445 36.0325 69.7783 16.7825 88.445C9.78251 95.445 17.3658 97.195 22.0325 93.695C40.1159 81.445 38.9492 59.8617 55.8659 59.8617C72.7825 59.8617 71.6159 81.445 89.6992 93.695Z" fill="url(#ag_yellow)"/><path d="M89.6992 93.695C94.3659 97.195 101.366 94.8617 94.9492 88.445C75.6992 69.7783 79.7825 18.445 55.8659 18.445C31.9492 18.445 36.0325 69.7783 16.7825 88.445C9.78251 95.445 17.3658 97.195 22.0325 93.695C40.1159 81.445 38.9492 59.8617 55.8659 59.8617C72.7825 59.8617 71.6159 81.445 89.6992 93.695Z" fill="url(#ag_blue)"/></svg>',
	["claude-code"] = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 257"><path fill="#D97757" d="m50.228 170.321 50.357-28.257.843-2.463-.843-1.361h-2.462l-8.426-.518-28.775-.778-24.952-1.037-24.175-1.296-6.092-1.297L0 125.796l.583-3.759 5.12-3.434 7.324.648 16.202 1.101 24.304 1.685 17.629 1.037 26.118 2.722h4.148l.583-1.685-1.426-1.037-1.101-1.037-25.147-17.045-27.22-18.017-14.258-10.37-7.713-5.25-3.888-4.925-1.685-10.758 7-7.713 9.397.649 2.398.648 9.527 7.323 20.35 15.75L94.817 91.9l3.889 3.24 1.555-1.102.195-.777-1.75-2.917-14.453-26.118-15.425-26.572-6.87-11.018-1.814-6.61c-.648-2.723-1.102-4.991-1.102-7.778l7.972-10.823L71.42 0 82.05 1.426l4.472 3.888 6.61 15.101 10.694 23.786 16.591 32.34 4.861 9.592 2.592 8.879.973 2.722h1.685v-1.556l1.36-18.211 2.528-22.36 2.463-28.776.843-8.1 4.018-9.722 7.971-5.25 6.222 2.981 5.12 7.324-.713 4.73-3.046 19.768-5.962 30.98-3.889 20.739h2.268l2.593-2.593 10.499-13.934 17.628-22.036 7.778-8.749 9.073-9.657 5.833-4.601h11.018l8.1 12.055-3.628 12.443-11.342 14.388-9.398 12.184-13.48 18.147-8.426 14.518.778 1.166 2.01-.194 30.46-6.481 16.462-2.982 19.637-3.37 8.88 4.148.971 4.213-3.5 8.62-20.998 5.184-24.628 4.926-36.682 8.685-.454.324.519.648 16.526 1.555 7.065.389h17.304l32.21 2.398 8.426 5.574 5.055 6.805-.843 5.184-12.962 6.611-17.498-4.148-40.83-9.721-14-3.5h-1.944v1.167l11.666 11.406 21.387 19.314 26.767 24.887 1.36 6.157-3.434 4.86-3.63-.518-23.526-17.693-9.073-7.972-20.545-17.304h-1.36v1.814l4.73 6.935 25.017 37.59 1.296 11.536-1.814 3.76-6.481 2.268-7.13-1.297-14.647-20.544-15.1-23.138-12.185-20.739-1.49.843-7.194 77.448-3.37 3.953-7.778 2.981-6.48-4.925-3.436-7.972 3.435-15.749 4.148-20.544 3.37-16.333 3.046-20.285 1.815-6.74-.13-.454-1.49.194-15.295 20.999-23.267 31.433-18.406 19.702-4.407 1.75-7.648-3.954.713-7.064 4.277-6.286 25.47-32.405 15.36-20.092 9.917-11.6-.065-1.686h-.583L44.07 198.125l-12.055 1.555-5.185-4.86.648-7.972 2.463-2.593 20.35-13.999-.064.065Z"/></svg>',
	opencode = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 6 24 30"><path d="M18 30H6V18H18V30Z" fill="#4B4646" /><path d="M18 12H6V30H18V12ZM24 36H0V6H24V36Z" fill="#B7B1B1" /></svg>',
	pi = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 800 800"><path fill="#F09082" d="M165.29 165.29H517.36V400H400V282.65H165.29Z"/><path fill="#4D9ABF" d="M165.29 282.65H282.65V400H400V517.36H282.65V634.72H165.29Z"/><path fill="#F1BE58" d="M517.36 400H634.72V634.72H517.36Z"/></svg>',
}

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
	local copy: { [string]: boolean } = {}
	if type(map) == "table" then
		for k, v in map do
			if v == true then copy[k] = true end
		end
	end
	copy[sid] = true
	M.strip_dismissed:set(copy)
end

function M.show_strip(sid: string)
	if sid == "" then return end
	local map = M.strip_dismissed:get()
	local copy: { [string]: boolean } = {}
	if type(map) == "table" then
		for k, v in map do
			if k ~= sid and v == true then copy[k] = true end
		end
	end
	M.strip_dismissed:set(copy)
end

function M.active_session_id(): string
	local sid: string? = nil
	pcall(function()
		local route = zeron.live("route")()
		if type(route) == "table" and route.name == "session" then
			sid = non_empty(route.session)
		end
	end)
	if not sid then
		pcall(function()
			local s = zeron.context("session")
			if type(s) == "table" then sid = non_empty(s.id) end
		end)
	end
	return sid or ""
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
		local ca = tonumber(a.created_at) or 0
		local cb = tonumber(b.created_at) or 0
		if ca ~= cb then return ca < cb end
		return tostring(a.role or "") < tostring(b.role or "")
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

function M.status_label(status: any): string
	local k = M.status_kind(status)
	if k == "done" then return "Selesai" end
	if k == "failed" then return "Error" end
	if k == "input" then return "Menunggu keputusan" end
	if k == "working" then return "Berjalan" end
	return "Menunggu"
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
	local hh = non_empty(h)
	local mm = non_empty(m)
	if not hh and not mm then return "" end
	if not hh then return M.short_model(mm) end
	if not mm then return hh end
	return `{hh} · {M.short_model(mm)}`
end

local function normalize_models(raw: any): { any }
	local slim: { any } = {}
	local src = if type(raw) == "table" and type(raw.models) == "table" then raw.models elseif type(raw) == "table" then raw else nil
	if type(src) ~= "table" then return slim end
	for _, m in src do
		if type(m) == "table" and non_empty(m.id) then
			local effs = if type(m.efforts) == "table" then m.efforts elseif type(m.reasoningLevels) == "table" then m.reasoningLevels else {}
			table.insert(slim, {
				id = m.id,
				label = non_empty(m.label) or m.id,
				efforts = effs,
			})
		end
	end
	return slim
end

local function store_models(hid: string, models_list: { any })
	local cur_load = M.models_loading:peek()
	local done_load: { [string]: boolean } = {}
	if type(cur_load) == "table" then
		for k, v in cur_load do
			if k ~= hid and v == true then done_load[k] = true end
		end
	end
	M.models_loading:set(done_load)

	local cur_cache = M.models_cache:peek()
	local next_cache: { [string]: any } = {}
	if type(cur_cache) == "table" then
		for k, v in cur_cache do next_cache[k] = v end
	end
	next_cache[hid] = models_list
	M.models_cache:set(next_cache)
end

-- Teruskan langsung update katalog model dari Zeron secara real-time.
pcall(function()
	zeron.on("models.updated", function(e: any)
		if type(e) ~= "table" then return end
		local hid = non_empty(e.provider or e.harness)
		if not hid then return end
		store_models(hid, normalize_models(e.models))
	end)
end)

function M.ensure_models(harness_id: any, force: boolean?)
	local hid = non_empty(harness_id)
	if not hid then return end
	local cache = M.models_cache:peek()
	if not force and type(cache) == "table" and type(cache[hid]) == "table" then
		return
	end
	local loading = M.models_loading:peek()
	if not force and type(loading) == "table" and loading[hid] == true then
		return
	end
	local next_loading: { [string]: boolean } = {}
	if type(loading) == "table" then
		for k, v in loading do
			if v == true then next_loading[k] = true end
		end
	end
	next_loading[hid] = true
	M.models_loading:set(next_loading)

	local settled = false
	local function finish(models_list: { any })
		if settled then return end
		settled = true
		store_models(hid, models_list)
	end

	-- Batas aman 5 detik agar tidak pernah macet di status "Memuat".
	ui.after(5000, function()
		if not settled then
			local existing = M.models_cache:peek()
			local prev = if type(existing) == "table" and type(existing[hid]) == "table" then existing[hid] else {}
			finish(prev)
		end
	end)

	local ok, p = pcall(function()
		return zeron.models(hid)
	end)
	if ok and p and type(p.after) == "function" then
		p:after(function(raw: any)
			finish(normalize_models(raw))
		end, function(_err: any)
			finish({})
		end)
	else
		finish({})
	end
end

function M.is_harness_loading(harness_id: any): boolean
	local hid = non_empty(harness_id)
	if not hid then return false end
	local loading = M.models_loading:get()
	return type(loading) == "table" and loading[hid] == true
end

function M.available_harnesses(): { any }
	local cache = M.models_cache:get()
	local loading = M.models_loading:get()
	local out: { any } = {}
	for _, h in HARNESSES do
		local list = if type(cache) == "table" then cache[h.id] else nil
		local is_load = type(loading) == "table" and loading[h.id] == true
		-- Tampilkan provider yang punya model (atau belum selesai dimuat pertama kali), sama seperti picker bawaan Zeron.
		if (type(list) == "table" and #list > 0) or list == nil or is_load then
			table.insert(out, h)
		end
	end
	if #out == 0 then return HARNESSES end
	return out
end

function M.provider_svg(harness_id: any): string?
	local hid = string.lower(trim(harness_id))
	if hid == "" then return nil end
	if hid == "claude" then hid = "claude-code" end
	return PROVIDER_SVGS[hid]
end

function M.is_favorite_model(val: string): boolean
	local favs = M.model_favorites:get()
	return type(favs) == "table" and favs[val] == true
end

function M.toggle_favorite_model(val: string)
	if val == "" then return end
	local favs = M.model_favorites:peek()
	local next_favs: { [string]: boolean } = {}
	if type(favs) == "table" then
		for k, v in favs do
			if v == true then next_favs[k] = true end
		end
	end
	next_favs[val] = if next_favs[val] then nil else true
	M.model_favorites:set(next_favs)
end

function M.harness_mark(harness_id: any): string?
	local hid = string.lower(trim(harness_id))
	if hid == "" then return nil end
	for _, h in HARNESSES do
		if h.id == hid then return h.mark end
	end
	if hid == "claude" then return "claude" end
	return nil
end

function M.ensure_all_models(force: boolean?)
	for _, h in HARNESSES do
		M.ensure_models(h.id, force)
	end
end

function M.is_catalog_loading(): boolean
	local loading = M.models_loading:get()
	if type(loading) ~= "table" then return false end
	for _, v in loading do
		if v == true then return true end
	end
	return false
end

function M.picker_harnesses(): { any }
	return HARNESSES
end

function M.picker_models(): { any }
	local cache = M.models_cache:get()
	local out: { any } = {}
	for _, h in HARNESSES do
		local list = if type(cache) == "table" then cache[h.id] else nil
		if type(list) == "table" then
			for _, m in list do
				if type(m) == "table" and non_empty(m.id) then
					local eff_levels: { any }? = nil
					if type(m.efforts) == "table" and #m.efforts > 0 then
						eff_levels = {}
						for _, eff in m.efforts do
							local e = non_empty(eff)
							if e then
								local cap_e = string.upper(string.sub(e, 1, 1)) .. string.sub(e, 2)
								table.insert(eff_levels :: { any }, { value = e, label = cap_e })
							end
						end
					end
					table.insert(out, {
						value = `{h.id}::{m.id}`,
						id = m.id,
						label = non_empty(m.label) or m.id,
						harness = h.id,
						efforts = eff_levels,
					})
				end
			end
		end
	end
	return out
end

function M.find_picker_model(val: any): any
	local s = trim(val)
	if s == "" then return nil end
	for _, m in M.picker_models() do
		if m.value == s then return m end
	end
	return nil
end

function M.parse_picker_value(val: any): (string, string)
	local s = trim(val)
	if s == "" then return "", "" end
	local sep = string.find(s, "::", 1, true)
	if sep then
		return string.sub(s, 1, sep - 1), string.sub(s, sep + 2)
	end
	return "", s
end

function M.harness_options(include_auto: boolean?): { any }
	local out = {}
	if include_auto ~= false then
		table.insert(out, { label = "Default (otomatis)", value = "" })
	end
	for _, h in HARNESSES do
		table.insert(out, { label = h.label, value = h.id })
	end
	return out
end

function M.models_for(harness: any): { any }
	local hid = non_empty(harness)
	if not hid then
		return { { label = "Default (pilih Agen dulu untuk daftar model)", value = "" } }
	end
	local cache = M.models_cache:get()
	local loading = M.models_loading:get()
	local list = if type(cache) == "table" then cache[hid] else nil
	if list == nil then
		ui.after(0, function() M.ensure_models(hid, false) end)
		return { { label = "Memuat daftar model…", value = "" } }
	end
	local out: { any } = { { label = "Model default harness", value = "" } }
	if type(loading) == "table" and loading[hid] == true and #list == 0 then
		return { { label = "Memuat daftar model…", value = "" } }
	end
	for _, m in list do
		if type(m) == "table" and non_empty(m.id) then
			table.insert(out, { label = non_empty(m.label) or m.id, value = m.id })
		end
	end
	return out
end

function M.efforts_for(harness: any, model: any): { any }
	local out: { any } = { { label = "Otomatis", value = "" } }
	local hid = non_empty(harness)
	local mid = non_empty(model)
	if not hid or not mid then
		return out
	end
	local cache = M.models_cache:get()
	local list = if type(cache) == "table" then cache[hid] else nil
	if type(list) == "table" then
		for _, m in list do
			if type(m) == "table" and m.id == mid and type(m.efforts) == "table" then
				for _, eff in m.efforts do
					local e = non_empty(eff)
					if e then
						local cap_e = string.upper(string.sub(e, 1, 1)) .. string.sub(e, 2)
						table.insert(out, { label = cap_e, value = e })
					end
				end
				break
			end
		end
	end
	return out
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

function M.open_inspector(panel: any?, captain_id: string?)
	local cid = non_empty(captain_id) or ""
	if cid ~= "" then
		M.focus_chat:set(cid)
	end
	local cap = if cid ~= "" then M.captain_of(cid) else nil
	local title = if cap and non_empty(cap.name) then `Crew · {cap.name}` else "Crew Inspector"
	local tab_spec = {
		kind = "captain-inspector",
		title = title,
		icon = "users-group-rounded",
		data = { key = if cid ~= "" then `captain:{cid}` else "captain:home", captain_id = cid },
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
	local sid = non_empty(M.active_session_id()) or non_empty(M.focus_chat:peek())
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
	M.open_inspector(panel, captain_id or "")
end

M.refresh()
M.ensure_all_models(false)
ui.after(1200, M.refresh)

return M
end
