--!strict
-- Ultra-fast Launch tab for Captain Deck: 4-mode switcher, 1-click quick presets,
-- sticky project/harness/model/effort pickers, attachment-capable prompt box,
-- and compact footer with keyboard hint.

local Badge = require("@ds/badge")
local Button = require("@ds/button")
local Icon = require("@ds/icon")
local Segmented = require("@ds/segmented")
local Select = require("@ds/select")
local Switch = require("@ds/switch")
local Text = require("@ds/text")
local TextArea = require("@ds/text_area")
local TextField = require("@ds/text_field")

type QuickPreset = {
	id: string,
	name: string,
	preset: string,
	primary_harness: string,
	primary_custom: string?,
	primary_model: string,
	primary_effort: string,
	secondary_harness: string,
	secondary_custom: string?,
	secondary_model: string,
	secondary_effort: string,
}

export type LaunchContext = {
	wf_preset: State<string>,
	wf_captain_id: State<string>,
	wf_captain_name: State<string>,
	wf_project: State<string>,
	wf_primary_harness: State<string>,
	wf_primary_custom: State<string>,
	wf_primary_model: State<string?>,
	wf_primary_effort: State<string>,
	wf_secondary_harness: State<string>,
	wf_secondary_custom: State<string>,
	wf_secondary_model: State<string?>,
	wf_secondary_effort: State<string>,
	wf_task: State<string>,
	wf_subtasks: State<string>,
	wf_rules: State<string>,
	wf_auto_report: State<boolean>,
	wf_options_open: State<boolean>,
	wf_busy: State<boolean>,
	launch_attachments: State<{ any }>,
	launch_att_hover: State<boolean>,
	launch_att_open: State<boolean>,
	launch_att_path: State<string>,
	submit_composer: () -> (),
	on_key_prompt: ((e: any) -> boolean?)?,
}

local MAX_QUICK_PRESETS = 4

return function(zeron: any, client: any, S: any): (ctx: LaunchContext) -> Node
	local trim = S.trim
	local divider = S.divider
	local presets_store = zeron.store("quick_presets_v1", {} :: { QuickPreset })

	local function mode_short_label(m: string): string
		if m == "build_review" then
			return "Build→Rev"
		elseif m == "fanout" then
			return "Swarm"
		elseif m == "compare" then
			return "Compare"
		end
		return "Captain"
	end

	local function build_preset_label(
		m: string,
		p_h: string,
		p_m: string,
		s_h: string,
		s_m: string
	): string
		local p_str = S.format_harness_model(p_h, p_m)
		if p_str == "" then
			p_str = "Auto"
		end
		if m == "build_review" or m == "compare" then
			local s_str = S.format_harness_model(s_h, s_m)
			if s_str ~= "" and s_str ~= p_str then
				return `{mode_short_label(m)} · {p_str} / {s_str}`
			end
		end
		return `{mode_short_label(m)} · {p_str}`
	end

	local function normalize_presets(raw: any): { QuickPreset }
		local out: { QuickPreset } = {}
		if type(raw) ~= "table" then
			return out
		end
		for _, item in raw do
			if type(item) == "table" and type(item.preset) == "string" then
				table.insert(out, {
					id = if type(item.id) == "string" and item.id ~= "" then item.id else tostring(#out + 1),
					name = if type(item.name) == "string" and item.name ~= "" then item.name else mode_short_label(item.preset),
					preset = item.preset,
					primary_harness = trim(item.primary_harness),
					primary_custom = trim(item.primary_custom),
					primary_model = trim(item.primary_model),
					primary_effort = trim(item.primary_effort),
					secondary_harness = trim(item.secondary_harness),
					secondary_custom = trim(item.secondary_custom),
					secondary_model = trim(item.secondary_model),
					secondary_effort = trim(item.secondary_effort),
				})
				if #out >= MAX_QUICK_PRESETS then
					break
				end
			end
		end
		return out
	end

	return function(ctx: LaunchContext): Node
		local presets_rev = ui.use_state(0)

		local composer_modes = {
			{ value = "build_review", label = zeron.s("deck.composer.mode_build_review") },
			{ value = "fanout", label = zeron.s("deck.composer.mode_fanout") },
			{ value = "compare", label = zeron.s("deck.composer.mode_compare") },
			{ value = "captain", label = zeron.s("deck.composer.mode_captain") },
		}

		local function count_fanout_workers(): number
			local raw = trim(ctx.wf_subtasks:get())
			if raw == "" then
				return 1
			end
			local n = 0
			for line in string.gmatch(raw, "[^\r\n]+") do
				local clean = trim((string.gsub(line, "^[-*%d%.%)]+%s*", "")))
				if clean ~= "" then
					n += 1
					if n >= 8 then
						break
					end
				end
			end
			return math.max(1, n)
		end

		local function launch_footer_summary(): string
			local m = ctx.wf_preset:get()
			local agents_n = if m == "build_review" or m == "compare"
				then 2
				elseif m == "fanout" then count_fanout_workers()
				else 1
			local atts = ctx.launch_attachments:get()
			local n_att = #atts
			local has_prompt = trim(ctx.wf_task:get()) ~= ""
			if not has_prompt and n_att == 0 then
				return zeron.s("deck.composer.footer_ready")
			end
			local agent_label = if agents_n == 1
				then zeron.s("deck.composer.footer_agents_one", { n = agents_n })
				else zeron.s("deck.composer.footer_agents_many", { n = agents_n })
			if n_att == 0 then
				return agent_label
			end
			local all_images = true
			for _, item in atts do
				if not item.is_image then
					all_images = false
					break
				end
			end
			local att_label = if all_images
				then (if n_att == 1
					then zeron.s("deck.composer.footer_images_one", { n = n_att })
					else zeron.s("deck.composer.footer_images_many", { n = n_att }))
				else (if n_att == 1
					then zeron.s("deck.composer.footer_files_one", { n = n_att })
					else zeron.s("deck.composer.footer_files_many", { n = n_att }))
			return `{agent_label} · {att_label}`
		end

		local function save_current_preset()
			local cur = normalize_presets(presets_store:peek())
			if #cur >= MAX_QUICK_PRESETS then
				zeron.toast(zeron.s("deck.composer.presets_max_toast"))
				return
			end
			local m = ctx.wf_preset:peek()
			local p_h = ctx.wf_primary_harness:peek()
			local p_c = trim(ctx.wf_primary_custom:peek())
			local p_m = trim(ctx.wf_primary_model:peek())
			local p_e = trim(ctx.wf_primary_effort:peek())
			local s_h = ctx.wf_secondary_harness:peek()
			local s_c = trim(ctx.wf_secondary_custom:peek())
			local s_m = trim(ctx.wf_secondary_model:peek())
			local s_e = trim(ctx.wf_secondary_effort:peek())
			local p_eff_h = if p_c ~= "" then p_c else p_h
			local s_eff_h = if s_c ~= "" then s_c else s_h
			local full_name = build_preset_label(m, p_eff_h, p_m, s_eff_h, s_m)
			local short_name, _ = S.utf8_truncate(full_name, 26)
			local entry: QuickPreset = {
				id = tostring(os.time()) .. "_" .. tostring(#cur + 1),
				name = short_name,
				preset = m,
				primary_harness = p_h,
				primary_custom = p_c,
				primary_model = p_m,
				primary_effort = p_e,
				secondary_harness = s_h,
				secondary_custom = s_c,
				secondary_model = s_m,
				secondary_effort = s_e,
			}
			table.insert(cur, entry)
			presets_store:set(cur)
			presets_rev:set(presets_rev:peek() + 1)
			zeron.toast(zeron.s("deck.composer.presets_saved_toast"))
		end

		local function remove_preset(preset_id: string)
			local cur = normalize_presets(presets_store:peek())
			local next_list: { QuickPreset } = {}
			for _, item in cur do
				if item.id ~= preset_id then
					table.insert(next_list, item)
				end
			end
			presets_store:set(next_list)
			presets_rev:set(presets_rev:peek() + 1)
		end

		local function apply_preset(p: QuickPreset)
			ctx.wf_preset:set(p.preset)
			ctx.wf_primary_harness:set(p.primary_harness)
			ctx.wf_primary_custom:set(p.primary_custom or "")
			ctx.wf_primary_model:set(p.primary_model)
			ctx.wf_primary_effort:set(p.primary_effort)
			ctx.wf_secondary_harness:set(p.secondary_harness)
			ctx.wf_secondary_custom:set(p.secondary_custom or "")
			ctx.wf_secondary_model:set(p.secondary_model)
			ctx.wf_secondary_effort:set(p.secondary_effort)
			zeron.toast(zeron.s("deck.composer.presets_applied_toast", { name = p.name }))
		end

		local function agent_picker_row(
			badge_text: string | () -> string,
			badge_tone: "accent" | "info",
			harness_state: State<string>,
			custom_state: State<string>,
			model_state: State<string?>,
			effort_state: State<string>
		): Node
			return ui.row {
				w_full = true,
				items = "center",
				gap = "$space.2",
				ui.row {
					w = 88,
					shrink = 0,
					items = "center",
					Badge.Badge {
						badge_text,
						tone = badge_tone,
						size = "sm",
					},
				},
				ui.column {
					w = 136,
					shrink = 0,
					Select {
						value = harness_state,
						options = function()
							return client.harness_options(true)
						end,
						name = zeron.s("deck.composer.label_harness"),
						size = "sm",
						w_full = true,
						on_change = function()
							model_state:set("")
							effort_state:set("")
						end,
					},
				},
				ui.column {
					grow = 1,
					min_w = 130,
					S.model_dropdown(model_state, harness_state, custom_state, effort_state),
				},
				S.effort_select(effort_state, harness_state, model_state, custom_state, 96),
			}
		end

		return ui.column {
			w_full = true,
			bg = "$zeron.menu.solid",
			rounded = "$radius.lg",
			border = 1,
			border_color = "$border.strong",
			p = "$space.3",
			gap = "$space.2",

			-- 1. Top row: 4-Mode Segmented control + "+ Options" toggle
			ui.row {
				w_full = true,
				items = "center",
				justify = "between",
				gap = "$space.2",
				ui.row {
					grow = 1,
					min_w = 0,
					Segmented {
						value = ctx.wf_preset,
						options = composer_modes,
						fill = true,
						label = zeron.s("deck.composer.title"),
					},
				},
				Button {
					size = "xs",
					tone = "ghost",
					on_click = function()
						ctx.wf_options_open:set(not ctx.wf_options_open:peek())
					end,
					Icon { name = "settings", size = 11 },
					function(): string
						return if ctx.wf_options_open:get()
							then zeron.s("deck.composer.options_hide")
							else zeron.s("deck.composer.options_show")
					end,
				},
			},

			-- 2. Compact 1-click Quick Presets Row
			ui.presence(function(): string
				local list = normalize_presets(presets_store:get())
				local parts: { string } = { tostring(presets_rev:get()) }
				for _, p in list do
					table.insert(parts, `{p.id}:{p.name}`)
				end
				return table.concat(parts, "|")
			end, function(): Node
				local list = normalize_presets(presets_store:peek())
				local pills: { Node } = {}
				for _, p in list do
					local preset_item = p
					local tip_parts = {
						mode_short_label(preset_item.preset),
						S.format_harness_model(
							if preset_item.primary_custom ~= "" then preset_item.primary_custom else preset_item.primary_harness,
							preset_item.primary_model
						),
					}
					if preset_item.primary_effort ~= "" then
						table.insert(tip_parts, preset_item.primary_effort)
					end
					table.insert(
						pills,
						ui.row {
							shrink = 0,
							h = 22,
							pl = "$space.2",
							pr = 4,
							gap = "$space.1",
							items = "center",
							rounded = "$radius.md",
							bg = "$zeron.window",
							border = 1,
							border_color = "$border.subtle",
							tooltip = table.concat(tip_parts, " · "),
							context_menu = function(): { Node }
								return {
									ui.button {
										w_full = true,
										h = 26,
										px = "$space.2",
										items = "center",
										gap = "$space.2",
										on_click = function()
											remove_preset(preset_item.id)
										end,
										Icon { name = "trash-bin-minimalistic", size = 12, color = "$danger" },
										ui.text {
											zeron.s("deck.composer.presets_remove"),
											text_size = "$font.size.xs",
											color = "$danger",
										},
									},
								}
							end,
							ui.button {
								h = 20,
								items = "center",
								gap = "$space.1",
								cursor = "pointer",
								on_click = function()
									apply_preset(preset_item)
								end,
								ui.text {
									preset_item.name,
									max_w = 128,
									truncate = true,
									text_size = "$font.size.xs",
									weight = "$font.weight.medium",
									color = "$text.primary",
								},
							},
							ui.button {
								w = 14,
								h = 14,
								rounded = "$radius.sm",
								items = "center",
								justify = "center",
								hover = { bg = "$zeron.menu.solid" },
								cursor = "pointer",
								tooltip = zeron.s("deck.composer.presets_remove"),
								on_click = function()
									remove_preset(preset_item.id)
								end,
								Icon { name = "close", size = 9, color = "$text.tertiary" },
							},
						}
					)
				end

				return ui.row {
					w_full = true,
					items = "center",
					justify = "between",
					gap = "$space.2",
					ui.row {
						grow = 1,
						min_w = 0,
						flex_wrap = true,
						items = "center",
						gap = "$space.1",
						ui.row {
							shrink = 0,
							items = "center",
							gap = 3,
							pr = 2,
							Icon { name = "star", size = 11, color = "$accent" },
							ui.text {
								zeron.s("deck.composer.presets_label"),
								text_size = "$font.size.xs",
								color = "$text.tertiary",
							},
						},
						if #pills > 0
							then ui.row {
								grow = 1,
								min_w = 0,
								flex_wrap = true,
								items = "center",
								gap = "$space.1",
								table.unpack(pills),
							}
							else ui.text {
								zeron.s("deck.composer.presets_empty"),
								grow = 1,
								min_w = 0,
								truncate = true,
								text_size = "$font.size.xs",
								color = "$text.tertiary",
							},
					},
					Button {
						size = "xs",
						tone = "ghost",
						disabled = #list >= MAX_QUICK_PRESETS,
						on_click = save_current_preset,
						zeron.s("deck.composer.presets_save"),
					},
				}
			end, { w_full = true }),

			-- 3. Prompt TextArea (`$zeron.window`) + Reference Image Attachment Bar
			S.build_attachment_prompt_box({
				text_state = ctx.wf_task,
				placeholder = function(): string
					local m = ctx.wf_preset:get()
					if m == "build_review" then
						return zeron.s("deck.composer.quick_placeholder_build_review")
					elseif m == "fanout" then
						return zeron.s("deck.composer.quick_placeholder_fanout")
					elseif m == "compare" then
						return zeron.s("deck.composer.quick_placeholder_compare")
					end
					return zeron.s("deck.composer.quick_placeholder_captain")
				end,
				rows = 2,
				max_rows = 4,
				min_height = 54,
				attachments = ctx.launch_attachments,
				hovering = ctx.launch_att_hover,
				path_open = ctx.launch_att_open,
				path_text = ctx.launch_att_path,
				on_key = ctx.on_key_prompt,
			}),

			-- Parallel Swarm Subtasks (only when mode == "fanout")
			ui.show(function(): boolean
				return ctx.wf_preset:get() == "fanout"
			end, ui.column {
				w_full = true,
				gap = "$space.1",
				ui.text {
					zeron.s("deck.composer.subtasks_label"),
					text_size = "$font.size.xs",
					color = "$text.secondary",
				},
				S.solid_textarea_box(
					TextArea {
						value = ctx.wf_subtasks,
						placeholder = zeron.s("deck.composer.subtasks_placeholder"),
						rows = 2,
						max_rows = 4,
						size = "sm",
						w_full = true,
					},
					48
				),
			}),

			divider(),

			-- 4. Project Row (PLACED DIRECTLY ABOVE Agent & Model Rows across ALL 4 modes)
			ui.row {
				w_full = true,
				items = "center",
				gap = "$space.2",
				ui.row {
					w = 88,
					shrink = 0,
					items = "center",
					gap = "$space.1",
					Icon { name = "folder", size = 13, color = "$text.tertiary" },
					ui.text {
						zeron.s("deck.composer.label_project"),
						text_size = "$font.size.xs",
						weight = "$font.weight.medium",
						color = "$text.secondary",
					},
				},
				ui.column {
					grow = 1,
					min_w = 0,
					Select {
						value = ctx.wf_project,
						options = function()
							return client.project_options()
						end,
						name = zeron.s("deck.composer.label_project"),
						size = "sm",
						w_full = true,
					},
				},
			},

			-- 5a. Agent & Model & Effort Row for 1-Agent Modes (`fanout` / `captain`)
			ui.show(function(): boolean
				local m = ctx.wf_preset:get()
				return m == "fanout" or m == "captain"
			end, agent_picker_row(
				function(): string
					return if ctx.wf_preset:get() == "captain"
						then zeron.s("deck.composer.stage_captain")
						else zeron.s("deck.composer.stage_swarm")
				end,
				"accent",
				ctx.wf_primary_harness,
				ctx.wf_primary_custom,
				ctx.wf_primary_model,
				ctx.wf_primary_effort
			)),

			-- 5b. Agent & Model & Effort Rows for 2-Agent Modes (`build_review` / `compare`)
			ui.show(function(): boolean
				local m = ctx.wf_preset:get()
				return m == "build_review" or m == "compare"
			end, ui.column {
				w_full = true,
				gap = "$space.2",
				agent_picker_row(
					function(): string
						return if ctx.wf_preset:get() == "compare"
							then zeron.s("deck.composer.stage_candidate_a")
							else zeron.s("deck.composer.stage_builder")
					end,
					"accent",
					ctx.wf_primary_harness,
					ctx.wf_primary_custom,
					ctx.wf_primary_model,
					ctx.wf_primary_effort
				),
				agent_picker_row(
					function(): string
						return if ctx.wf_preset:get() == "compare"
							then zeron.s("deck.composer.stage_candidate_b")
							else zeron.s("deck.composer.stage_reviewer")
					end,
					"info",
					ctx.wf_secondary_harness,
					ctx.wf_secondary_custom,
					ctx.wf_secondary_model,
					ctx.wf_secondary_effort
				),
			}),

			-- 6. Optional "+ Options" drawer (`$zeron.window` sunken well)
			ui.show(function(): boolean
				return ctx.wf_options_open:get()
			end, ui.column {
				w_full = true,
				gap = "$space.2",
				p = "$space.2",
				rounded = "$radius.md",
				bg = "$zeron.window",
				border = 1,
				border_color = "$border.subtle",
				ui.row {
					w_full = true,
					flex_wrap = true,
					gap = "$space.2",
					ui.column {
						grow = 1,
						basis = 0,
						min_w = 180,
						gap = "$space.1",
						Text {
							zeron.s("deck.composer.label_captain_name"),
							style = "caption",
							tone = "secondary",
						},
						TextField {
							value = ctx.wf_captain_name,
							placeholder = zeron.s("deck.composer.captain_name_placeholder"),
							size = "sm",
							w_full = true,
						},
					},
					ui.show(function(): boolean
						return ctx.wf_preset:get() ~= "captain"
					end, ui.column {
						grow = 1,
						basis = 0,
						min_w = 180,
						gap = "$space.1",
						Text {
							zeron.s("deck.composer.label_parent_captain"),
							style = "caption",
							tone = "secondary",
						},
						Select {
							value = ctx.wf_captain_id,
							options = function()
								return S.captain_picker_options(true)
							end,
							size = "sm",
							w_full = true,
						},
					}),
				},
				ui.column {
					w_full = true,
					gap = "$space.1",
					Text {
						zeron.s("deck.composer.label_shared_rules"),
						style = "caption",
						tone = "secondary",
					},
					TextField {
						value = ctx.wf_rules,
						placeholder = zeron.s("deck.composer.rules_placeholder"),
						size = "sm",
						w_full = true,
					},
				},
				ui.row {
					w_full = true,
					flex_wrap = true,
					gap = "$space.2",
					ui.column {
						grow = 1,
						basis = 0,
						min_w = 180,
						gap = "$space.1",
						Text {
							zeron.s("deck.composer.label_custom_harness"),
							style = "caption",
							tone = "secondary",
						},
						TextField {
							value = ctx.wf_primary_custom,
							placeholder = zeron.s("deck.composer.custom_harness_placeholder"),
							size = "sm",
							w_full = true,
						},
					},
					ui.show(function(): boolean
						local m = ctx.wf_preset:get()
						return m == "build_review" or m == "compare"
					end, ui.column {
						grow = 1,
						basis = 0,
						min_w = 180,
						gap = "$space.1",
						Text {
							zeron.s("deck.composer.label_custom_secondary"),
							style = "caption",
							tone = "secondary",
						},
						TextField {
							value = ctx.wf_secondary_custom,
							placeholder = zeron.s("deck.composer.custom_secondary_placeholder"),
							size = "sm",
							w_full = true,
						},
					}),
				},
				ui.row {
					w_full = true,
					items = "center",
					justify = "between",
					gap = "$space.2",
					pt = "$space.1",
					ui.column {
						grow = 1,
						min_w = 0,
						gap = 0,
						ui.text {
							zeron.s("deck.composer.auto_report_label"),
							text_size = "$font.size.xs",
							weight = "$font.weight.medium",
							color = "$text.primary",
						},
						ui.text {
							zeron.s("deck.composer.auto_report_hint"),
							text_size = "$font.size.xs",
							color = "$text.tertiary",
							truncate = true,
						},
					},
					Switch { value = ctx.wf_auto_report, label = zeron.s("deck.composer.auto_report_label") },
				},
			}),

			divider(),

			-- 7. Clean bottom Launch footer row
			ui.row {
				w_full = true,
				items = "center",
				justify = "between",
				gap = "$space.2",
				ui.text {
					launch_footer_summary,
					grow = 1,
					min_w = 0,
					truncate = true,
					text_size = "$font.size.xs",
					color = "$text.tertiary",
					tabular = true,
				},
				ui.row {
					shrink = 0,
					items = "center",
					gap = "$space.2",
					ui.text {
						zeron.s("deck.composer.shortcut_hint"),
						text_size = "$font.size.xs",
						color = "$text.tertiary",
					},
					Button {
						tone = "primary",
						size = "sm",
						busy = ctx.wf_busy,
						disabled = ctx.wf_busy,
						on_click = ctx.submit_composer,
						Icon { name = "action-play", size = 12 },
						function(): string
							return if ctx.wf_preset:get() == "captain"
								then zeron.s("deck.composer.launch_captain")
								else zeron.s("deck.composer.launch_mission")
						end,
					},
				},
			},
		}
	end
end
