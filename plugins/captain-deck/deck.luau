--!strict
-- Captain Deck: compact, solid-opaque docked multi-agent orchestration card.
--
-- Modularized across:
--   * `deck_shared.luau` : formatting, UI primitives, attachments, model/effort pickers, attention adapters
--   * `deck_launch.luau` : ultra-fast Launch tab (4 modes, quick presets, effort pickers, keyboard hint)
--   * `deck_panels.luau` : inline sub-panels (`edit`, `spawn`, `attach`, `steer`, `delete`, `clear_all`)
--   * `deck.luau`        : root card header, 4-tab bar, Fleet/Chats/Activity tabs, sticky prefs & intent flow

local Badge = require("@ds/badge")
local Button = require("@ds/button")
local EmptyState = require("@ds/empty_state")
local Icon = require("@ds/icon")
local IconButton = require("@ds/icon_button").IconButton
local SearchField = require("@ds/search_field")
local Status = require("@ds/status")

export type DeckProps = {
	page: any?,
	panel: any?,
	on_close: (() -> ())?,
}

type LaunchPrefs = {
	preset: string?,
	project: string?,
	primary_harness: string?,
	primary_model: string?,
	primary_effort: string?,
	secondary_harness: string?,
	secondary_model: string?,
	secondary_effort: string?,
	auto_report: boolean?,
}

return function(zeron: any, client: any): (props: DeckProps) -> Node
	local S = require("./deck_shared")(zeron, client)
	local build_launch = require("./deck_launch")(zeron, client, S)
	local build_subpanel = require("./deck_panels")(zeron, client, S)

	local trim = S.trim
	local format_age = S.format_age
	local collapse_preview = S.collapse_preview
	local compact_status_label = S.compact_status_label
	local divider = S.divider

	local launch_prefs_state = ui.state("captain_deck.launch_prefs.v1", nil :: LaunchPrefs?)
	local launch_prefs_store = zeron.store("launch_prefs_v1", nil :: LaunchPrefs?)

	local function resolve_active_project(): string
		if type(client.default_target) == "function" then
			local ok, t = pcall(client.default_target)
			if ok and type(t) == "table" and type(t.fallback_project) == "string" and trim(t.fallback_project) ~= "" then
				return trim(t.fallback_project)
			end
		end
		local ok_ctx, sess = pcall(zeron.context, "session")
		if ok_ctx and type(sess) == "table" and type(sess.project) == "string" and trim(sess.project) ~= "" then
			return trim(sess.project)
		end
		return ""
	end

	local function prefs_signature(p: LaunchPrefs): string
		return table.concat({
			tostring(p.preset or "build_review"),
			tostring(p.project or ""),
			tostring(p.primary_harness or ""),
			tostring(p.primary_model or ""),
			tostring(p.primary_effort or ""),
			tostring(p.secondary_harness or ""),
			tostring(p.secondary_model or ""),
			tostring(p.secondary_effort or ""),
			if p.auto_report == false then "0" else "1",
		}, "\0")
	end

	return ui.component(function(props: DeckProps): Node
		local panel = props.panel

		local initial_s = client.state:peek()
		local initial_has_caps = type(initial_s) == "table"
			and type(initial_s.captains) == "table"
			and next(initial_s.captains) ~= nil

		-- Tabs: "fleet" | "launch" | "chats" | "activity"
		local active_tab = ui.use_state(if initial_has_caps then "fleet" else "launch")
		local query = ui.use_state("")

		-- Inline sub-panels: "none" | "spawn" | "attach" | "edit" | "steer" | "delete" | "clear_all"
		local active_panel = ui.use_state("none")

		-- Per-Captain collapsible state & async action tracking
		local expanded_digests: { [string]: boolean } = {}
		local expanded_rules: { [string]: boolean } = {}
		local synthesizing_caps: { [string]: boolean } = {}
		local worker_busy_map: { [string]: boolean } = {}
		local expand_rev = ui.use_state(0)

		-- Hydrate sticky launch defaults (shared ui.state + persistent zeron.store)
		local shared_prefs = launch_prefs_state:peek()
		local stored_prefs = launch_prefs_store:peek()
		local raw_prefs: LaunchPrefs = if type(shared_prefs) == "table"
			then shared_prefs
			elseif type(stored_prefs) == "table" then stored_prefs
			else {}

		local initial_project = trim(raw_prefs.project)
		if initial_project == "" then
			initial_project = resolve_active_project()
		end

		-- Launch tab composer state (sticky fields)
		local wf_preset = ui.use_state(if type(raw_prefs.preset) == "string" and raw_prefs.preset ~= "" then raw_prefs.preset else "build_review")
		local wf_project = ui.use_state(initial_project)
		local wf_primary_harness = ui.use_state(trim(raw_prefs.primary_harness))
		local wf_primary_model = ui.use_state(trim(raw_prefs.primary_model) :: string?)
		local wf_primary_effort = ui.use_state(trim(raw_prefs.primary_effort))
		local wf_secondary_harness = ui.use_state(trim(raw_prefs.secondary_harness))
		local wf_secondary_model = ui.use_state(trim(raw_prefs.secondary_model) :: string?)
		local wf_secondary_effort = ui.use_state(trim(raw_prefs.secondary_effort))
		local wf_auto_report = ui.use_state(if raw_prefs.auto_report == nil then true else raw_prefs.auto_report == true)

		-- Launch tab ephemeral draft state
		local wf_captain_id = ui.use_state("")
		local wf_captain_name = ui.use_state("")
		local wf_primary_custom = ui.use_state("")
		local wf_secondary_custom = ui.use_state("")
		local wf_task = ui.use_state("")
		local wf_subtasks = ui.use_state("")
		local wf_rules = ui.use_state("")
		local wf_options_open = ui.use_state(false)
		local wf_busy = ui.use_state(false)
		local launch_attachments = ui.use_state({} :: { any })
		local launch_att_hover = ui.use_state(false)
		local launch_att_open = ui.use_state(false)
		local launch_att_path = ui.use_state("")

		-- Persist sticky defaults cleanly without overwriting unhydrated store
		local awaiting_store_hydrate = type(shared_prefs) ~= "table" and type(stored_prefs) ~= "table"
		local last_saved_sig = prefs_signature({
			preset = wf_preset:peek(),
			project = wf_project:peek(),
			primary_harness = wf_primary_harness:peek(),
			primary_model = trim(wf_primary_model:peek()),
			primary_effort = wf_primary_effort:peek(),
			secondary_harness = wf_secondary_harness:peek(),
			secondary_model = trim(wf_secondary_model:peek()),
			secondary_effort = wf_secondary_effort:peek(),
			auto_report = wf_auto_report:peek(),
		})

		ui.effect(function()
			local disk = launch_prefs_store:get()
			if awaiting_store_hydrate and type(disk) == "table" then
				awaiting_store_hydrate = false
				local disk_proj = trim(disk.project)
				if disk_proj == "" then
					disk_proj = resolve_active_project()
				end
				if type(disk.preset) == "string" and disk.preset ~= "" then
					wf_preset:set(disk.preset)
				end
				wf_project:set(disk_proj)
				wf_primary_harness:set(trim(disk.primary_harness))
				wf_primary_model:set(trim(disk.primary_model))
				wf_primary_effort:set(trim(disk.primary_effort))
				wf_secondary_harness:set(trim(disk.secondary_harness))
				wf_secondary_model:set(trim(disk.secondary_model))
				wf_secondary_effort:set(trim(disk.secondary_effort))
				if disk.auto_report ~= nil then
					wf_auto_report:set(disk.auto_report == true)
				end
				local hydrated: LaunchPrefs = {
					preset = wf_preset:peek(),
					project = wf_project:peek(),
					primary_harness = wf_primary_harness:peek(),
					primary_model = trim(wf_primary_model:peek()),
					primary_effort = wf_primary_effort:peek(),
					secondary_harness = wf_secondary_harness:peek(),
					secondary_model = trim(wf_secondary_model:peek()),
					secondary_effort = wf_secondary_effort:peek(),
					auto_report = wf_auto_report:peek(),
				}
				last_saved_sig = prefs_signature(hydrated)
				launch_prefs_state:set(hydrated)
			end
		end)

		ui.effect(function()
			local snap: LaunchPrefs = {
				preset = wf_preset:get(),
				project = wf_project:get(),
				primary_harness = wf_primary_harness:get(),
				primary_model = trim(wf_primary_model:get()),
				primary_effort = wf_primary_effort:get(),
				secondary_harness = wf_secondary_harness:get(),
				secondary_model = trim(wf_secondary_model:get()),
				secondary_effort = wf_secondary_effort:get(),
				auto_report = wf_auto_report:get(),
			}
			local sig = prefs_signature(snap)
			if sig ~= last_saved_sig then
				awaiting_store_hydrate = false
				last_saved_sig = sig
				launch_prefs_state:set(snap)
				launch_prefs_store:set(snap)
			end
		end)

		-- Consume launch intent from client (on mount + reactive updates)
		local function apply_launch_intent()
			local intent: any = nil
			if type(client.consume_launch_intent) == "function" then
				local ok, res = pcall(client.consume_launch_intent)
				if ok and type(res) == "table" then
					intent = res
				end
			elseif client.launch_intent ~= nil and type(client.launch_intent.peek) == "function" then
				local ok, res = pcall(function()
					return client.launch_intent:peek()
				end)
				if ok and type(res) == "table" then
					intent = res
					if type(client.launch_intent.set) == "function" then
						pcall(function()
							client.launch_intent:set(nil)
						end)
					end
				end
			end
			if type(intent) ~= "table" then
				return
			end
			if type(intent.preset) == "string" and intent.preset ~= "" then
				wf_preset:set(intent.preset)
				active_panel:set("none")
				active_tab:set("launch")
			elseif type(intent.tab) == "string" and intent.tab ~= "" then
				active_panel:set("none")
				active_tab:set(intent.tab)
			end
			if type(intent.task) == "string" and trim(intent.task) ~= "" then
				wf_task:set(intent.task)
			end
		end

		apply_launch_intent()
		ui.effect(function()
			if client.launch_intent ~= nil and type(client.launch_intent.get) == "function" then
				local pending = client.launch_intent:get()
				if type(pending) == "table" then
					apply_launch_intent()
				end
			end
		end)

		-- Edit Captain sub-panel state
		local ec_chat_id = ui.use_state("")
		local ec_name = ui.use_state("")
		local ec_mission = ui.use_state("")
		local ec_rules = ui.use_state("")
		local ec_digest = ui.use_state("")
		local ec_auto_report = ui.use_state(true)
		local ec_sched_mins = ui.use_state("")
		local ec_sched_prompt = ui.use_state("")
		local ec_busy = ui.use_state(false)

		-- Spawn Worker sub-panel state
		local sw_captain_id = ui.use_state("")
		local sw_captain_name = ui.use_state("Captain")
		local sw_role = ui.use_state("builder")
		local sw_task = ui.use_state("")
		local sw_prompt = ui.use_state("")
		local sw_harness = ui.use_state("")
		local sw_custom_harness = ui.use_state("")
		local sw_model = ui.use_state("" :: string?)
		local sw_effort = ui.use_state("")
		local sw_project = ui.use_state(initial_project)
		local sw_enable_handoff = ui.use_state(false)
		local sw_handoff_role = ui.use_state("reviewer")
		local sw_handoff_harness = ui.use_state("")
		local sw_handoff_prompt = ui.use_state(
			"Review the previous worker's output read-only. Check actual files and git diff, list Critical vs Minor issues.\n\nPrevious report:\n{{REPORT}}"
		)
		local sw_busy = ui.use_state(false)
		local spawn_attachments = ui.use_state({} :: { any })
		local sw_att_hover = ui.use_state(false)
		local sw_att_open = ui.use_state(false)
		local sw_att_path = ui.use_state("")

		-- Attach existing chat sub-panel state
		local at_chat_id = ui.use_state("")
		local at_chat_title = ui.use_state("")
		local at_captain_id = ui.use_state("")
		local at_role = ui.use_state("worker")
		local at_task = ui.use_state("")
		local at_busy = ui.use_state(false)

		-- Steer Worker sub-panel state
		local st_chat_id = ui.use_state("")
		local st_worker_title = ui.use_state("")
		local st_worker_role = ui.use_state("worker")
		local st_captain_name = ui.use_state("")
		local st_status = ui.use_state("idle")
		local st_text = ui.use_state("")
		local st_busy = ui.use_state(false)
		local steer_attachments = ui.use_state({} :: { any })
		local st_att_hover = ui.use_state(false)
		local st_att_open = ui.use_state(false)
		local st_att_path = ui.use_state("")

		-- Delete / Demote Captain confirmation sub-panel state
		local del_chat_id = ui.use_state("")
		local del_name = ui.use_state("")
		local del_crew_count = ui.use_state(0)
		local del_busy = ui.use_state(false)

		-- Bulk Clear All confirmation sub-panel state
		local clear_events_opt = ui.use_state(true)
		local clear_all_busy = ui.use_state(false)

		local function compute_dirty(): boolean
			if
				trim(wf_task:get()) ~= ""
				or trim(wf_subtasks:get()) ~= ""
				or trim(wf_captain_name:get()) ~= ""
				or trim(wf_rules:get()) ~= ""
				or #launch_attachments:get() > 0
			then
				return true
			end
			local p = active_panel:get()
			if p == "edit" then
				return true
			elseif p == "spawn" then
				return trim(sw_task:get()) ~= "" or trim(sw_prompt:get()) ~= "" or #spawn_attachments:get() > 0
			elseif p == "steer" then
				return trim(st_text:get()) ~= "" or #steer_attachments:get() > 0
			elseif p == "attach" then
				return trim(at_task:get()) ~= ""
			end
			return false
		end

		ui.effect(function()
			local dirty = compute_dirty()
			if type(client.set_deck_dirty) == "function" then
				pcall(client.set_deck_dirty, dirty)
			end
		end)

		if type(ui.on_cleanup) == "function" then
			pcall(ui.on_cleanup, function()
				if type(client.set_deck_dirty) == "function" then
					pcall(client.set_deck_dirty, false)
				end
			end)
		end

		local function can_close_deck(): boolean
			return type(props.on_close) == "function" or type(client.close_deck) == "function"
		end

		local function close_deck()
			if type(client.set_deck_dirty) == "function" then
				pcall(client.set_deck_dirty, false)
			end
			if type(props.on_close) == "function" then
				pcall(props.on_close)
			elseif type(client.close_deck) == "function" then
				pcall(client.close_deck)
			end
		end

		local function open_chat_and_close(chat_id: string)
			pcall(zeron.open, { session = chat_id })
			close_deck()
		end

		local function open_inspector_and_close(captain_id: string)
			client.open_inspector(panel, captain_id)
			close_deck()
		end

		local function close_panel()
			sw_att_hover:set(false)
			st_att_hover:set(false)
			active_panel:set("none")
		end

		local function toggle_digest(cid: string)
			expanded_digests[cid] = not expanded_digests[cid]
			expand_rev:set(expand_rev:peek() + 1)
		end

		local function toggle_rules(cid: string)
			expanded_rules[cid] = not expanded_rules[cid]
			expand_rev:set(expand_rev:peek() + 1)
		end

		local function captain_count(): number
			local s = client.state:get()
			local n = 0
			for _ in (s and s.captains or {}) do
				n += 1
			end
			return n
		end

		local function worker_count(): number
			local s = client.state:get()
			local n = 0
			for _ in (s and s.workers or {}) do
				n += 1
			end
			return n
		end

		local function unassigned_chat_count(): number
			local s = client.state:get() or {}
			local caps = s.captains or {}
			local workers = s.workers or {}
			local n = 0
			for id in zeron.sessions() do
				if not caps[id] and not workers[id] then
					n += 1
				end
			end
			return n
		end

		local function event_count(): number
			local s = client.state:get()
			return if s and type(s.events) == "table" then #s.events else 0
		end

		local function open_spawn_for(cap: any)
			sw_captain_id:set(cap.chat_id)
			sw_captain_name:set(cap.name or "Captain")
			sw_role:set("builder")
			sw_task:set("")
			sw_prompt:set("")
			if trim(sw_project:peek()) == "" then
				sw_project:set(wf_project:peek())
			end
			spawn_attachments:set({})
			sw_att_hover:set(false)
			sw_att_open:set(false)
			sw_att_path:set("")
			sw_enable_handoff:set(false)
			active_panel:set("spawn")
		end

		local function open_edit_for(cap: any)
			ec_chat_id:set(cap.chat_id)
			ec_name:set(cap.name or "Captain")
			ec_mission:set(cap.mission or "")
			ec_rules:set(cap.rules or "")
			ec_digest:set(cap.digest or "")
			ec_auto_report:set(cap.auto_report ~= false)
			ec_sched_mins:set(if cap.schedule_mins and cap.schedule_mins > 0 then tostring(cap.schedule_mins) else "")
			ec_sched_prompt:set(cap.schedule_prompt or "")
			active_panel:set("edit")
		end

		local function open_attach_for(chat_id: string, title: string, preselected_captain_id: string?)
			at_chat_id:set(chat_id)
			at_chat_title:set(title)
			at_task:set(title)
			at_role:set("worker")
			if preselected_captain_id and preselected_captain_id ~= "" then
				at_captain_id:set(preselected_captain_id)
			else
				local opts = S.captain_picker_options(false)
				at_captain_id:set(if #opts > 0 then opts[1].value else "")
			end
			active_panel:set("attach")
		end

		local function open_attach_from_captain(cap: any)
			local chat_opts = S.unassigned_chat_options()
			local first_chat = if #chat_opts > 0 then chat_opts[1].value else ""
			local first_label = if #chat_opts > 0 and first_chat ~= "" then chat_opts[1].label else "Attached chat"
			open_attach_for(first_chat, first_label, cap.chat_id)
		end

		local function open_steer_for(w: any, captain_name: string)
			local title = trim(w.task)
			if title == "" then
				title = client.session_title(w.chat_id)
			end
			st_chat_id:set(w.chat_id)
			st_worker_title:set(title)
			st_worker_role:set(w.role or "worker")
			st_captain_name:set(captain_name)
			st_status:set(w.status or "idle")
			st_text:set("")
			steer_attachments:set({})
			st_att_hover:set(false)
			st_att_open:set(false)
			st_att_path:set("")
			active_panel:set("steer")
		end

		local function open_delete_for(cap: any, crew_total: number)
			local cap_name = trim(cap.name)
			if cap_name == "" then
				cap_name = client.session_title(cap.chat_id)
			end
			del_chat_id:set(cap.chat_id)
			del_name:set(cap_name)
			del_crew_count:set(crew_total)
			active_panel:set("delete")
		end

		local function open_clear_all()
			clear_events_opt:set(true)
			active_panel:set("clear_all")
		end

		local function submit_composer()
			if wf_busy:peek() then
				return
			end
			local mode = wf_preset:peek()
			local task = trim(wf_task:peek())
			local custom_title = trim(wf_captain_name:peek())
			if task == "" then
				if mode == "captain" and custom_title ~= "" then
					task = custom_title
				else
					zeron.toast("Enter a mission or task description first")
					return
				end
			end

			wf_busy:set(true)
			local p_custom = trim(wf_primary_custom:peek())
			local s_custom = trim(wf_secondary_custom:peek())
			local primary_h = if p_custom ~= "" then p_custom else wf_primary_harness:peek()
			local secondary_h = if s_custom ~= "" then s_custom else wf_secondary_harness:peek()
			local primary_m = trim(wf_primary_model:peek())
			local secondary_m = trim(wf_secondary_model:peek())
			local primary_e = trim(wf_primary_effort:peek())
			local secondary_e = trim(wf_secondary_effort:peek())
			local target_cap = trim(wf_captain_id:peek())
			local atts = S.attachment_paths(launch_attachments)

			local function clear_launch_draft()
				wf_task:set("")
				wf_subtasks:set("")
				wf_captain_name:set("")
				wf_rules:set("")
				launch_attachments:set({})
				launch_att_hover:set(false)
				launch_att_open:set(false)
				launch_att_path:set("")
			end

			if mode == "captain" then
				local cap_name = if custom_title ~= "" then custom_title else string.sub(task, 1, 36)
				client.call("create_captain", {
					name = cap_name,
					mission = task,
					rules = wf_rules:peek(),
					prompt = task,
					harness = primary_h,
					model = primary_m,
					effort = if primary_e ~= "" then primary_e else nil,
					project = wf_project:peek(),
					auto_report = wf_auto_report:peek(),
					attachments = atts,
				}):after(function(cap: any)
					wf_busy:set(false)
					clear_launch_draft()
					active_tab:set("fleet")
					zeron.toast(zeron.s("toast.captain_created"))
					if cap and cap.chat_id and panel then
						client.open_inspector(panel, cap.chat_id)
					end
				end, function()
					wf_busy:set(false)
				end)
				return
			end

			client.call("launch_workflow", {
				preset = mode,
				captain_id = target_cap,
				virtual_captain = target_cap == "",
				captain_name = if custom_title ~= "" then custom_title else nil,
				project = wf_project:peek(),
				primary_harness = primary_h,
				primary_model = primary_m,
				primary_effort = if primary_e ~= "" then primary_e else nil,
				secondary_harness = secondary_h,
				secondary_model = secondary_m,
				secondary_effort = if secondary_e ~= "" then secondary_e else nil,
				task = task,
				subtasks = wf_subtasks:peek(),
				rules = wf_rules:peek(),
				auto_report = wf_auto_report:peek(),
				attachments = atts,
			}):after(function(res: any)
				wf_busy:set(false)
				clear_launch_draft()
				active_tab:set("fleet")
				zeron.toast(zeron.s("toast.workflow_launched"))
				if res and res.captain_id and panel then
					client.open_inspector(panel, res.captain_id)
				end
			end, function()
				wf_busy:set(false)
			end)
		end

		local function submit_edit_captain()
			if ec_busy:peek() then
				return
			end
			local cid = trim(ec_chat_id:peek())
			if cid == "" then
				return
			end
			ec_busy:set(true)
			local mins = tonumber(ec_sched_mins:peek()) or 0
			client.call("update_captain", {
				chat_id = cid,
				name = ec_name:peek(),
				mission = ec_mission:peek(),
				rules = ec_rules:peek(),
				digest = ec_digest:peek(),
				auto_report = ec_auto_report:peek(),
				schedule_mins = mins,
				schedule_prompt = ec_sched_prompt:peek(),
			}):after(function()
				ec_busy:set(false)
				active_panel:set("none")
				zeron.toast(zeron.s("toast.saved"))
			end, function()
				ec_busy:set(false)
			end)
		end

		local function submit_spawn_worker()
			if sw_busy:peek() then
				return
			end
			local prompt = trim(sw_prompt:peek())
			if prompt == "" then
				zeron.toast("Enter a prompt for the worker")
				return
			end
			sw_busy:set(true)
			local custom = trim(sw_custom_harness:peek())
			local harness = if custom ~= "" then custom else sw_harness:peek()
			local eff = trim(sw_effort:peek())
			local handoff: any = nil
			if sw_enable_handoff:peek() then
				handoff = {
					role = sw_handoff_role:peek(),
					harness = sw_handoff_harness:peek(),
					prompt_template = sw_handoff_prompt:peek(),
				}
			end
			client.call("spawn_worker", {
				captain_id = sw_captain_id:peek(),
				role = sw_role:peek(),
				task = sw_task:peek(),
				prompt = prompt,
				harness = harness,
				model = trim(sw_model:peek()),
				effort = if eff ~= "" then eff else nil,
				project = sw_project:peek(),
				handoff = handoff,
				attachments = S.attachment_paths(spawn_attachments),
			}):after(function()
				sw_busy:set(false)
				active_panel:set("none")
				sw_task:set("")
				sw_prompt:set("")
				spawn_attachments:set({})
				sw_att_hover:set(false)
				sw_att_open:set(false)
				sw_att_path:set("")
				zeron.toast(zeron.s("toast.worker_spawned"))
			end, function()
				sw_busy:set(false)
			end)
		end

		local function submit_attach()
			if at_busy:peek() then
				return
			end
			local cid = trim(at_captain_id:peek())
			local wchat = trim(at_chat_id:peek())
			if cid == "" then
				zeron.toast("Choose a Captain first")
				return
			end
			if wchat == "" then
				zeron.toast("Choose an unassigned chat to attach")
				return
			end
			at_busy:set(true)
			client.call("attach_worker", {
				captain_id = cid,
				worker_chat = wchat,
				role = at_role:peek(),
				task = at_task:peek(),
			}):after(function()
				at_busy:set(false)
				active_panel:set("none")
				zeron.toast(zeron.s("toast.worker_attached"))
			end, function()
				at_busy:set(false)
			end)
		end

		local function submit_steer(mode: string)
			if st_busy:peek() then
				return
			end
			local cid = trim(st_chat_id:peek())
			local txt = trim(st_text:peek())
			if cid == "" or txt == "" then
				zeron.toast("Enter a message for this worker")
				return
			end
			st_busy:set(true)
			client.call("message_chat", {
				chat_id = cid,
				text = txt,
				mode = mode,
				attachments = S.attachment_paths(steer_attachments),
			}):after(function()
				st_busy:set(false)
				st_text:set("")
				steer_attachments:set({})
				st_att_hover:set(false)
				st_att_open:set(false)
				st_att_path:set("")
				active_panel:set("none")
				zeron.toast(zeron.s("toast.message_sent"))
			end, function()
				st_busy:set(false)
			end)
		end

		local function submit_delete_captain()
			if del_busy:peek() then
				return
			end
			local cid = trim(del_chat_id:peek())
			if cid == "" then
				return
			end
			local name = del_name:peek()
			del_busy:set(true)
			client.call("remove_captain", { chat_id = cid }):after(function()
				del_busy:set(false)
				active_panel:set("none")
				zeron.toast(`Demoted {name}`)
			end, function()
				del_busy:set(false)
			end)
		end

		local function submit_clear_all()
			if clear_all_busy:peek() then
				return
			end
			clear_all_busy:set(true)
			local inc_events = clear_events_opt:peek() == true
			local p = if type(client.clear_all) == "function"
				then client.clear_all(inc_events)
				else client.call("clear_all", { include_events = inc_events })
			local function finish_ok()
				clear_all_busy:set(false)
				query:set("")
				active_panel:set("none")
				active_tab:set("fleet")
				zeron.toast(zeron.s("toast.cleared_all"))
			end
			if p and type(p.after) == "function" then
				p:after(finish_ok, function()
					clear_all_busy:set(false)
				end)
			else
				finish_ok()
			end
		end

		local function handle_key_event(ev: any): boolean?
			if type(ev) ~= "table" then
				return nil
			end
			if ev.key == "Escape" then
				if active_panel:peek() ~= "none" then
					close_panel()
					return true
				elseif can_close_deck() then
					close_deck()
					return true
				end
				return nil
			end
			if (ev.ctrl or ev.cmd or ev.meta) and ev.key == "Enter" then
				local p = active_panel:peek()
				if p == "none" and active_tab:peek() == "launch" then
					submit_composer()
					return true
				elseif p == "steer" then
					submit_steer("steer")
					return true
				elseif p == "spawn" then
					submit_spawn_worker()
					return true
				end
			end
			return nil
		end

		local function matches_query(cap: any, crew: { any }, q: string): boolean
			if q == "" then
				return true
			end
			local needle = string.lower(q)
			local hay = string.lower(`{cap.name or ""} {cap.mission or ""} {cap.harness or ""} {cap.model or ""}`)
			if string.find(hay, needle, 1, true) then
				return true
			end
			for _, w in crew do
				local wh = string.lower(`{w.role or ""} {w.task or ""} {w.harness or ""} {w.model or ""} {w.status or ""}`)
				if string.find(wh, needle, 1, true) then
					return true
				end
			end
			return false
		end

		-- ── Fleet Tab ─────────────────────────────────────────────────────
		local function build_fleet(): Node
			return ui.column {
				w_full = true,
				gap = "$space.2",

				-- Fleet filter & bulk action bar
				ui.show(function(): boolean
					return captain_count() > 0 or worker_count() > 0
				end, ui.row {
					w_full = true,
					shrink = 0,
					items = "center",
					justify = "between",
					gap = "$space.2",
					ui.show(function(): boolean
						return captain_count() > 1
					end, ui.div {
						grow = 1,
						min_w = 0,
						p = "$space.1",
						bg = "$zeron.menu.solid",
						rounded = "$radius.md",
						border = 1,
						border_color = "$border.strong",
						SearchField {
							value = query,
							placeholder = zeron.s("deck.search_placeholder"),
							name = zeron.s("deck.search_placeholder"),
							size = "sm",
							quiet = true,
							w_full = true,
						},
					}),
					ui.show(function(): boolean
						return captain_count() <= 1
					end, ui.text {
						function(): string
							local c = captain_count()
							local w = worker_count()
							local cw = if c == 1 then zeron.s("deck.stats.captain_singular") else zeron.s("deck.stats.captains")
							return `{c} {cw} · {w} {zeron.s("deck.stats.workers")}`
						end,
						grow = 1,
						min_w = 0,
						truncate = true,
						text_size = "$font.size.xs",
						color = "$text.tertiary",
						tabular = true,
					}),
					Button {
						size = "xs",
						tone = "danger",
						on_click = open_clear_all,
						Icon { name = "trash-bin-minimalistic", size = 11 },
						zeron.s("deck.fleet.clear_all"),
					},
				}),

				-- Permissions & Needs You Alert Card
				ui.show(function(): boolean
					return #S.collect_attention_items() > 0
				end, ui.presence(function(): string
					local s = client.state:get()
					local items = S.collect_attention_items()
					if #items == 0 then
						return ""
					end
					local parts: { string } = { tostring(s and s.rev or 0) }
					for _, it in items do
						table.insert(
							parts,
							`{tostring(it.kind or "")}:{tostring(it.id or "")}:{tostring(it.chat_id or "")}:{tostring(it.status or "")}:{tostring(it.title or "")}:{tostring(it.detail or "")}`
						)
					end
					return "att:" .. table.concat(parts, "|")
				end, function(key: string): Node
					if key == "" then
						return ui.div {}
					end
					local items = S.collect_attention_items()
					local att_rows: { Node } = {}
					for idx, item in items do
						local is_awaiting = item.kind == "awaiting_input"
							or (item.kind ~= "needs_you" and item.kind ~= "escalation" and item.status == "awaiting_input")
						local is_needs_you = item.kind == "needs_you" or item.kind == "escalation"
						local role_label = if trim(item.role) ~= "" then trim(item.role) else "worker"
						local cap_label = if trim(item.captain_name) ~= "" then trim(item.captain_name) else "Captain"
						local item_chat = trim(item.chat_id)
						local cap_id = trim(item.captain_id)
						local resolve_id = trim(item.item_id or item.id)

						local reason_label = if is_awaiting
							then zeron.s("deck.attention.awaiting_input")
							elseif item.status == "limited" then zeron.s("deck.attention.limited")
							elseif item.status == "errored" then zeron.s("deck.attention.errored")
							else zeron.s("deck.attention.awaiting_input")

						local raw_title = trim(item.title)
						local raw_detail = trim(item.detail)
						local row_title: string
						local detail: string
						if is_awaiting then
							row_title = zeron.s("deck.attention.permission_role", { role = role_label })
							if raw_title ~= "" and raw_detail ~= "" and raw_title ~= raw_detail then
								detail = `{raw_title} — {raw_detail}`
							elseif raw_detail ~= "" then
								detail = raw_detail
							elseif raw_title ~= "" then
								detail = raw_title
							else
								detail = reason_label
							end
						else
							row_title = if raw_title ~= "" then raw_title else reason_label
							detail = if raw_detail ~= "" then raw_detail else reason_label
						end

						local icon_kind: any = if is_awaiting or is_needs_you
							then "input"
							elseif type(client.status_kind) == "function" then client.status_kind(item.status)
							else "input"

						if idx > 1 then
							table.insert(att_rows, divider())
						end

						local actions: Node
						if is_awaiting then
							actions = ui.row {
								shrink = 0,
								items = "center",
								gap = "$space.1",
								Button {
									size = "xs",
									tone = "primary",
									on_click = function()
										S.handle_permission_decision(item_chat, "allow", item.request, open_chat_and_close)
									end,
									zeron.s("deck.attention.allow"),
								},
								Button {
									size = "xs",
									tone = "danger",
									on_click = function()
										S.handle_permission_decision(item_chat, "deny", item.request, open_chat_and_close)
									end,
									zeron.s("deck.attention.deny"),
								},
								Button {
									size = "xs",
									tone = "ghost",
									on_click = function()
										if item_chat ~= "" then
											open_chat_and_close(item_chat)
										end
									end,
									zeron.s("deck.attention.open_chat"),
								},
							}
						else
							actions = ui.row {
								shrink = 0,
								items = "center",
								gap = "$space.1",
								Button {
									size = "xs",
									tone = "primary",
									on_click = function()
										if item_chat ~= "" then
											open_chat_and_close(item_chat)
										end
									end,
									zeron.s("deck.attention.open_chat"),
								},
								if is_needs_you and resolve_id ~= "" and cap_id ~= ""
									then Button {
										size = "xs",
										tone = "ghost",
										on_click = function()
											client.call("resolve_attention", {
												captain_id = cap_id,
												item_id = resolve_id,
											})
										end,
										zeron.s("deck.attention.resolve"),
									}
									else nil,
							}
						end

						table.insert(
							att_rows,
							ui.row {
								w_full = true,
								py = "$space.1",
								items = "center",
								justify = "between",
								gap = "$space.2",
								ui.column {
									grow = 1,
									min_w = 0,
									gap = 2,
									tooltip = detail,
									ui.row {
										w_full = true,
										items = "center",
										gap = "$space.2",
										Status.StatusIcon { kind = icon_kind, size = 14 },
										ui.text {
											row_title,
											grow = 1,
											min_w = 0,
											truncate = true,
											text_size = "$font.size.xs",
											weight = "$font.weight.semibold",
											color = "$text.primary",
										},
										Badge.Badge { cap_label, tone = "warning", size = "sm" },
										if not is_awaiting
											then Badge.Badge { role_label, tone = "neutral", size = "sm" }
											else nil,
									},
									ui.text {
										detail,
										w_full = true,
										pl = 22,
										truncate = true,
										text_size = "$font.size.xs",
										color = "$text.secondary",
									},
								},
								actions,
							}
						)
					end
					return ui.column {
						w_full = true,
						bg = "$zeron.menu.solid",
						rounded = "$radius.lg",
						border = 1,
						border_color = "$warning",
						px = "$space.3",
						py = "$space.2",
						gap = "$space.1",
						ui.row {
							w_full = true,
							items = "center",
							gap = "$space.2",
							ui.div { w = 6, h = 6, rounded = "$radius.full", bg = "$warning", shrink = 0 },
							ui.text {
								`{zeron.s("deck.attention.title")} ({#items})`,
								text_size = "$font.size.xs",
								weight = "$font.weight.semibold",
								color = "$warning",
								tabular = true,
							},
						},
						table.unpack(att_rows),
					}
				end, { w_full = true })),

				-- Captain Cards List
				ui.presence(function(): string
					local s = client.state:get()
					return `fleet:{s and s.rev or 0}:{query:get()}:{expand_rev:get()}`
				end, function(): Node
					local s = client.state:peek() or {}
					local q = trim(query:peek())
					local caps: { any } = {}
					for _, cap in (s.captains or {}) do
						table.insert(caps, cap)
					end
					table.sort(caps, function(a: any, b: any): boolean
						return (a.updated_at or 0) > (b.updated_at or 0)
					end)

					local sections: { Node } = {}
					for _, cap in caps do
						local crew = client.crew_of(cap.chat_id)
						if not matches_query(cap, crew, q) then
							continue
						end
						local sum = S.safe_crew_summary(cap.chat_id, crew, cap)
						local has_attention = sum.attention > 0
						local is_virtual = cap.virtual == true
						local cap_name = trim(cap.name)
						if cap_name == "" then
							cap_name = client.session_title(cap.chat_id)
						end
						local cap_mission = trim(cap.mission)
						local show_mission = cap_mission ~= "" and cap_mission ~= cap_name
						local mission_preview = if show_mission then (collapse_preview(cap_mission, 160)) else ""

						local meta_parts: { string } = {}
						local hm = S.format_harness_model(cap.harness, cap.model)
						if hm ~= "" then
							table.insert(meta_parts, hm)
						end
						if cap.status and cap.status ~= "" and cap.status ~= "idle" then
							table.insert(meta_parts, compact_status_label(cap.status))
						end
						local cap_age = format_age(cap.updated_at)
						if cap_age ~= "" then
							table.insert(meta_parts, cap_age)
						end
						local meta_line = table.concat(meta_parts, " · ")
						local has_schedule = cap.schedule_mins and cap.schedule_mins >= 5
						local cap_digest = trim(cap.digest)
						local cap_rules = trim(cap.rules)

						local crew_section: Node
						if #crew == 0 then
							crew_section = ui.row {
								w_full = true,
								items = "center",
								justify = "between",
								gap = "$space.2",
								ui.row {
									grow = 1,
									min_w = 0,
									items = "center",
									gap = "$space.2",
									Icon { name = "bot", size = 13, color = "$text.tertiary" },
									ui.text {
										zeron.s("deck.fleet.no_crew"),
										grow = 1,
										min_w = 0,
										truncate = true,
										text_size = "$font.size.xs",
										color = "$text.tertiary",
									},
								},
								Button {
									size = "xs",
									tone = "secondary",
									on_click = function()
										open_spawn_for(cap)
									end,
									Icon { name = "plus", size = 11 },
									zeron.s("deck.fleet.spawn_worker"),
								},
							}
						else
							local worker_rows: { Node } = {}
							for idx, w in crew do
								local w_title = trim(w.task)
								if w_title == "" then
									w_title = client.session_title(w.chat_id)
								end
								local w_meta_parts: { string } = {}
								local w_hm = S.format_harness_model(w.harness, w.model)
								if w_hm ~= "" then
									table.insert(w_meta_parts, w_hm)
								end
								local w_age = format_age(w.updated_at)
								if w_age ~= "" then
									table.insert(w_meta_parts, w_age)
								end
								local w_meta = table.concat(w_meta_parts, " · ")
								local w_err = trim(w.last_error)
								local w_reply_preview = ""
								if w_err == "" and trim(w.last_reply) ~= "" then
									w_reply_preview = (collapse_preview(w.last_reply, 120))
								end

								if idx > 1 then
									table.insert(worker_rows, divider())
								end
								table.insert(
									worker_rows,
									ui.column {
										w_full = true,
										py = "$space.1",
										gap = 3,

										-- Worker Line 1: [StatusIcon] Title | [StatusBadge] [Stop/Retry] [Steer] [Open] [Detach]
										ui.row {
											w_full = true,
											items = "center",
											justify = "between",
											gap = "$space.2",
											ui.row {
												grow = 1,
												min_w = 0,
												items = "center",
												gap = "$space.2",
												Status.StatusIcon { kind = client.status_kind(w.status) :: any, size = 13 },
												ui.text {
													w_title,
													grow = 1,
													min_w = 0,
													truncate = true,
													weight = "$font.weight.medium",
													text_size = "$font.size.xs",
													color = "$text.primary",
												},
											},
											ui.row {
												shrink = 0,
												items = "center",
												gap = "$space.1",
												Badge.Badge {
													compact_status_label(w.status),
													tone = client.status_tone(w.status),
													size = "sm",
													dot = w.status == "running" or w.status == "awaiting_input",
												},
												if w.status == "running"
													then IconButton {
														icon = "close-circle",
														size = "sm",
														tone = "danger",
														label = zeron.s("deck.fleet.stop_worker"),
														on_click = function()
															if worker_busy_map[w.chat_id] then
																return
															end
															worker_busy_map[w.chat_id] = true
															client.call("stop_worker", { worker_chat = w.chat_id }):after(function()
																worker_busy_map[w.chat_id] = nil
																zeron.toast(zeron.s("toast.worker_stopped"))
															end, function()
																worker_busy_map[w.chat_id] = nil
															end)
														end,
													}
													elseif w.status == "errored" or w.status == "limited"
													then IconButton {
														icon = "refresh",
														size = "sm",
														tone = "quiet",
														label = zeron.s("deck.fleet.retry_worker"),
														on_click = function()
															if worker_busy_map[w.chat_id] then
																return
															end
															worker_busy_map[w.chat_id] = true
															client.call("retry_worker", { worker_chat = w.chat_id }):after(function()
																worker_busy_map[w.chat_id] = nil
																zeron.toast(zeron.s("toast.worker_retried"))
															end, function()
																worker_busy_map[w.chat_id] = nil
															end)
														end,
													}
													else nil,
												IconButton {
													icon = "chat-round-line",
													size = "sm",
													tone = "quiet",
													label = zeron.s("deck.fleet.steer"),
													on_click = function()
														open_steer_for(w, cap_name)
													end,
												},
												IconButton {
													icon = "arrow-up-right",
													size = "sm",
													tone = "quiet",
													label = "Open worker chat",
													on_click = function()
														open_chat_and_close(w.chat_id)
													end,
												},
												IconButton {
													icon = "close",
													size = "sm",
													tone = "danger",
													label = zeron.s("deck.fleet.detach"),
													on_click = function()
														client.call("detach_worker", { worker_chat = w.chat_id }):after(function()
															zeron.toast(zeron.s("toast.worker_detached"))
														end, function() end)
													end,
												},
											},
										},

										-- Worker Line 2: Role pill + handoff + `{harness} · {model} · {age}`
										ui.row {
											w_full = true,
											items = "center",
											gap = "$space.2",
											pl = 20,
											ui.row {
												shrink = 0,
												h = 16,
												px = "$space.1",
												rounded = "$radius.sm",
												bg = "$zeron.primary.bg",
												color = "$zeron.primary.text",
												items = "center",
												justify = "center",
												ui.text {
													w.role or "worker",
													color = "$zeron.primary.text",
													text_size = "$font.size.xs",
													weight = "$font.weight.medium",
												},
											},
											if w.next_stage
												then Badge.Badge {
													`→ {w.next_stage.role or "reviewer"}`,
													tone = "info",
													size = "sm",
												}
												else nil,
											if w_meta ~= ""
												then ui.text {
													w_meta,
													grow = 1,
													min_w = 0,
													truncate = true,
													color = "$text.tertiary",
													text_size = "$font.size.xs",
												}
												else nil,
										},

										-- Optional error well or 1-line reply preview
										if w_err ~= ""
											then ui.div {
												w_full = true,
												pl = 20,
												ui.div {
													w_full = true,
													bg = "$zeron.window",
													rounded = "$radius.sm",
													px = "$space.2",
													py = "$space.1",
													border = 1,
													border_color = "$border.subtle",
													ui.text {
														w_err,
														w_full = true,
														text_size = "$font.size.xs",
														color = "$danger",
														wrap = true,
													},
												},
											}
											elseif w_reply_preview ~= ""
											then ui.div {
												w_full = true,
												pl = 20,
												ui.text {
													w_reply_preview,
													w_full = true,
													truncate = true,
													text_size = "$font.size.xs",
													color = "$text.tertiary",
												},
											}
											else nil,
									}
								)
							end

							crew_section = ui.row {
								w_full = true,
								gap = "$space.2",
								ui.div {
									w = 2,
									self = "stretch",
									rounded = "$radius.full",
									bg = "$border.strong",
									shrink = 0,
								},
								ui.column {
									grow = 1,
									min_w = 0,
									gap = "$space.1",
									table.unpack(worker_rows),
								},
							}
						end

						table.insert(
							sections,
							ui.column {
								w_full = true,
								bg = "$zeron.menu.solid",
								rounded = "$radius.lg",
								border = 1,
								border_color = if has_attention then "$warning" else "$border.strong",
								p = "$space.3",
								gap = "$space.2",

								-- Header Row 1: Status + Name + Badges | Actions
								ui.row {
									w_full = true,
									items = "center",
									justify = "between",
									gap = "$space.2",
									ui.row {
										grow = 1,
										min_w = 0,
										items = "center",
										gap = "$space.2",
										Status.StatusIcon { kind = client.status_kind(cap.status) :: any, size = 14 },
										ui.text {
											cap_name,
											weight = "$font.weight.semibold",
											text_size = "$font.size.sm",
											color = "$text.primary",
											truncate = true,
											min_w = 0,
											shrink = 1,
										},
										Badge.Badge { zeron.s("badges.captain"), tone = "accent", size = "sm" },
										if is_virtual
											then Badge.Badge { zeron.s("deck.fleet.virtual_badge"), tone = "info", size = "sm" }
											else nil,
										Badge.Badge {
											if sum.running > 0
												then `{sum.total} crew · {sum.running} active`
												else `{sum.total} crew`,
											tone = "neutral",
											size = "sm",
											dot = sum.running > 0,
											tabular = true,
										},
										if has_attention
											then Badge.Badge {
												`{sum.attention} needs you`,
												tone = "warning",
												size = "sm",
												dot = true,
												tabular = true,
											}
											else nil,
									},
									ui.row {
										shrink = 0,
										items = "center",
										gap = "$space.1",
										Button {
											size = "xs",
											tone = "primary",
											on_click = function()
												open_spawn_for(cap)
											end,
											Icon { name = "plus", size = 11 },
											zeron.s("deck.fleet.spawn_worker"),
										},
										IconButton {
											icon = "git-branch",
											size = "sm",
											tone = "quiet",
											label = zeron.s("deck.fleet.attach_chat"),
											on_click = function()
												open_attach_from_captain(cap)
											end,
										},
										IconButton {
											icon = "split-columns",
											size = "sm",
											tone = "quiet",
											label = zeron.s("deck.fleet.inspector"),
											on_click = function()
												open_inspector_and_close(cap.chat_id)
											end,
										},
										if is_virtual
											then Button {
												size = "xs",
												tone = "secondary",
												tooltip = zeron.s("deck.fleet.synthesize_tooltip"),
												on_click = function()
													if synthesizing_caps[cap.chat_id] then
														return
													end
													synthesizing_caps[cap.chat_id] = true
													client.call("materialize_captain", { captain_id = cap.chat_id }):after(function(res: any)
														synthesizing_caps[cap.chat_id] = nil
														zeron.toast(zeron.s("toast.captain_synthesized"))
														if type(res) == "table" and type(res.chat_id) == "string" and res.chat_id ~= "" then
															open_chat_and_close(res.chat_id)
														end
													end, function()
														synthesizing_caps[cap.chat_id] = nil
													end)
												end,
												Icon { name = "chat-add", size = 11 },
												zeron.s("deck.fleet.synthesize"),
											}
											else IconButton {
												icon = "arrow-up-right",
												size = "sm",
												tone = "quiet",
												label = zeron.s("deck.fleet.open_chat"),
												on_click = function()
													open_chat_and_close(cap.chat_id)
												end,
											},
										IconButton {
											icon = "pen",
											size = "sm",
											tone = "quiet",
											label = zeron.s("deck.fleet.edit"),
											on_click = function()
												open_edit_for(cap)
											end,
										},
										IconButton {
											icon = "trash-bin-minimalistic",
											size = "sm",
											tone = "danger",
											label = zeron.s("deck.fleet.remove"),
											on_click = function()
												open_delete_for(cap, sum.total)
											end,
										},
									},
								},

								-- Header Row 2: Muted metadata + optional schedule
								if meta_line ~= "" or has_schedule
									then ui.row {
										w_full = true,
										items = "center",
										gap = "$space.2",
										if meta_line ~= ""
											then ui.text {
												meta_line,
												grow = 1,
												min_w = 0,
												truncate = true,
												color = "$text.tertiary",
												text_size = "$font.size.xs",
											}
											else nil,
										if has_schedule
											then Badge.Badge {
												`Every {cap.schedule_mins}m`,
												tone = "info",
												size = "sm",
												icon = "clock-circle",
											}
											else nil,
									}
									else nil,

								if show_mission
									then ui.text {
										mission_preview,
										w_full = true,
										truncate = true,
										color = "$text.secondary",
										text_size = "$font.size.xs",
									}
									else nil,

								if cap_digest ~= ""
									then S.build_collapsible_well(
										zeron.s("deck.fleet.digest_label"),
										"$accent",
										cap_digest,
										expanded_digests[cap.chat_id] == true,
										function()
											toggle_digest(cap.chat_id)
										end
									)
									else nil,

								if cap_rules ~= ""
									then S.build_collapsible_well(
										zeron.s("deck.fleet.rules_label"),
										"$text.secondary",
										cap_rules,
										expanded_rules[cap.chat_id] == true,
										function()
											toggle_rules(cap.chat_id)
										end
									)
									else nil,

								divider(),
								crew_section,
							}
						)
					end

					if #sections == 0 then
						return ui.column {
							w_full = true,
							bg = "$zeron.menu.solid",
							rounded = "$radius.lg",
							border = 1,
							border_color = "$border.strong",
							py = "$space.4",
							px = "$space.3",
							EmptyState {
								size = "sm",
								icon = "users-group-rounded",
								title = if q ~= "" then `No match for "{q}"` else zeron.s("deck.fleet.empty_title"),
								body = zeron.s("deck.fleet.empty_body"),
								action = {
									label = zeron.s("deck.fleet.new_mission"),
									icon = "action-play",
									on_click = function()
										active_tab:set("launch")
									end,
								},
								secondary = {
									label = zeron.s("deck.tabs.chats"),
									icon = "chat-round-line",
									on_click = function()
										active_tab:set("chats")
									end,
								},
							},
						}
					end

					return ui.column { w_full = true, gap = "$space.2", table.unpack(sections) }
				end, { w_full = true }),
			}
		end

		-- ── Chats Tab ─────────────────────────────────────────────────────
		local function build_chats(): Node
			return ui.presence(function(): string
				local s = client.state:get()
				local count = 0
				for _ in zeron.sessions() do
					count += 1
				end
				return `chats:{s and s.rev or 0}:{count}`
			end, function(): Node
				local s = client.state:peek() or {}
				local caps = s.captains or {}
				local workers = s.workers or {}
				local has_captains = next(caps) ~= nil

				local list: { any } = {}
				for id, sess in zeron.sessions() do
					if not caps[id] and not workers[id] then
						table.insert(list, { id = id, sess = sess })
					end
				end
				table.sort(list, function(a: any, b: any): boolean
					return (a.sess.updated or 0) > (b.sess.updated or 0)
				end)

				if #list == 0 then
					return ui.column {
						w_full = true,
						bg = "$zeron.menu.solid",
						rounded = "$radius.lg",
						border = 1,
						border_color = "$border.strong",
						py = "$space.4",
						px = "$space.3",
						EmptyState {
							size = "sm",
							icon = "chat-round-line",
							title = zeron.s("deck.chats.empty_title"),
							body = zeron.s("deck.chats.empty_body"),
						},
					}
				end

				local rows: { Node } = {}
				for i, entry in list do
					if i > 40 then
						break
					end
					local sid = entry.id
					local sess = entry.sess
					local title = if type(sess.title) == "string" and sess.title ~= ""
						then sess.title
						else string.sub(sid, 1, 8)
					local age = format_age(sess.updated)
					local sub = if sess.branch and sess.branch ~= ""
						then (if age ~= "" then `{sess.branch} · {age}` else sess.branch)
						else age

					if i > 1 then
						table.insert(rows, divider())
					end
					table.insert(
						rows,
						ui.row {
							w_full = true,
							px = "$space.3",
							py = "$space.2",
							items = "center",
							justify = "between",
							gap = "$space.2",
							ui.row {
								grow = 1,
								min_w = 0,
								items = "center",
								gap = "$space.2",
								Icon { name = "chat-round-line", size = 13, color = "$text.tertiary" },
								ui.column {
									grow = 1,
									min_w = 0,
									gap = 0,
									ui.text {
										title,
										w_full = true,
										truncate = true,
										text_size = "$font.size.xs",
										weight = "$font.weight.medium",
										color = "$text.primary",
									},
									if sub ~= ""
										then ui.text {
											sub,
											w_full = true,
											truncate = true,
											text_size = "$font.size.xs",
											color = "$text.tertiary",
										}
										else nil,
								},
							},
							ui.row {
								shrink = 0,
								items = "center",
								gap = "$space.1",
								Button {
									size = "xs",
									tone = "primary",
									on_click = function()
										client.call("promote_captain", { chat_id = sid, name = title }):after(function()
											zeron.toast(zeron.s("toast.promoted"))
											active_tab:set("fleet")
										end, function() end)
									end,
									Icon { name = "star", size = 11 },
									zeron.s("deck.chats.promote_short"),
								},
								if has_captains
									then Button {
										size = "xs",
										tone = "secondary",
										on_click = function()
											open_attach_for(sid, title, nil)
										end,
										Icon { name = "git-branch", size = 11 },
										zeron.s("deck.chats.attach_short"),
									}
									else nil,
								IconButton {
									icon = "arrow-up-right",
									size = "sm",
									tone = "quiet",
									label = "Open chat",
									on_click = function()
										open_chat_and_close(sid)
									end,
								},
							},
						}
					)
				end

				return ui.column {
					w_full = true,
					gap = "$space.2",
					ui.text {
						zeron.s("deck.chats.subtitle"),
						text_size = "$font.size.xs",
						color = "$text.tertiary",
					},
					ui.column {
						w_full = true,
						bg = "$zeron.menu.solid",
						rounded = "$radius.lg",
						border = 1,
						border_color = "$border.strong",
						overflow = "hidden",
						table.unpack(rows),
					},
				}
			end, { w_full = true })
		end

		-- ── Activity Tab ──────────────────────────────────────────────────
		local function build_activity(): Node
			return ui.presence(function(): string
				local s = client.state:get()
				return `act:{s and s.rev or 0}`
			end, function(): Node
				local s = client.state:peek() or {}
				local events = s.events or {}
				if #events == 0 then
					return ui.column {
						w_full = true,
						bg = "$zeron.menu.solid",
						rounded = "$radius.lg",
						border = 1,
						border_color = "$border.strong",
						py = "$space.4",
						px = "$space.3",
						EmptyState {
							size = "sm",
							icon = "clock-circle",
							title = zeron.s("deck.activity.empty_title"),
							body = zeron.s("deck.activity.empty_body"),
						},
					}
				end

				local rows: { Node } = {}
				for idx, ev in events do
					local tone: any = if ev.kind == "needs_you" or ev.kind == "awaiting_input"
						then "warning"
						elseif string.find(ev.kind or "", "fail") or string.find(ev.kind or "", "error")
						then "danger"
						elseif ev.kind == "handoff" or ev.kind == "workflow_launched"
						then "info"
						elseif ev.kind == "worker_finished" or ev.kind == "reported"
						then "success"
						else "neutral"
					local age = format_age(ev.at)
					if idx > 1 then
						table.insert(rows, divider())
					end
					table.insert(
						rows,
						ui.row {
							w_full = true,
							px = "$space.3",
							py = "$space.2",
							items = "center",
							justify = "between",
							gap = "$space.2",
							ui.row {
								grow = 1,
								min_w = 0,
								items = "center",
								gap = "$space.2",
								Badge.Badge { ev.kind or "event", tone = tone, size = "sm" },
								ui.text {
									ev.summary or "",
									grow = 1,
									min_w = 0,
									truncate = true,
									text_size = "$font.size.xs",
									color = "$text.primary",
								},
							},
							ui.row {
								shrink = 0,
								items = "center",
								gap = "$space.2",
								if age ~= ""
									then ui.div {
										px = "$space.1",
										py = 1,
										rounded = "$radius.sm",
										bg = "$zeron.window",
										border = 1,
										border_color = "$border.subtle",
										ui.text {
											age,
											text_size = "$font.size.xs",
											color = "$text.tertiary",
											tabular = true,
										},
									}
									else nil,
								if ev.chat_id
									then IconButton {
										icon = "arrow-up-right",
										size = "sm",
										tone = "quiet",
										label = "Open chat",
										on_click = function()
											open_chat_and_close(ev.chat_id)
										end,
									}
									else nil,
							},
						}
					)
				end

				return ui.column {
					w_full = true,
					gap = "$space.2",
					ui.row {
						w_full = true,
						items = "center",
						justify = "between",
						ui.text {
							zeron.s("deck.activity.subtitle"),
							text_size = "$font.size.xs",
							color = "$text.tertiary",
						},
						Button {
							size = "xs",
							tone = "ghost",
							on_click = function()
								client.call("clear_events")
							end,
							zeron.s("deck.activity.clear"),
						},
					},
					ui.column {
						w_full = true,
						bg = "$zeron.menu.solid",
						rounded = "$radius.lg",
						border = 1,
						border_color = "$border.strong",
						overflow = "hidden",
						table.unpack(rows),
					},
				}
			end, { w_full = true })
		end

		-- ── Compact Tab Pill Helper ───────────────────────────────────────
		local function tab_pill(id: string, label: string, icon_name: string?, count_fn: (() -> number)?): Node
			return ui.presence(function(): string
				local is_on = active_tab:get() == id
				local cnt = if count_fn then count_fn() else -1
				return `{id}:{if is_on then "1" else "0"}:{cnt}`
			end, function(): Node
				local is_on = active_tab:peek() == id
				local cnt = if count_fn then count_fn() else 0
				return ui.button {
					h = 26,
					px = "$space.2",
					gap = "$space.1",
					items = "center",
					justify = "center",
					rounded = "$radius.md",
					border = 1,
					bg = if is_on then "$zeron.menu.solid" else "$popover.bg",
					border_color = if is_on then "$border.strong" else "$popover.bg",
					hover = { bg = "$zeron.menu.solid" },
					cursor = "pointer",
					on_click = function()
						active_panel:set("none")
						active_tab:set(id)
					end,
					if icon_name
						then Icon {
							name = icon_name :: any,
							size = 12,
							color = if is_on then "$accent" else "$text.tertiary",
						}
						else nil,
					ui.text {
						label,
						text_size = "$font.size.xs",
						weight = if is_on then "$font.weight.semibold" else "$font.weight.medium",
						color = if is_on then "$text.primary" else "$text.secondary",
					},
					if count_fn and cnt > 0
						then ui.text {
							tostring(cnt),
							text_size = "$font.size.xs",
							color = "$text.tertiary",
							tabular = true,
						}
						else nil,
				}
			end)
		end

		-- ── Main Floating Card Root (100% Solid Opaque) ───────────────────
		return ui.column {
			class = "captain-deck-card",
			w_full = true,
			h_full = true,
			bg = "$popover.bg",
			overflow = "hidden",
			selectable = true,
			on_key = handle_key_event,

			-- 1. Minimalist Single-Row Header
			ui.row {
				w_full = true,
				shrink = 0,
				px = "$space.3",
				py = "$space.2",
				bg = "$popover.bg",
				justify = "between",
				items = "center",
				gap = "$space.2",

				ui.row {
					grow = 1,
					min_w = 0,
					items = "center",
					gap = "$space.2",
					Icon { name = "users-group-rounded", size = 15, color = "$accent" },
					ui.text {
						zeron.s("deck.title"),
						shrink = 0,
						text_size = "$font.size.sm",
						weight = "$font.weight.semibold",
						color = "$text.primary",
					},
					ui.presence(function(): string
						local s = client.state:get()
						local n_att = #S.collect_attention_items()
						return `hdr:{s and s.rev or 0}:{n_att}`
					end, function(): Node
						local s = client.state:peek() or {}
						local n_caps, n_workers = 0, 0
						for _ in (s.captains or {}) do
							n_caps += 1
						end
						for _ in (s.workers or {}) do
							n_workers += 1
						end
						local n_att = #S.collect_attention_items()
						local cap_word = if n_caps == 1
							then zeron.s("deck.stats.captain_singular")
							else zeron.s("deck.stats.captains")
						return ui.row {
							min_w = 0,
							items = "center",
							gap = "$space.2",
							ui.text {
								`· {n_caps} {cap_word} · {n_workers} {zeron.s("deck.stats.workers")}`,
								text_size = "$font.size.xs",
								color = "$text.tertiary",
								tabular = true,
								truncate = true,
							},
							if n_att > 0
								then Badge.Badge {
									`{n_att} {zeron.s("deck.stats.attention")}`,
									tone = "warning",
									size = "sm",
									dot = true,
									tabular = true,
								}
								else nil,
						}
					end),
				},

				ui.row {
					shrink = 0,
					items = "center",
					gap = "$space.1",
					IconButton {
						icon = "refresh",
						size = "sm",
						label = zeron.s("deck.refresh"),
						tone = "quiet",
						tooltip_side = "bottom",
						on_click = function()
							client.refresh()
							client.probe_harnesses(nil)
						end,
					},
					ui.show(compute_dirty, ui.row {
						shrink = 0,
						h = 20,
						px = "$space.2",
						gap = "$space.1",
						items = "center",
						rounded = "$radius.full",
						bg = "$zeron.window",
						border = 1,
						border_color = "$accent",
						tooltip = zeron.s("deck.draft_tooltip"),
						ui.div { w = 5, h = 5, rounded = "$radius.full", bg = "$accent", shrink = 0 },
						ui.text {
							zeron.s("deck.draft_badge"),
							text_size = "$font.size.xs",
							weight = "$font.weight.medium",
							color = "$accent",
						},
					}),
					if can_close_deck()
						then Button {
							size = "xs",
							tone = "ghost",
							on_click = close_deck,
							Icon { name = "close", size = 12 },
							zeron.s("deck.close_short"),
						}
						else nil,
				},
			},
			divider(),

			-- 2. Compact 4-Tab Bar (Fleet | Launch | Chats | Activity)
			ui.show(function(): boolean
				return active_panel:get() == "none"
			end, ui.column {
				w_full = true,
				shrink = 0,
				bg = "$popover.bg",
				ui.row {
					w_full = true,
					shrink = 0,
					px = "$space.3",
					py = "$space.1",
					gap = "$space.1",
					bg = "$popover.bg",
					items = "center",
					justify = "between",
					ui.row {
						items = "center",
						gap = "$space.1",
						tab_pill("fleet", zeron.s("deck.tabs.fleet"), "users-group-rounded", captain_count),
						tab_pill("launch", zeron.s("deck.tabs.launch"), "action-play", nil),
						tab_pill("chats", zeron.s("deck.tabs.chats"), "chat-round-line", unassigned_chat_count),
						tab_pill("activity", zeron.s("deck.tabs.activity"), "clock-circle", event_count),
					},
					ui.show(function(): boolean
						return active_tab:get() ~= "launch"
					end, Button {
						size = "xs",
						tone = "secondary",
						on_click = function()
							active_tab:set("launch")
						end,
						Icon { name = "plus", size = 11 },
						zeron.s("deck.tabs.new_short"),
					}),
				},
				divider(),
			}),

			-- 3. Breathable 100% Solid Scrollable Body
			ui.scroll {
				grow = 1,
				min_h = 0,
				w_full = true,
				overscroll = "contain",
				bg = "$popover.bg",
				fade = { 8, 8 },
				fade_overflow = true,
				ui.column {
					w_full = true,
					px = "$space.3",
					py = "$space.2",
					gap = "$space.2",

					-- Service warning callout
					ui.show(function(): boolean
						local err = client.service_err:get()
						return type(err) == "string" and err ~= ""
					end, ui.presence(function(): string
						return client.service_err:get() or ""
					end, function(err: string): Node
						if err == "" then
							return ui.div {}
						end
						return ui.row {
							w_full = true,
							px = "$space.3",
							py = "$space.2",
							gap = "$space.2",
							items = "center",
							justify = "between",
							rounded = "$radius.md",
							bg = "$zeron.menu.solid",
							border = 1,
							border_color = "$warning",
							ui.column {
								grow = 1,
								min_w = 0,
								gap = 2,
								ui.text {
									"Orchestration service needs attention",
									text_size = "$font.size.xs",
									weight = "$font.weight.semibold",
									color = "$warning",
								},
								ui.text {
									err,
									text_size = "$font.size.xs",
									color = "$text.secondary",
									wrap = true,
								},
							},
							Button {
								size = "xs",
								tone = "secondary",
								on_click = function()
									client.refresh()
								end,
								"Retry",
							},
						}
					end, { w_full = true })),

					-- Swap cleanly between active inline sub-panel and active tab content
					ui.presence(function(): string
						local p = active_panel:get()
						if p ~= "none" then
							return "panel:" .. p
						end
						return "tab:" .. active_tab:get()
					end, function(key: string): Node
						if string.sub(key, 1, 6) == "panel:" then
							return build_subpanel(string.sub(key, 7), {
								close_panel = close_panel,
								on_key_prompt = handle_key_event,
								captain_count = captain_count,
								worker_count = worker_count,
								event_count = event_count,
								ec_name = ec_name,
								ec_mission = ec_mission,
								ec_rules = ec_rules,
								ec_digest = ec_digest,
								ec_auto_report = ec_auto_report,
								ec_sched_mins = ec_sched_mins,
								ec_sched_prompt = ec_sched_prompt,
								ec_busy = ec_busy,
								submit_edit_captain = submit_edit_captain,
								sw_captain_name = sw_captain_name,
								sw_role = sw_role,
								sw_task = sw_task,
								sw_prompt = sw_prompt,
								sw_harness = sw_harness,
								sw_custom_harness = sw_custom_harness,
								sw_model = sw_model,
								sw_effort = sw_effort,
								sw_project = sw_project,
								sw_enable_handoff = sw_enable_handoff,
								sw_handoff_role = sw_handoff_role,
								sw_handoff_harness = sw_handoff_harness,
								sw_handoff_prompt = sw_handoff_prompt,
								sw_busy = sw_busy,
								spawn_attachments = spawn_attachments,
								sw_att_hover = sw_att_hover,
								sw_att_open = sw_att_open,
								sw_att_path = sw_att_path,
								submit_spawn_worker = submit_spawn_worker,
								at_chat_id = at_chat_id,
								at_chat_title = at_chat_title,
								at_captain_id = at_captain_id,
								at_role = at_role,
								at_task = at_task,
								at_busy = at_busy,
								submit_attach = submit_attach,
								st_worker_title = st_worker_title,
								st_worker_role = st_worker_role,
								st_captain_name = st_captain_name,
								st_status = st_status,
								st_text = st_text,
								st_busy = st_busy,
								steer_attachments = steer_attachments,
								st_att_hover = st_att_hover,
								st_att_open = st_att_open,
								st_att_path = st_att_path,
								submit_steer = submit_steer,
								del_name = del_name,
								del_crew_count = del_crew_count,
								del_busy = del_busy,
								submit_delete_captain = submit_delete_captain,
								clear_events_opt = clear_events_opt,
								clear_all_busy = clear_all_busy,
								submit_clear_all = submit_clear_all,
							})
						end
						local tab = string.sub(key, 5)
						if tab == "launch" then
							return build_launch({
								wf_preset = wf_preset,
								wf_captain_id = wf_captain_id,
								wf_captain_name = wf_captain_name,
								wf_project = wf_project,
								wf_primary_harness = wf_primary_harness,
								wf_primary_custom = wf_primary_custom,
								wf_primary_model = wf_primary_model,
								wf_primary_effort = wf_primary_effort,
								wf_secondary_harness = wf_secondary_harness,
								wf_secondary_custom = wf_secondary_custom,
								wf_secondary_model = wf_secondary_model,
								wf_secondary_effort = wf_secondary_effort,
								wf_task = wf_task,
								wf_subtasks = wf_subtasks,
								wf_rules = wf_rules,
								wf_auto_report = wf_auto_report,
								wf_options_open = wf_options_open,
								wf_busy = wf_busy,
								launch_attachments = launch_attachments,
								launch_att_hover = launch_att_hover,
								launch_att_open = launch_att_open,
								launch_att_path = launch_att_path,
								submit_composer = submit_composer,
								on_key_prompt = handle_key_event,
							})
						elseif tab == "chats" then
							return build_chats()
						elseif tab == "activity" then
							return build_activity()
						end
						return build_fleet()
					end, { w_full = true }),
				},
			},
		}
	end)
end
