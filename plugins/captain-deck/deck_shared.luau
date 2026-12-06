--!strict
-- Shared formatting, UI primitives, attachment helpers, model/effort pickers,
-- and attention/permission adapters for Captain Deck.

local Badge = require("@ds/badge")
local Button = require("@ds/button")
local Dropdown = require("@ds/dropdown")
local Icon = require("@ds/icon")
local Select = require("@ds/select")
local TextArea = require("@ds/text_area")
local TextField = require("@ds/text_field")

export type AttachmentItem = {
	path: string,
	name: string,
	is_image: boolean,
}

export type EffortOption = {
	value: string,
	label: string,
}

local ROLES = {
	{ value = "builder", label = "Builder" },
	{ value = "reviewer", label = "Reviewer" },
	{ value = "researcher", label = "Researcher" },
	{ value = "tester", label = "Tester / QA" },
	{ value = "planner", label = "Planner" },
	{ value = "worker", label = "General Worker" },
}

local MAX_ATTACHMENTS = 8

local function trim(s: any): string
	if type(s) ~= "string" then
		return ""
	end
	return (string.gsub(s, "^%s*(.-)%s*$", "%1"))
end

local function strip_path_quotes(raw: any): string
	local s = trim(raw)
	if #s >= 2 then
		local first = string.sub(s, 1, 1)
		local last = string.sub(s, -1, -1)
		if (first == '"' and last == '"') or (first == "'" and last == "'") then
			s = trim(string.sub(s, 2, -2))
		end
	end
	return s
end

local function basename_of(path: string): string
	local base = string.match(path, "([^/\\]+)$")
	return if base and base ~= "" then base else path
end

local function is_image_path(path: string): boolean
	local low = string.lower(trim(path))
	return string.match(low, "%.png$") ~= nil
		or string.match(low, "%.jpg$") ~= nil
		or string.match(low, "%.jpeg$") ~= nil
		or string.match(low, "%.webp$") ~= nil
		or string.match(low, "%.gif$") ~= nil
		or string.match(low, "%.bmp$") ~= nil
		or string.match(low, "%.svg$") ~= nil
end

local function normalize_attachment_entries(raw: any): { { path: string, name: string? } }
	local out: { { path: string, name: string? } } = {}
	if type(raw) == "string" then
		local p = strip_path_quotes(raw)
		if p ~= "" then
			table.insert(out, { path = p, name = nil })
		end
	elseif type(raw) == "table" then
		if type(raw.path) == "string" then
			local p = strip_path_quotes(raw.path)
			if p ~= "" then
				table.insert(out, { path = p, name = if type(raw.name) == "string" then trim(raw.name) else nil })
			end
		elseif type(raw.files) == "table" then
			for _, item in raw.files do
				for _, sub in normalize_attachment_entries(item) do
					table.insert(out, sub)
				end
			end
		else
			for _, item in raw do
				if type(item) == "string" then
					local p = strip_path_quotes(item)
					if p ~= "" then
						table.insert(out, { path = p, name = nil })
					end
				elseif type(item) == "table" and type(item.path) == "string" then
					local p = strip_path_quotes(item.path)
					if p ~= "" then
						table.insert(out, { path = p, name = if type(item.name) == "string" then trim(item.name) else nil })
					end
				end
			end
		end
	end
	return out
end

local function format_age(ts: number?): string
	if not ts or ts <= 0 then
		return ""
	end
	local diff = math.max(0, os.time() - ts)
	if diff < 60 then
		return "just now"
	elseif diff < 3600 then
		return `{math.floor(diff / 60)}m ago`
	elseif diff < 86400 then
		return `{math.floor(diff / 3600)}h ago`
	end
	return `{math.floor(diff / 86400)}d ago`
end

local function utf8_truncate(s: string, max_bytes: number): (string, boolean)
	if #s <= max_bytes then
		return s, false
	end
	local cut = max_bytes
	while cut > 1 do
		local b = string.byte(s, cut)
		if b and b >= 128 and b < 192 then
			cut -= 1
		else
			break
		end
	end
	if cut > 1 then
		local b = string.byte(s, cut)
		if b and b >= 192 then
			cut -= 1
		end
	end
	return trim(string.sub(s, 1, cut)) .. "…", true
end

local function collapse_preview(text: string?, max_chars: number): (string, boolean)
	local raw = trim(text)
	if raw == "" then
		return "", false
	end
	local single_line = (string.gsub(raw, "%s+", " "))
	local had_newlines = string.find(raw, "\n", 1, true) ~= nil
	local out, truncated = utf8_truncate(single_line, max_chars)
	return out, truncated or had_newlines
end

local function compact_status_label(status: string?): string
	if status == "running" then
		return "running"
	elseif status == "awaiting_input" then
		return "needs input"
	elseif status == "completed" then
		return "completed"
	elseif status == "errored" then
		return "errored"
	elseif status == "limited" then
		return "limited"
	end
	return "idle"
end

local function divider(): Node
	return ui.div {
		h = 1,
		w_full = true,
		shrink = 0,
		bg = "$border.subtle",
		aria_hidden = true,
	}
end

local function solid_textarea_box(child: Node, min_height: number?): Node
	return ui.div {
		w_full = true,
		min_h = min_height,
		rounded = "$radius.md",
		bg = "$zeron.window",
		child,
	}
end

local function field_block(label: string, control_node: Node, hint: string?): Node
	return ui.column {
		w_full = true,
		gap = "$space.1",
		ui.text {
			label,
			text_size = "$font.size.xs",
			weight = "$font.weight.medium",
			color = "$text.secondary",
		},
		if hint and hint ~= ""
			then ui.text {
				hint,
				text_size = "$font.size.xs",
				color = "$text.tertiary",
				wrap = true,
			}
			else nil,
		control_node,
	}
end

local function build_collapsible_well(
	zeron: any,
	label: string,
	label_color: string,
	raw_text: string,
	is_expanded: boolean,
	on_toggle: () -> ()
): Node
	local preview, _ = collapse_preview(raw_text, 140)
	return ui.column {
		w_full = true,
		rounded = "$radius.md",
		bg = "$zeron.window",
		border = 1,
		border_color = "$border.subtle",
		px = "$space.2",
		py = "$space.2",
		gap = "$space.1",
		ui.row {
			w_full = true,
			items = "center",
			justify = "between",
			gap = "$space.2",
			ui.text {
				label,
				color = label_color,
				weight = "$font.weight.medium",
				text_size = "$font.size.xs",
			},
			Button {
				size = "xs",
				tone = "ghost",
				on_click = on_toggle,
				Icon { name = if is_expanded then "alt-arrow-up" else "alt-arrow-down", size = 11 },
				if is_expanded then zeron.s("deck.fleet.collapse") else zeron.s("deck.fleet.expand"),
			},
		},
		ui.text {
			if is_expanded then raw_text else preview,
			w_full = true,
			color = "$text.secondary",
			text_size = "$font.size.xs",
			wrap = true,
		},
	}
end

return function(zeron: any, client: any): any
	local S = {}

	S.ROLES = ROLES
	S.MAX_ATTACHMENTS = MAX_ATTACHMENTS
	S.trim = trim
	S.strip_path_quotes = strip_path_quotes
	S.basename_of = basename_of
	S.is_image_path = is_image_path
	S.normalize_attachment_entries = normalize_attachment_entries
	S.format_age = format_age
	S.utf8_truncate = utf8_truncate
	S.collapse_preview = collapse_preview
	S.compact_status_label = compact_status_label
	S.divider = divider
	S.solid_textarea_box = solid_textarea_box
	S.field_block = field_block

	function S.build_collapsible_well(
		label: string,
		label_color: string,
		raw_text: string,
		is_expanded: boolean,
		on_toggle: () -> ()
	): Node
		return build_collapsible_well(zeron, label, label_color, raw_text, is_expanded, on_toggle)
	end

	function S.short_model_name(harness: string?, model: string?): string
		if type(client.short_model) == "function" then
			local ok, res = pcall(client.short_model, harness, model)
			if ok and type(res) == "string" then
				return res
			end
		end
		local m = trim(model)
		if m == "" then
			return ""
		end
		local h = string.lower(trim(harness))
		if h ~= "" then
			for _, sep in { "/", ":" } do
				local p = h .. sep
				if string.sub(string.lower(m), 1, #p) == p then
					return string.sub(m, #p + 1)
				end
			end
		end
		return m
	end

	function S.format_harness_model(harness: string?, model: string?): string
		if type(client.format_harness_model) == "function" then
			local ok, res = pcall(client.format_harness_model, harness, model)
			if ok and type(res) == "string" then
				return res
			end
		end
		local h = trim(harness)
		local sm = S.short_model_name(h, model)
		if h ~= "" and sm ~= "" then
			return if string.lower(h) == string.lower(sm) then h else `{h} · {sm}`
		end
		return if h ~= "" then h else sm
	end

	function S.effort_options_for(harness_id: string?, model_id: string?): { EffortOption }
		if type(client.efforts_for) == "function" then
			local ok, res = pcall(client.efforts_for, harness_id, model_id)
			if ok and type(res) == "table" and #res > 0 then
				return res
			end
		end
		local auto_label = zeron.s("deck.composer.effort_auto")
		local opts: { EffortOption } = { { value = "", label = auto_label } }
		local h_id = trim(harness_id)
		local m_id = trim(model_id)
		if h_id == "" or client.harnesses == nil or type(client.harnesses.get) ~= "function" then
			return opts
		end
		local ok_h, list = pcall(function()
			return client.harnesses:get()
		end)
		if not ok_h or type(list) ~= "table" then
			return opts
		end
		local seen: { [string]: boolean } = {}
		for _, h in list do
			if type(h) == "table" and h.id == h_id and type(h.models) == "table" then
				for _, m in h.models do
					if type(m) == "table" and (m_id == "" or m.id == m_id) and type(m.efforts) == "table" then
						for _, ef in m.efforts do
							local val = trim(ef)
							if val ~= "" and not seen[val] then
								seen[val] = true
								table.insert(opts, { value = val, label = val })
							end
						end
						if m_id ~= "" then
							break
						end
					end
				end
				break
			end
		end
		return opts
	end

	local function resolve_harness(harness_state: State<string>, custom_state: State<string>?): string
		if custom_state then
			local c = trim(custom_state:get())
			if c ~= "" then
				return c
			end
		end
		return harness_state:get()
	end

	function S.model_items_for(harness_id: string?): { Dropdown.Item }
		local raw = if type(client.models_for) == "function" then client.models_for(harness_id) else {}
		local items: { Dropdown.Item } = {}
		for _, m in raw do
			local val = if type(m.value) == "string" then m.value else ""
			local lbl = if type(m.label) == "string" and m.label ~= "" then m.label else val
			table.insert(items, {
				value = val,
				label = lbl,
				hint = if type(m.hint) == "string" and m.hint ~= "" then m.hint else nil,
				mark = if type(m.mark) == "string" and m.mark ~= "" then m.mark :: any else nil,
				icon = if val == "" then "settings" :: any else nil,
			})
		end
		return items
	end

	function S.model_dropdown(
		model_state: State<string?>,
		harness_state: State<string>,
		custom_state: State<string>?,
		effort_state: State<string>?
	): Node
		local function current_items(): { Dropdown.Item }
			return S.model_items_for(resolve_harness(harness_state, custom_state))
		end

		local function chosen_label(): string
			local v = trim(model_state:get())
			if v == "" then
				return zeron.s("deck.composer.model_default")
			end
			for _, item in current_items() do
				if item.value == v then
					return item.label
				end
			end
			return S.short_model_name(resolve_harness(harness_state, custom_state), v)
		end

		return Dropdown {
			value = model_state,
			items = current_items,
			width = 360,
			mark = true,
			search = zeron.s("deck.composer.search_models"),
			placeholder = zeron.s("deck.composer.model_default"),
			label = zeron.s("deck.composer.label_model"),
			placement = { side = "bottom", align = "start", offset = 4 },
			on_choose = function()
				if effort_state then
					effort_state:set("")
				end
			end,
			trigger = function(menu: Dropdown.Menu): Node
				return ui.button {
					w_full = true,
					h = 28,
					px = "$space.2",
					gap = "$space.2",
					items = "center",
					justify = "between",
					rounded = "$radius.md",
					bg = "$zeron.window",
					border = 1,
					border_color = function(): string
						return if menu.open:get() then "$accent" else "$border"
					end,
					hover = { bg = "$zeron.menu.solid", border_color = "$border.strong" },
					active = { bg = "$zeron.menu.solid" },
					cursor = "pointer",
					on_click = menu.toggle,
					ui.text {
						chosen_label,
						grow = 1,
						min_w = 0,
						truncate = true,
						text_size = "$font.size.xs",
						color = function(): string
							return if trim(model_state:get()) == "" then "$text.secondary" else "$text.primary"
						end,
					},
					Icon { name = "alt-arrow-down", size = 11, color = "$text.tertiary" },
				}
			end,
		}
	end

	function S.effort_select(
		effort_state: State<string>,
		harness_state: State<string>,
		model_state: State<string?>,
		custom_state: State<string>?,
		width: number?
	): Node
		return ui.column {
			w = width or 96,
			shrink = 0,
			Select {
				value = effort_state,
				options = function()
					return S.effort_options_for(resolve_harness(harness_state, custom_state), model_state:get())
				end,
				placeholder = zeron.s("deck.composer.effort_auto"),
				name = zeron.s("deck.composer.label_effort"),
				size = "sm",
				w_full = true,
			},
		}
	end

	function S.add_attachments(att_state: State<{ AttachmentItem }>, raw_input: any): number
		local entries = normalize_attachment_entries(raw_input)
		if #entries == 0 then
			return 0
		end
		local current = att_state:peek() or {}
		local next_list: { AttachmentItem } = {}
		local seen: { [string]: boolean } = {}
		for _, item in current do
			table.insert(next_list, item)
			seen[item.path] = true
		end
		local added = 0
		local hit_limit = false
		for _, entry in entries do
			if #next_list >= MAX_ATTACHMENTS then
				hit_limit = true
				break
			end
			if not seen[entry.path] then
				seen[entry.path] = true
				local name = if entry.name and entry.name ~= "" then entry.name else basename_of(entry.path)
				table.insert(next_list, {
					path = entry.path,
					name = name,
					is_image = is_image_path(entry.path),
				})
				added += 1
			end
		end
		if added > 0 then
			att_state:set(next_list)
		end
		if hit_limit then
			zeron.toast(zeron.s("toast.max_attachments"))
		end
		return added
	end

	function S.remove_attachment(att_state: State<{ AttachmentItem }>, target_path: string)
		local current = att_state:peek() or {}
		local next_list: { AttachmentItem } = {}
		for _, item in current do
			if item.path ~= target_path then
				table.insert(next_list, item)
			end
		end
		att_state:set(next_list)
	end

	function S.attachment_paths(att_state: State<{ AttachmentItem }>): { string }?
		local current = att_state:peek() or {}
		if #current == 0 then
			return nil
		end
		local paths: { string } = {}
		for _, item in current do
			table.insert(paths, item.path)
		end
		return paths
	end

	function S.build_attachment_prompt_box(opts: {
		text_state: State<string>,
		placeholder: string | () -> string,
		rows: number?,
		max_rows: number?,
		min_height: number?,
		attachments: State<{ AttachmentItem }>,
		hovering: State<boolean>,
		path_open: State<boolean>,
		path_text: State<string>,
		on_key: ((e: any) -> boolean?)?,
	}): Node
		local function add_from_input()
			local raw = strip_path_quotes(opts.path_text:peek())
			if raw == "" then
				zeron.toast(zeron.s("toast.enter_path"))
				return
			end
			S.add_attachments(opts.attachments, raw)
			opts.path_text:set("")
		end

		local function handle_clipboard_value(val: any)
			local cleaned = strip_path_quotes(val)
			if cleaned ~= "" then
				S.add_attachments(opts.attachments, cleaned)
			else
				zeron.toast(zeron.s("toast.clipboard_empty"))
			end
		end

		local function paste_from_clipboard()
			local ok_clip, clip_res = pcall(function(): any
				local cb = (ui :: any).clipboard
				if type(cb) == "table" and type(cb.read) == "function" then
					return cb.read()
				end
				return nil
			end)
			if not ok_clip then
				zeron.toast(zeron.s("toast.clipboard_empty"))
				return
			end
			if type(clip_res) == "table" and type(clip_res.after) == "function" then
				clip_res:after(function(val: any)
					handle_clipboard_value(val)
				end, function()
					zeron.toast(zeron.s("toast.clipboard_empty"))
				end)
			else
				handle_clipboard_value(clip_res)
			end
		end

		return ui.column {
			w_full = true,
			gap = "$space.1",
			ui.column {
				w_full = true,
				min_h = opts.min_height,
				rounded = "$radius.md",
				bg = "$zeron.window",
				border = 1,
				border_color = function(): string
					return if opts.hovering:get() then "$accent" else "$border"
				end,
				on_file_hover = function(active: any)
					opts.hovering:set(not not active)
				end,
				on_file_drop = function(files: any)
					opts.hovering:set(false)
					S.add_attachments(opts.attachments, files)
				end,
				TextArea {
					value = opts.text_state,
					placeholder = opts.placeholder :: any,
					rows = opts.rows or 3,
					max_rows = opts.max_rows or 4,
					size = "sm",
					w_full = true,
					on_key = opts.on_key,
				},
				ui.show(function(): boolean
					return opts.hovering:get()
				end, ui.row {
					w_full = true,
					px = "$space.2",
					py = "$space.1",
					gap = "$space.1",
					items = "center",
					bg = "$zeron.menu.solid",
					rounded = "$radius.sm",
					Icon { name = "gallery", size = 12, color = "$accent" },
					ui.text {
						zeron.s("deck.attachments.drop_hint"),
						text_size = "$font.size.xs",
						weight = "$font.weight.medium",
						color = "$accent",
					},
				}),
			},

			ui.show(function(): boolean
				return #opts.attachments:get() > 0
			end, ui.presence(function(): string
				local list = opts.attachments:get()
				local parts: { string } = {}
				for _, item in list do
					table.insert(parts, item.path)
				end
				return table.concat(parts, "|")
			end, function(): Node
				local list = opts.attachments:peek() or {}
				if #list == 0 then
					return ui.div {}
				end
				local chips: { Node } = {}
				for _, item in list do
					local item_path = item.path
					local thumb: Node
					if item.is_image then
						local ok_img, img_node = pcall(ui.image, {
							src = item_path,
							w = 20,
							h = 20,
							rounded = "$radius.sm",
							fit = "cover",
						})
						thumb = if ok_img and img_node ~= nil
							then img_node
							else Icon { name = "gallery", size = 13, color = "$accent" }
					else
						thumb = Icon { name = "document", size = 13, color = "$text.secondary" }
					end
					table.insert(
						chips,
						ui.row {
							shrink = 0,
							bg = "$zeron.menu.solid",
							border = 1,
							border_color = "$border.strong",
							rounded = "$radius.md",
							px = "$space.2",
							py = "$space.1",
							gap = "$space.1",
							items = "center",
							tooltip = item_path,
							thumb,
							ui.text {
								item.name,
								max_w = 130,
								truncate = true,
								text_size = "$font.size.xs",
								color = "$text.primary",
							},
							ui.button {
								w = 16,
								h = 16,
								rounded = "$radius.sm",
								items = "center",
								justify = "center",
								bg = "$zeron.menu.solid",
								hover = { bg = "$zeron.window" },
								cursor = "pointer",
								tooltip = zeron.s("deck.attachments.remove"),
								on_click = function()
									S.remove_attachment(opts.attachments, item_path)
								end,
								Icon { name = "close", size = 10, color = "$text.tertiary" },
							},
						}
					)
				end
				return ui.row {
					w_full = true,
					flex_wrap = true,
					items = "center",
					gap = "$space.1",
					table.unpack(chips),
				}
			end, { w_full = true })),

			ui.row {
				w_full = true,
				items = "center",
				justify = "between",
				gap = "$space.2",
				ui.row {
					items = "center",
					gap = "$space.2",
					Button {
						size = "xs",
						tone = "ghost",
						on_click = function()
							opts.path_open:set(not opts.path_open:peek())
						end,
						Icon { name = "plus", size = 11 },
						zeron.s("deck.attachments.add_btn"),
					},
					ui.text {
						zeron.s("deck.attachments.drag_tip"),
						text_size = "$font.size.xs",
						color = "$text.tertiary",
						truncate = true,
					},
				},
				ui.show(function(): boolean
					return #opts.attachments:get() > 0
				end, ui.text {
					function(): string
						return `{#opts.attachments:get()}/{MAX_ATTACHMENTS}`
					end,
					text_size = "$font.size.xs",
					color = "$text.tertiary",
					tabular = true,
				}),
			},

			ui.show(function(): boolean
				return opts.path_open:get()
			end, ui.row {
				w_full = true,
				items = "center",
				gap = "$space.1",
				bg = "$zeron.window",
				rounded = "$radius.md",
				border = 1,
				border_color = "$border.subtle",
				px = "$space.2",
				py = "$space.1",
				TextField {
					value = opts.path_text,
					placeholder = zeron.s("deck.attachments.path_placeholder"),
					size = "sm",
					grow = 1,
					min_w = 0,
					on_commit = add_from_input,
				},
				Button {
					size = "xs",
					tone = "secondary",
					on_click = add_from_input,
					zeron.s("deck.attachments.add_confirm"),
				},
				Button {
					size = "xs",
					tone = "ghost",
					on_click = paste_from_clipboard,
					zeron.s("deck.attachments.paste_clipboard"),
				},
			}),
		}
	end

	function S.captain_picker_options(include_new: boolean): { any }
		local opts: { any } = {}
		if include_new then
			table.insert(opts, { value = "", label = "Auto-create new Captain" })
		end
		local s = client.state:get()
		local list: { any } = {}
		for _, cap in (s and s.captains or {}) do
			table.insert(list, cap)
		end
		table.sort(list, function(a: any, b: any): boolean
			return (a.updated_at or 0) > (b.updated_at or 0)
		end)
		for _, cap in list do
			table.insert(opts, { value = cap.chat_id, label = cap.name or client.session_title(cap.chat_id) })
		end
		return opts
	end

	function S.unassigned_chat_options(): { any }
		local s = client.state:get() or {}
		local caps = s.captains or {}
		local workers = s.workers or {}
		local list: { any } = {}
		for id, sess in zeron.sessions() do
			if not caps[id] and not workers[id] then
				local title = if type(sess.title) == "string" and sess.title ~= ""
					then sess.title
					else string.sub(id, 1, 8)
				table.insert(list, { id = id, title = title, updated = sess.updated or 0 })
			end
		end
		table.sort(list, function(a: any, b: any): boolean
			return a.updated > b.updated
		end)
		local opts: { any } = {}
		for _, item in list do
			table.insert(opts, { value = item.id, label = item.title })
		end
		if #opts == 0 then
			table.insert(opts, { value = "", label = "No unassigned chats available" })
		end
		return opts
	end

	function S.safe_crew_summary(captain_id: string, crew: { any }, cap: any): {
		total: number,
		running: number,
		completed: number,
		attention: number,
		awaiting: number,
		errored: number,
	}
		if type(client.crew_summary) == "function" then
			local ok, res = pcall(client.crew_summary, captain_id)
			if ok and type(res) == "table" then
				return {
					total = tonumber(res.total) or #crew,
					running = tonumber(res.running) or 0,
					completed = tonumber(res.completed or res.done) or 0,
					attention = tonumber(res.attention) or 0,
					awaiting = tonumber(res.awaiting) or 0,
					errored = tonumber(res.errored) or 0,
				}
			end
		end
		local running, completed, awaiting, errored, ny_count = 0, 0, 0, 0, 0
		for _, w in crew do
			if type(w) == "table" then
				if w.status == "running" then
					running += 1
				elseif w.status == "completed" then
					completed += 1
				elseif w.status == "awaiting_input" then
					awaiting += 1
				elseif w.status == "errored" or w.status == "limited" then
					errored += 1
				end
			end
		end
		if type(cap) == "table" then
			if cap.status == "awaiting_input" then
				awaiting += 1
			end
			if type(cap.needs_you) == "table" then
				for _, item in cap.needs_you do
					if type(item) == "table" and not item.resolved then
						ny_count += 1
					end
				end
			end
		end
		return {
			total = #crew,
			running = running,
			completed = completed,
			attention = awaiting + errored + ny_count,
			awaiting = awaiting,
			errored = errored,
		}
	end

	function S.collect_attention_items(captain_id: string?, current_sid: string?): { any }
		if type(client.collect_attention_items) == "function" then
			local ok, list = pcall(client.collect_attention_items, captain_id, current_sid)
			if ok and type(list) == "table" then
				return list
			end
		end
		if type(client.all_attention_items) == "function" then
			local ok, list = pcall(client.all_attention_items)
			if ok and type(list) == "table" then
				return list
			end
		end
		local s = client.state:get() or {}
		local caps = s.captains or {}
		local workers = s.workers or {}
		local out: { any } = {}
		for _, w in workers do
			if type(w) == "table" and w.status == "awaiting_input" then
				local cap = caps[w.captain_id]
				table.insert(out, {
					kind = "awaiting_input",
					id = `aw:{w.chat_id}`,
					captain_id = w.captain_id,
					captain_name = if cap and trim(cap.name) ~= "" then cap.name else "Captain",
					chat_id = w.chat_id,
					role = if trim(w.role) ~= "" then w.role else "worker",
					title = if trim(w.task) ~= "" then w.task else (w.role or "worker"),
					detail = trim(w.last_error),
					status = "awaiting_input",
					at = w.updated_at or 0,
				})
			end
		end
		for cid, cap in caps do
			if type(cap) == "table" then
				local cname = if trim(cap.name) ~= "" then cap.name else "Captain"
				if cap.status == "awaiting_input" then
					table.insert(out, {
						kind = "awaiting_input",
						id = `aw:{cid}`,
						captain_id = cid,
						captain_name = cname,
						chat_id = cid,
						role = "captain",
						title = cname,
						detail = trim(cap.mission),
						status = "awaiting_input",
						at = cap.updated_at or 0,
					})
				end
				if type(cap.needs_you) == "table" then
					for _, item in cap.needs_you do
						if type(item) == "table" and not item.resolved then
							table.insert(out, {
								kind = "needs_you",
								id = item.id,
								item_id = item.id,
								captain_id = cid,
								captain_name = cname,
								chat_id = if type(item.worker_chat) == "string" and item.worker_chat ~= "" then item.worker_chat else cid,
								role = "captain",
								title = item.title or "",
								detail = item.detail or "",
								status = "needs_you",
								at = item.created_at or 0,
							})
						end
					end
				end
			end
		end
		return out
	end

	local answering_chats: { [string]: boolean } = {}
	function S.handle_permission_decision(
		chat_id: string,
		decision: string,
		request: any?,
		on_fallback_open: ((string) -> ())?
	)
		if type(client.handle_permission_decision) == "function" then
			local ok = pcall(client.handle_permission_decision, chat_id, decision, request, on_fallback_open)
			if ok then
				return
			end
		end
		local cid = trim(chat_id)
		if cid == "" or answering_chats[cid] then
			return
		end
		local function fallback_open()
			if decision == "allow" then
				zeron.toast(zeron.s("toast.opened_to_respond"))
			end
			if type(on_fallback_open) == "function" then
				on_fallback_open(cid)
			end
		end
		if type(client.answer_input) ~= "function" then
			fallback_open()
			return
		end
		answering_chats[cid] = true
		local ok_call, res = pcall(client.answer_input, cid, decision, nil, request)
		if not ok_call or type(res) ~= "table" or type(res.after) ~= "function" then
			answering_chats[cid] = nil
			fallback_open()
			return
		end
		res:after(function(resolved: any)
			answering_chats[cid] = nil
			if resolved == true or (type(resolved) == "table" and resolved.ok == true) then
				zeron.toast(if decision == "allow" then zeron.s("toast.approved") else zeron.s("toast.denied"))
				if type(client.refresh) == "function" then
					pcall(client.refresh)
				end
			else
				fallback_open()
			end
		end, function()
			answering_chats[cid] = nil
			fallback_open()
		end)
	end

	return S
end
