--!strict
-- Inline solid sub-panels for Captain Deck (`edit`, `spawn`, `attach`, `steer`,
-- `delete`, `clear_all`). Zero nested modal dialogs.

local Badge = require("@ds/badge")
local Button = require("@ds/button")
local Icon = require("@ds/icon")
local Select = require("@ds/select")
local Switch = require("@ds/switch")
local TextArea = require("@ds/text_area")
local TextField = require("@ds/text_field")

export type PanelsContext = {
	close_panel: () -> (),
	on_key_prompt: ((e: any) -> boolean?)?,
	captain_count: () -> number,
	worker_count: () -> number,
	event_count: () -> number,

	-- Edit Captain
	ec_name: State<string>,
	ec_mission: State<string>,
	ec_rules: State<string>,
	ec_digest: State<string>,
	ec_auto_report: State<boolean>,
	ec_sched_mins: State<string>,
	ec_sched_prompt: State<string>,
	ec_busy: State<boolean>,
	submit_edit_captain: () -> (),

	-- Spawn Worker
	sw_captain_name: State<string>,
	sw_role: State<string>,
	sw_task: State<string>,
	sw_prompt: State<string>,
	sw_harness: State<string>,
	sw_custom_harness: State<string>,
	sw_model: State<string?>,
	sw_effort: State<string>,
	sw_project: State<string>,
	sw_enable_handoff: State<boolean>,
	sw_handoff_role: State<string>,
	sw_handoff_harness: State<string>,
	sw_handoff_prompt: State<string>,
	sw_busy: State<boolean>,
	spawn_attachments: State<{ any }>,
	sw_att_hover: State<boolean>,
	sw_att_open: State<boolean>,
	sw_att_path: State<string>,
	submit_spawn_worker: () -> (),

	-- Attach Chat
	at_chat_id: State<string>,
	at_chat_title: State<string>,
	at_captain_id: State<string>,
	at_role: State<string>,
	at_task: State<string>,
	at_busy: State<boolean>,
	submit_attach: () -> (),

	-- Steer Worker
	st_worker_title: State<string>,
	st_worker_role: State<string>,
	st_captain_name: State<string>,
	st_status: State<string>,
	st_text: State<string>,
	st_busy: State<boolean>,
	steer_attachments: State<{ any }>,
	st_att_hover: State<boolean>,
	st_att_open: State<boolean>,
	st_att_path: State<string>,
	submit_steer: (mode: string) -> (),

	-- Delete Captain
	del_name: State<string>,
	del_crew_count: State<number>,
	del_busy: State<boolean>,
	submit_delete_captain: () -> (),

	-- Clear All
	clear_events_opt: State<boolean>,
	clear_all_busy: State<boolean>,
	submit_clear_all: () -> (),
}

return function(zeron: any, client: any, S: any): (kind: string, ctx: PanelsContext) -> Node
	local divider = S.divider
	local solid_textarea_box = S.solid_textarea_box
	local field_block = S.field_block
	local compact_status_label = S.compact_status_label
	local ROLES = S.ROLES

	local function build_subpanel_shell(
		ctx: PanelsContext,
		title: string | () -> string,
		description: string,
		footer_actions: Node,
		body: Node,
		title_icon: { name: string, color: string }?,
		footer_hint: string?
	): Node
		return ui.column {
			w_full = true,
			bg = "$zeron.menu.solid",
			rounded = "$radius.lg",
			border = 1,
			border_color = "$border.strong",
			overflow = "hidden",

			-- Header with clean `← Back`
			ui.row {
				w_full = true,
				px = "$space.3",
				py = "$space.2",
				bg = "$zeron.menu.solid",
				items = "center",
				justify = "between",
				gap = "$space.2",
				ui.row {
					grow = 1,
					min_w = 0,
					items = "center",
					gap = "$space.2",
					Button {
						size = "xs",
						tone = "ghost",
						on_click = ctx.close_panel,
						Icon { name = "arrow-left", size = 12 },
						zeron.s("dialogs.back"),
					},
					if title_icon
						then Icon { name = title_icon.name :: any, size = 14, color = title_icon.color }
						else nil,
					ui.column {
						grow = 1,
						min_w = 0,
						gap = 0,
						ui.text {
							title,
							weight = "$font.weight.semibold",
							text_size = "$font.size.sm",
							color = "$text.primary",
							truncate = true,
						},
						ui.text {
							description,
							text_size = "$font.size.xs",
							color = "$text.tertiary",
							truncate = true,
						},
					},
				},
			},
			divider(),

			-- Form Body
			ui.column {
				w_full = true,
				p = "$space.3",
				gap = "$space.2",
				bg = "$zeron.menu.solid",
				body,
			},
			divider(),

			-- Footer Actions
			ui.row {
				w_full = true,
				px = "$space.3",
				py = "$space.2",
				bg = "$zeron.menu.solid",
				justify = if footer_hint and footer_hint ~= "" then "between" else "end",
				items = "center",
				gap = "$space.2",
				if footer_hint and footer_hint ~= ""
					then ui.text {
						footer_hint,
						text_size = "$font.size.xs",
						color = "$text.tertiary",
						truncate = true,
					}
					else nil,
				footer_actions,
			},
		}
	end

	return function(kind: string, ctx: PanelsContext): Node
		if kind == "edit" then
			return build_subpanel_shell(
				ctx,
				function(): string
					return `Edit Captain · {ctx.ec_name:get()}`
				end,
				"Update mission, shared rules, live digest, and schedule.",
				ui.row {
					gap = "$space.2",
					items = "center",
					Button { tone = "ghost", size = "sm", on_click = ctx.close_panel, zeron.s("dialogs.cancel") },
					Button {
						tone = "primary",
						size = "sm",
						busy = ctx.ec_busy,
						disabled = ctx.ec_busy,
						on_click = ctx.submit_edit_captain,
						zeron.s("dialogs.save"),
					},
				},
				ui.column {
					w_full = true,
					gap = "$space.2",
					ui.row {
						w_full = true,
						flex_wrap = true,
						gap = "$space.2",
						ui.column {
							grow = 1,
							basis = 0,
							min_w = 180,
							field_block("Captain Name", TextField { value = ctx.ec_name, size = "sm", w_full = true }),
						},
						ui.column {
							grow = 2,
							basis = 0,
							min_w = 220,
							field_block(
								zeron.s("inspector.mission"),
								TextField {
									value = ctx.ec_mission,
									placeholder = "What goal does this Captain own?",
									size = "sm",
									w_full = true,
								}
							),
						},
					},
					field_block(
						zeron.s("inspector.rules"),
						solid_textarea_box(
							TextArea {
								value = ctx.ec_rules,
								placeholder = "Prepended to every worker spawned under this Captain…",
								rows = 2,
								max_rows = 5,
								size = "sm",
								w_full = true,
							}
						)
					),
					field_block(
						zeron.s("inspector.digest"),
						solid_textarea_box(
							TextArea {
								value = ctx.ec_digest,
								placeholder = "Current progress summary or working notes…",
								rows = 3,
								max_rows = 6,
								size = "sm",
								w_full = true,
							}
						)
					),
					ui.row {
						w_full = true,
						items = "center",
						justify = "between",
						p = "$space.2",
						rounded = "$radius.md",
						bg = "$zeron.window",
						border = 1,
						border_color = "$border.subtle",
						ui.column {
							grow = 1,
							min_w = 0,
							gap = 0,
							ui.text {
								"Auto-report to Captain",
								text_size = "$font.size.xs",
								weight = "$font.weight.medium",
								color = "$text.primary",
							},
							ui.text {
								"Send worker completion summaries back to this Captain chat.",
								text_size = "$font.size.xs",
								color = "$text.tertiary",
								truncate = true,
							},
						},
						Switch { value = ctx.ec_auto_report, label = "Auto-report" },
					},
					ui.row {
						w_full = true,
						flex_wrap = true,
						gap = "$space.2",
						ui.column {
							w = 150,
							shrink = 0,
							field_block(
								"Wake (mins, 0=off)",
								TextField { value = ctx.ec_sched_mins, placeholder = "0 or e.g. 60", size = "sm", w_full = true }
							),
						},
						ui.column {
							grow = 1,
							min_w = 200,
							field_block(
								"Scheduled Wake Prompt",
								TextField {
									value = ctx.ec_sched_prompt,
									placeholder = "Check crew reports and update digest.",
									size = "sm",
									w_full = true,
								}
							),
						},
					},
				}
			)
		elseif kind == "spawn" then
			return build_subpanel_shell(
				ctx,
				function(): string
					return `Spawn Worker · {ctx.sw_captain_name:get()}`
				end,
				"Start a worker chat on any harness/model/effort under this Captain.",
				ui.row {
					gap = "$space.2",
					items = "center",
					Button { tone = "ghost", size = "sm", on_click = ctx.close_panel, zeron.s("dialogs.cancel") },
					Button {
						tone = "primary",
						size = "sm",
						busy = ctx.sw_busy,
						disabled = ctx.sw_busy,
						on_click = ctx.submit_spawn_worker,
						Icon { name = "action-play", size = 12 },
						zeron.s("dialogs.spawn"),
					},
				},
				ui.column {
					w_full = true,
					gap = "$space.2",
					ui.row {
						w_full = true,
						flex_wrap = true,
						gap = "$space.2",
						ui.column {
							grow = 1,
							basis = 0,
							min_w = 140,
							field_block("Role", Select { value = ctx.sw_role, options = ROLES, size = "sm", w_full = true }),
						},
						ui.column {
							grow = 1,
							basis = 0,
							min_w = 160,
							field_block(
								"Project",
								Select {
									value = ctx.sw_project,
									options = function()
										return client.project_options()
									end,
									size = "sm",
									w_full = true,
								}
							),
						},
					},
					ui.row {
						w_full = true,
						items = "end",
						gap = "$space.2",
						ui.column {
							w = 140,
							shrink = 0,
							field_block(
								zeron.s("deck.composer.label_harness"),
								Select {
									value = ctx.sw_harness,
									options = function()
										return client.harness_options(true)
									end,
									size = "sm",
									w_full = true,
									on_change = function()
										ctx.sw_model:set("")
										ctx.sw_effort:set("")
									end,
								}
							),
						},
						ui.column {
							grow = 1,
							min_w = 140,
							field_block(
								zeron.s("deck.composer.label_model"),
								S.model_dropdown(ctx.sw_model, ctx.sw_harness, ctx.sw_custom_harness, ctx.sw_effort)
							),
						},
						ui.column {
							w = 96,
							shrink = 0,
							field_block(
								zeron.s("deck.composer.label_effort"),
								S.effort_select(ctx.sw_effort, ctx.sw_harness, ctx.sw_model, ctx.sw_custom_harness, 96)
							),
						},
					},
					TextField {
						value = ctx.sw_custom_harness,
						placeholder = "Optional custom harness ID (e.g. acp.gemini, hermes, pi)",
						size = "sm",
						w_full = true,
					},
					field_block(
						"Task & Prompt",
						ui.column {
							w_full = true,
							gap = "$space.1",
							TextField {
								value = ctx.sw_task,
								placeholder = "Short title shown in Crew list",
								size = "sm",
								w_full = true,
							},
							S.build_attachment_prompt_box({
								text_state = ctx.sw_prompt,
								placeholder = "Clear instructions for this worker…",
								rows = 3,
								max_rows = 6,
								min_height = 68,
								attachments = ctx.spawn_attachments,
								hovering = ctx.sw_att_hover,
								path_open = ctx.sw_att_open,
								path_text = ctx.sw_att_path,
								on_key = ctx.on_key_prompt,
							}),
						}
					),
					ui.row {
						w_full = true,
						items = "center",
						justify = "between",
						p = "$space.2",
						rounded = "$radius.md",
						bg = "$zeron.window",
						border = 1,
						border_color = "$border.subtle",
						ui.column {
							grow = 1,
							min_w = 0,
							gap = 0,
							ui.text {
								"Auto-handoff on completion",
								text_size = "$font.size.xs",
								weight = "$font.weight.medium",
								color = "$text.primary",
							},
							ui.text {
								"Automatically spawn a follow-up reviewer when finished.",
								text_size = "$font.size.xs",
								color = "$text.tertiary",
								truncate = true,
							},
						},
						Switch { value = ctx.sw_enable_handoff, label = "Enable handoff" },
					},
					ui.show(function(): boolean
						return ctx.sw_enable_handoff:get()
					end, ui.column {
						w_full = true,
						p = "$space.2",
						gap = "$space.2",
						rounded = "$radius.md",
						bg = "$zeron.window",
						border = 1,
						border_color = "$border.subtle",
						ui.row {
							w_full = true,
							gap = "$space.2",
							ui.column {
								grow = 1,
								basis = 0,
								Select { value = ctx.sw_handoff_role, options = ROLES, size = "sm", w_full = true },
							},
							ui.column {
								grow = 1,
								basis = 0,
								Select {
									value = ctx.sw_handoff_harness,
									options = function()
										return client.harness_options(true)
									end,
									size = "sm",
									w_full = true,
								},
							},
						},
						TextArea {
							value = ctx.sw_handoff_prompt,
							rows = 2,
							max_rows = 5,
							size = "sm",
							w_full = true,
						},
					}),
				}
			)
		elseif kind == "attach" then
			return build_subpanel_shell(
				ctx,
				"Attach Chat as Worker",
				"Link an existing Zeron chat under a Captain to track its turns.",
				ui.row {
					gap = "$space.2",
					items = "center",
					Button { tone = "ghost", size = "sm", on_click = ctx.close_panel, zeron.s("dialogs.cancel") },
					Button {
						tone = "primary",
						size = "sm",
						busy = ctx.at_busy,
						disabled = ctx.at_busy,
						on_click = ctx.submit_attach,
						Icon { name = "git-branch", size = 12 },
						zeron.s("dialogs.attach"),
					},
				},
				ui.column {
					w_full = true,
					gap = "$space.2",
					ui.row {
						w_full = true,
						flex_wrap = true,
						gap = "$space.2",
						ui.column {
							grow = 1,
							basis = 0,
							min_w = 180,
							field_block(
								"Parent Captain",
								Select {
									value = ctx.at_captain_id,
									options = function()
										return S.captain_picker_options(false)
									end,
									size = "sm",
									w_full = true,
								}
							),
						},
						ui.column {
							grow = 1,
							basis = 0,
							min_w = 180,
							field_block(
								"Chat Session",
								Select {
									value = ctx.at_chat_id,
									options = function()
										return S.unassigned_chat_options()
									end,
									size = "sm",
									w_full = true,
									on_change = function(next_id: string)
										local title = client.session_title(next_id)
										ctx.at_chat_title:set(title)
										ctx.at_task:set(title)
									end,
								}
							),
						},
					},
					ui.row {
						w_full = true,
						flex_wrap = true,
						gap = "$space.2",
						ui.column {
							w = 160,
							shrink = 0,
							field_block("Worker Role", Select { value = ctx.at_role, options = ROLES, size = "sm", w_full = true }),
						},
						ui.column {
							grow = 1,
							min_w = 180,
							field_block("Task Label", TextField { value = ctx.at_task, size = "sm", w_full = true }),
						},
					},
				}
			)
		elseif kind == "steer" then
			return build_subpanel_shell(
				ctx,
				function(): string
					return `{zeron.s("dialogs.steer_title")} · {ctx.st_worker_title:get()}`
				end,
				zeron.s("dialogs.steer_desc"),
				ui.row {
					gap = "$space.2",
					items = "center",
					Button { tone = "ghost", size = "sm", on_click = ctx.close_panel, zeron.s("dialogs.cancel") },
					Button {
						tone = "secondary",
						size = "sm",
						busy = ctx.st_busy,
						disabled = ctx.st_busy,
						on_click = function()
							ctx.submit_steer("queue")
						end,
						zeron.s("dialogs.queue"),
					},
					Button {
						tone = "primary",
						size = "sm",
						busy = ctx.st_busy,
						disabled = ctx.st_busy,
						on_click = function()
							ctx.submit_steer("steer")
						end,
						Icon { name = "chat-round-line", size = 12 },
						zeron.s("dialogs.steer_now"),
					},
				},
				ui.column {
					w_full = true,
					gap = "$space.2",
					ui.row {
						w_full = true,
						px = "$space.2",
						py = "$space.2",
						rounded = "$radius.md",
						bg = "$zeron.window",
						border = 1,
						border_color = "$border.subtle",
						items = "center",
						justify = "between",
						gap = "$space.2",
						ui.row {
							grow = 1,
							min_w = 0,
							items = "center",
							gap = "$space.2",
							ui.row {
								shrink = 0,
								h = 16,
								px = "$space.1",
								rounded = "$radius.sm",
								bg = "$zeron.primary.bg",
								color = "$zeron.primary.text",
								items = "center",
								ui.text {
									function(): string
										return ctx.st_worker_role:get()
									end,
									color = "$zeron.primary.text",
									text_size = "$font.size.xs",
									weight = "$font.weight.medium",
								},
							},
							ui.text {
								function(): string
									return `Crew of {ctx.st_captain_name:get()}`
								end,
								grow = 1,
								min_w = 0,
								truncate = true,
								text_size = "$font.size.xs",
								color = "$text.secondary",
							},
						},
						Badge.Badge {
							function(): string
								return compact_status_label(ctx.st_status:get())
							end,
							tone = "neutral",
							size = "sm",
						},
					},
					field_block(
						"Message",
						S.build_attachment_prompt_box({
							text_state = ctx.st_text,
							placeholder = zeron.s("inspector.steer_placeholder"),
							rows = 3,
							max_rows = 6,
							min_height = 76,
							attachments = ctx.steer_attachments,
							hovering = ctx.st_att_hover,
							path_open = ctx.st_att_open,
							path_text = ctx.st_att_path,
							on_key = ctx.on_key_prompt,
						})
					),
				},
				nil,
				zeron.s("dialogs.steer_shortcut_hint")
			)
		elseif kind == "clear_all" then
			return build_subpanel_shell(
				ctx,
				zeron.s("dialogs.clear_all_title"),
				zeron.s("dialogs.clear_all_desc"),
				ui.row {
					gap = "$space.2",
					items = "center",
					Button { tone = "ghost", size = "sm", on_click = ctx.close_panel, zeron.s("dialogs.cancel") },
					Button {
						tone = "danger",
						size = "sm",
						busy = ctx.clear_all_busy,
						disabled = ctx.clear_all_busy,
						on_click = ctx.submit_clear_all,
						Icon { name = "trash-bin-minimalistic", size = 12 },
						zeron.s("dialogs.clear_all_confirm"),
					},
				},
				ui.column {
					w_full = true,
					gap = "$space.2",
					ui.row {
						w_full = true,
						p = "$space.2",
						rounded = "$radius.md",
						bg = "$zeron.window",
						border = 1,
						border_color = "$border.subtle",
						items = "center",
						gap = "$space.2",
						Icon { name = "users-group-rounded", size = 14, color = "$danger" },
						ui.text {
							function(): string
								return zeron.s("dialogs.clear_all_counts", {
									captains = ctx.captain_count(),
									workers = ctx.worker_count(),
									events = ctx.event_count(),
								})
							end,
							grow = 1,
							min_w = 0,
							text_size = "$font.size.xs",
							weight = "$font.weight.semibold",
							color = "$text.primary",
							tabular = true,
							wrap = true,
						},
					},
					ui.row {
						w_full = true,
						items = "center",
						justify = "between",
						p = "$space.2",
						rounded = "$radius.md",
						bg = "$zeron.window",
						border = 1,
						border_color = "$border.subtle",
						gap = "$space.2",
						ui.column {
							grow = 1,
							min_w = 0,
							gap = 0,
							ui.text {
								zeron.s("dialogs.clear_all_events_label"),
								text_size = "$font.size.xs",
								weight = "$font.weight.medium",
								color = "$text.primary",
							},
							ui.text {
								zeron.s("dialogs.clear_all_events_hint"),
								text_size = "$font.size.xs",
								color = "$text.tertiary",
								truncate = true,
							},
						},
						Switch { value = ctx.clear_events_opt, label = zeron.s("dialogs.clear_all_events_label") },
					},
					ui.column {
						w_full = true,
						p = "$space.3",
						rounded = "$radius.md",
						bg = "$zeron.window",
						border = 1,
						border_color = "$warning",
						ui.text {
							zeron.s("dialogs.clear_all_note"),
							text_size = "$font.size.xs",
							color = "$text.secondary",
							wrap = true,
						},
					},
				},
				{ name = "trash-bin-minimalistic", color = "$danger" }
			)
		end

		-- kind == "delete"
		return build_subpanel_shell(
			ctx,
			zeron.s("dialogs.delete_title"),
			zeron.s("dialogs.delete_desc"),
			ui.row {
				gap = "$space.2",
				items = "center",
				Button { tone = "ghost", size = "sm", on_click = ctx.close_panel, zeron.s("dialogs.cancel") },
				Button {
					tone = "danger",
					size = "sm",
					busy = ctx.del_busy,
					disabled = ctx.del_busy,
					on_click = ctx.submit_delete_captain,
					Icon { name = "trash-bin-minimalistic", size = 12 },
					zeron.s("dialogs.delete_confirm"),
				},
			},
			ui.column {
				w_full = true,
				p = "$space.3",
				gap = "$space.2",
				rounded = "$radius.md",
				bg = "$zeron.window",
				border = 1,
				border_color = "$warning",
				ui.text {
					function(): string
						return `Remove "{ctx.del_name:get()}" from Captain Deck?`
					end,
					text_size = "$font.size.sm",
					weight = "$font.weight.semibold",
					color = "$text.primary",
					wrap = true,
				},
				ui.text {
					function(): string
						local n = ctx.del_crew_count:get()
						if n > 0 then
							return `This will demote the Captain and detach {n} worker chat(s). Your underlying Zeron chat histories will NOT be deleted.`
						end
						return "This will demote the Captain from orchestration tracking. Your underlying Zeron chat history will NOT be deleted."
					end,
					text_size = "$font.size.xs",
					color = "$text.secondary",
					wrap = true,
				},
			}
		)
	end
end
