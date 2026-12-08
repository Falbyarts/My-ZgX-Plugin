--!strict
-- Captain Deck v2 entry: badges, composer strip, slash command, Crew Inspector.

local zeron = require("./zeron")("captain-deck")
local client = require("./client")(zeron)
local Badges = require("./badges")(zeron, client)
local Inspector = require("./inspector")(zeron, client)

local DEFAULT_COMPOSER_W = 720
local DEFAULT_COMPOSER_H = 78
local DOCK_GAP = 10

local left_edge = ui.ref()
local show_composer_bar = zeron.setting("show_composer_bar")
local token_saver = zeron.setting("token_saver")
local clarity_guard = zeron.setting("clarity_guard")

local function strip_captain_slash(txt: string): (boolean, string)
	for _, cmd in { "captain", "captain%-deck", "deck" } do
		if string.match(txt, `^%s*/{cmd}%s+$`) then
			return true, ""
		end
		local prefix = string.match(txt, `^(.-)%s+/{cmd}%s+$`)
		if prefix ~= nil then
			return true, prefix
		end
	end
	return false, txt
end

local function report_strip_height(h: number)
	pcall(client.set_strip_height, h)
end

local function read_strip_height(): number
	local ok, val = pcall(function(): any return client.strip_height:get() end)
	if ok and type(val) == "number" then return val end
	return 0
end

-- 1. Sidebar badge (after .session-title preserves Zeron's inline rename).
zeron.place {
	at = ".session-title",
	after = function(): Node
		local sess = zeron.context("session")
		local id = if type(sess) == "table" and type(sess.id) == "string" then sess.id else ""
		return Badges.SidebarBadge { session_id = id, panel = zeron.context("panel") }
	end,
}

-- 2. Session hover card row.
zeron.place {
	at = ".session-card-end",
	after = function(): Node
		local sess = zeron.context("session")
		local id = if type(sess) == "table" and type(sess.id) == "string" then sess.id else ""
		return Badges.CardRow { session_id = id }
	end,
}

-- 3. Crew Inspector tab.
zeron.tab("captain-inspector", function(tab: any): Node
	return Inspector { tab = tab }
end)

-- 4a. Zero-width marker to measure the composer width.
zeron.place {
	at = "#chat-composer",
	before = function(): Node
		return ui.div { ref = left_edge, w = 0, h = 0, shrink = 0, pointer_events = "none" }
	end,
}

-- 4b. Composer orchestrator strip.
zeron.place {
	at = "#chat-composer",
	after = function(): Node
		local right_edge = ui.ref()
		local route = zeron.live("route")
		local captured_panel: any = nil
		pcall(function() captured_panel = zeron.context("panel") end)

		local measured_w = ui.use_state(DEFAULT_COMPOSER_W)
		local measured_h = ui.use_state(DEFAULT_COMPOSER_H)

		local function edge_elem(ref: any): any
			local ok, el = pcall(function(): any return ref:peek() end)
			if ok and el ~= nil then return el end
			local ok2, list = pcall(function(): any return ref:elements() end)
			if ok2 and type(list) == "table" and list[1] ~= nil then return list[1] end
			return nil
		end

		local function update_height(raw: any)
			if type(raw) == "number" and raw >= 36 then
				local h = math.clamp(math.floor(raw + 0.5), 40, 720)
				if math.abs(measured_h:peek() - h) >= 1 then measured_h:set(h) end
			end
		end

		local function measure_composer()
			local le = edge_elem(left_edge)
			local re = edge_elem(right_edge)
			if le ~= nil and re ~= nil and type(le.x) == "number" and type(re.x) == "number" then
				local raw_w = re.x - le.x
				if raw_w >= 160 then
					local w = math.clamp(math.floor(raw_w + 0.5), 320, 1400)
					if math.abs(measured_w:peek() - w) >= 1 then measured_w:set(w) end
				end
			end
			if re ~= nil then
				if type(re.h) == "number" then update_height(re.h)
				elseif type(re.height) == "number" then update_height(re.height) end
			end
		end

		local function is_chat_route(): boolean
			local where = route()
			if type(where) ~= "table" then return false end
			return where.name == "home" or where.name == "session"
		end

		local function active_sid(): string
			local where = route()
			if type(where) == "table" and where.name == "session" and type(where.session) == "string" then
				return where.session
			end
			return ""
		end

		-- Sinkronkan pengaturan mode hemat token & guard kejelasan ke background service.
		ui.effect(function()
			local ts = token_saver:get() ~= false
			local cg = clarity_guard:get() ~= false
			pcall(client.call, "sync_settings", { token_saver = ts, clarity_guard = cg })
		end)

		-- Deteksi /captain (dengan spasi): bersihkan hanya token slash tanpa menghapus teks draft sebelumnya.
		local last_triggered_draft = ""
		ui.effect(function()
			local ok_d, d = pcall(zeron.draft)
			local txt = if ok_d and type(d) == "table" and type(d.text) == "string" then d.text else ""
			if txt == "" then
				last_triggered_draft = ""
				return
			end
			local matched, remaining = strip_captain_slash(txt)
			if not matched then
				last_triggered_draft = ""
				return
			end
			if txt == last_triggered_draft then return end
			last_triggered_draft = txt
			pcall(zeron.compose, remaining, { replace = true })
			local ok_p, ctx_panel = pcall(zeron.context, "panel")
			client.open_inspector_for_active(if ok_p and ctx_panel ~= nil then ctx_panel else captured_panel)
		end)

		ui.effect(function()
			route()
			pcall(zeron.window, true)
			measure_composer()
			ui.after(0, measure_composer)
			ui.after(48, measure_composer)
		end)

		ui.on_mount(function()
			ui.after(0, measure_composer)
			ui.after(64, measure_composer)
		end)

		local strip_ref = ui.ref()
		local function has_strip_target(): boolean
			if not is_chat_route() then return false end
			if show_composer_bar:get() == false then return false end
			local sid = active_sid()
			if sid == "" then return false end
			return client.captain_of(sid) ~= nil or client.worker_of(sid) ~= nil
		end

		local function should_reserve(): boolean
			if not has_strip_target() then return false end
			return not client.is_strip_dismissed(active_sid())
		end

		local function sync_strip_size(size: any?)
			if not should_reserve() then
				report_strip_height(0)
				return
			end
			local raw: any = nil
			if type(size) == "table" then raw = size.h or size.height end
			if type(raw) ~= "number" then
				local el = edge_elem(strip_ref)
				if el ~= nil then raw = el.h or el.height end
			end
			if type(raw) == "number" and raw > 0 then
				report_strip_height(math.clamp(math.floor(raw + 0.5), 0, 420))
			else
				report_strip_height(0)
			end
		end

		ui.effect(function()
			if should_reserve() then
				ui.after(0, function() sync_strip_size(nil) end)
			else
				report_strip_height(0)
			end
		end)

		ui.on_cleanup(function() report_strip_height(0) end)

		return ui.div {
			ref = right_edge,
			relative = true,
			w = 0,
			h_full = true,
			shrink = 0,
			overflow = "visible",
			pointer_events = "none",
			on_resize = function(size: any)
				if type(size) == "table" then
					if type(size.h) == "number" then update_height(size.h)
					elseif type(size.height) == "number" then update_height(size.height) end
				end
				measure_composer()
			end,
			ui.div {
				id = "captain-deck-composer-dock",
				absolute = true,
				right = 0,
				bottom = function(): number return measured_h:get() + DOCK_GAP end,
				w = function(): number return measured_w:get() end,
				overflow = "visible",
				pointer_events = "none",
				ui.show(function(): boolean
					return has_strip_target()
				end, ui.div {
					ref = strip_ref,
					w_full = true,
					pointer_events = "none",
					on_resize = sync_strip_size,
					Badges.ComposerOrchestratorStrip {
						session_id = active_sid,
						panel = (function(): any
							local ok, p = pcall(zeron.context, "panel")
							return if ok and p ~= nil then p else captured_panel
						end)(),
					},
				}),
			},
		}
	end,
}

-- 4c. In-flow clearance so the strip never covers streaming transcript.
zeron.place {
	at = "#chat-session",
	after = function(): Node
		local route = zeron.live("route")
		return ui.div {
			id = "captain-deck-stream-clearance",
			w_full = true,
			shrink = 0,
			pointer_events = "none",
			h = function(): number
				local where = route()
				if type(where) ~= "table" or where.name ~= "session" then return 0 end
				local h = read_strip_height()
				return if h > 0 then h + DOCK_GAP + 10 else 0
			end,
		}
	end,
}

-- 5. Native slash row inside Zeron's / list.
zeron.place {
	at = "#mention-1",
	before = function(): Node return Badges.SlashCommandRow {} end,
}
zeron.place {
	at = "#mention-empty",
	before = function(): Node return Badges.SlashCommandRow { empty_fallback = true } end,
}

-- 6. Keyboard shortcut.
ui.command {
	id = "open-crew-inspector",
	title = "Buka Crew Inspector (Captain Deck)",
	key = "cmd+shift+o",
	run = function()
		client.open_inspector_for_active(zeron.context("panel"))
	end,
}
