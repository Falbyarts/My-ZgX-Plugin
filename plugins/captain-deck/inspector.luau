--!strict
-- Captain Deck v2 — Crew Inspector: monitoring + operational actions only.

local Badge = require("@ds/badge")
local Button = require("@ds/button")
local Select = require("@ds/select")
local Status = require("@ds/status")
local TextArea = require("@ds/text_area")
local TextField = require("@ds/text_field")

local ROLES = {
	{ value = "builder", label = "Builder" },
	{ value = "reviewer", label = "Reviewer" },
	{ value = "worker", label = "Worker" },
	{ value = "verifier", label = "Verifier" },
}

return function(zeron: any, client: any): any
	local function trim(s: any): string
		if type(s) ~= "string" then return "" end
		return (string.gsub(s, "^%s*(.-)%s*$", "%1"))
	end

	return ui.component(function(props: { tab: any }): Node
		local tab = props.tab
		local data = if type(tab) == "table" and type(tab.data) == "table" then tab.data else {}
		local cid = if type(data.captain_id) == "string" then data.captain_id else ""

		local show_spawn = ui.state(false)
		local digest_expanded = ui.state(false)
		local steer_target = ui.state("")
		local steer_text = ui.state("")
		local sp_role = ui.state("worker")
		local sp_harness = ui.state("")
		local sp_task = ui.state("")
		local sp_prompt = ui.state("")

		local function target_captain(): string
			local cap = client.captain_of(cid)
			if cap then return cid end
			local w = client.worker_of(cid)
			if w and type(w.captain_id) == "string" and w.captain_id ~= "" then return w.captain_id end
			for _, c in client.captains_list() do return c.chat_id end
			return cid
		end

		local function spawn_worker()
			local captain_id = target_captain()
			local prompt = client.state and trim(sp_prompt:get()) or ""
			if prompt == "" then
				zeron.toast("Isi prompt worker dulu.")
				return
			end
			client.call("spawn_worker", {
				captain_id = captain_id,
				role = sp_role:get(),
				task = trim(sp_task:get()),
				prompt = prompt,
				harness = sp_harness:get(),
			}, function()
				sp_prompt:set("")
				sp_task:set("")
				show_spawn:set(false)
				zeron.toast(zeron.s("toast.worker_spawned"))
			end)
		end

		local function field(label: string, node: Node): Node
			return ui.column {
				gap = "$space.1",
				ui.text { label, text_size = "$font.size.xs", color = "$text.tertiary" },
				node,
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
				gap = "$space.3",
				ui.presence(function(): string
					local s = client.state:get()
					local cap = client.captain_of(cid)
					if not cap then return "missing:" .. cid end
					local att = client.collect_attention_items(cid, cid)
					return `ok:{cid}:{(type(s) == "table" and tonumber(s.rev) or 0)}:{tostring(cap.status)}:{tostring(show_spawn:get())}:{tostring(digest_expanded:get())}:{steer_target:get()}:{#att}`
				end, function(key: string): Node
					if string.sub(key, 1, 8) == "missing:" then
						return ui.column {
							w_full = true, gap = "$space.2", p = "$space.3",
							ui.text { zeron.s("inspector.not_found"), text_size = "$font.size.sm", color = "$text.secondary" },
							Button { tone = "ghost", size = "sm", on_click = function() client.open_inspector_for_active(zeron.context("panel")) end, "Buka Captain aktif" },
						}
					end

					local active_cid = target_captain()
					local cap = client.captain_of(active_cid) or client.captain_of(cid)
					if not cap then
						return ui.text { zeron.s("inspector.not_found"), color = "$text.secondary" }
					end
					local crew = client.crew_of(active_cid)
					local sum = client.crew_summary(active_cid)
					local attention = client.collect_attention_items(active_cid, cid)
					local digest = trim(cap.digest or "")
					local digest_short = #digest > 140 and (string.sub(digest, 1, 139) .. "…") or digest

					local out: { any } = {}

					-- Header
					table.insert(out, ui.column {
						w_full = true, gap = "$space.2",
						ui.row {
							w_full = true, gap = "$space.2", items = "center",
							Status.StatusIcon { kind = client.status_kind(cap.status) :: any, size = 16 },
							ui.text { cap.name or "Captain", grow = 1, min_w = 0, truncate = true, text_size = "$font.size.lg", weight = "$font.weight.semibold", color = "$text.primary" },
							Badge.Badge { tostring(sum.total) .. " crew", tone = "neutral", size = "sm" },
						},
						ui.row {
							w_full = true, gap = "$space.2", items = "center",
							ui.text { client.format_harness_model(cap.harness, cap.model), grow = 1, min_w = 0, truncate = true, text_size = "$font.size.xs", color = "$text.tertiary" },
							Button { tone = "ghost", size = "xs", on_click = function() pcall(zeron.open, { session = active_cid }) end, "Buka chat" },
							Button {
								tone = "ghost", size = "xs",
								on_click = function()
									client.call("remove_captain", { chat_id = active_cid }, function()
										zeron.toast("Captain dihapus dari pantauan.")
										client.open_inspector_for_active(zeron.context("panel"))
									end)
								end,
								"Hapus",
							},
						},
					})

					-- Mission + rules
					if trim(cap.mission or "") ~= "" then
						table.insert(out, ui.column {
							w_full = true, gap = "$space.1",
							ui.text { zeron.s("inspector.mission"), text_size = "$font.size.xs", color = "$text.tertiary" },
							ui.text { cap.mission, text_size = "$font.size.sm", color = "$text.primary" },
						})
					end
					if trim(cap.rules or "") ~= "" then
						table.insert(out, ui.column {
							w_full = true, gap = "$space.1",
							ui.text { zeron.s("inspector.rules"), text_size = "$font.size.xs", color = "$text.tertiary" },
							ui.text { cap.rules, text_size = "$font.size.sm", color = "$text.secondary" },
						})
					end

					-- Live digest
					if digest ~= "" then
						table.insert(out, ui.column {
							w_full = true, gap = "$space.1",
							ui.row {
								w_full = true, items = "center", gap = "$space.2",
								ui.text { zeron.s("inspector.digest"), grow = 1, text_size = "$font.size.xs", color = "$text.tertiary" },
								Button { tone = "ghost", size = "xs", on_click = function() digest_expanded:set(not digest_expanded:get()) end, digest_expanded:get() and "Tutup" or "Baca" },
							},
							ui.text { if digest_expanded:get() then digest else digest_short, text_size = "$font.size.sm", color = "$text.secondary" },
						})
					end

					-- Needs You (read-only)
					table.insert(out, ui.text {
						zeron.s("inspector.attention_heading") .. ` ({#attention})`,
						text_size = "$font.size.xs", color = "$text.tertiary",
					})
					if #attention == 0 then
						table.insert(out, ui.text { zeron.s("inspector.empty_attention"), text_size = "$font.size.sm", color = "$text.tertiary" })
					else
						for i, item in attention do
							if i > 8 then break end
							table.insert(out, ui.row {
								w_full = true, gap = "$space.2", items = "center",
								Status.StatusIcon { kind = "input", size = 12 },
								ui.column {
									grow = 1, min_w = 0, gap = "2",
									ui.text { item.title or "Perlu perhatian", truncate = true, text_size = "$font.size.sm", color = "$text.primary" },
									ui.text { item.detail or "", truncate = true, text_size = "$font.size.xs", color = "$text.tertiary" },
								},
							})
						end
					end

					-- Quick spawn
					table.insert(out, ui.column {
						w_full = true, gap = "$space.2",
						ui.row {
							w_full = true, items = "center", gap = "$space.2",
							ui.text { zeron.s("inspector.spawn_heading"), grow = 1, text_size = "$font.size.xs", color = "$text.tertiary" },
							Button { tone = "ghost", size = "xs", on_click = function() show_spawn:set(not show_spawn:get()) end, show_spawn:get() and "Tutup" or "+ Worker" },
						},
						ui.show(function(): boolean return show_spawn:get() end, ui.column {
							w_full = true, gap = "$space.2",
							field("Role", Select { value = sp_role, options = ROLES, size = "sm", w_full = true }),
							field("Harness", Select { value = sp_harness, options = function() return client.harness_options(true) end, size = "sm", w_full = true }),
							field("Task", TextField { value = sp_task, placeholder = "Ringkasan tugas", size = "sm", w_full = true }),
							field("Prompt", TextArea { value = sp_prompt, placeholder = "Instruksi untuk worker…", rows = 3, max_rows = 6, size = "sm", w_full = true }),
							ui.row {
								w_full = true, justify = "end",
								Button { tone = "primary", size = "sm", on_click = spawn_worker, "Spawn" },
							},
						}),
					})

					-- Crew
					table.insert(out, ui.text { zeron.s("inspector.crew_heading", { n = sum.total }), text_size = "$font.size.xs", color = "$text.tertiary" })
					for _, w in crew do
						table.insert(out, ui.column {
							w_full = true, gap = "$space.1",
							ui.row {
								w_full = true, gap = "$space.2", items = "center",
								Status.StatusIcon { kind = client.status_kind(w.status) :: any, size = 12 },
								ui.text { w.role or "worker", shrink = 0, text_size = "$font.size.sm", weight = "$font.weight.semibold", color = "$text.primary" },
								ui.text { client.format_harness_model(w.harness, w.model), grow = 1, min_w = 0, truncate = true, text_size = "$font.size.xs", color = "$text.tertiary" },
							},
							ui.text { w.task or "", truncate = true, text_size = "$font.size.xs", color = "$text.secondary" },
							ui.show(function(): boolean return trim(w.last_reply) ~= "" end, ui.text {
								zeron.s("inspector.latest_reply") .. ": " .. trim(w.last_reply),
								truncate = true, text_size = "$font.size.xs", color = "$text.tertiary",
							}),
							ui.row {
								w_full = true, gap = "$space.1", wrap = true,
								Button { tone = "ghost", size = "xs", on_click = function() client.call("stop_worker", { chat_id = w.chat_id }) end, "Stop" },
								Button { tone = "ghost", size = "xs", on_click = function() client.call("retry_worker", { chat_id = w.chat_id }) end, "Retry" },
								Button { tone = "ghost", size = "xs", on_click = function() steer_target:set(if steer_target:get() == w.chat_id then "" else w.chat_id) end, "Steer" },
								Button { tone = "ghost", size = "xs", on_click = function() pcall(zeron.open, { session = w.chat_id }) end, "Open" },
								Button { tone = "ghost", size = "xs", on_click = function() client.call("detach_worker", { chat_id = w.chat_id }); zeron.toast(zeron.s("toast.worker_detached")) end, "Detach" },
							},
							ui.show(function(): boolean return steer_target:get() == w.chat_id end, ui.column {
								w_full = true, gap = "$space.1",
								TextField { value = steer_text, placeholder = zeron.s("inspector.steer_placeholder"), size = "sm", w_full = true },
								Button {
									tone = "primary", size = "xs",
									on_click = function()
										local txt = trim(steer_text:get())
										if txt ~= "" then
											client.call("message_chat", { chat = w.chat_id, text = txt, mode = "steer" })
											steer_text:set("")
											steer_target:set("")
											zeron.toast(zeron.s("toast.message_sent"))
										end
									end,
									"Kirim",
								},
							}),
						})
					end

					local body: any = { w_full = true, gap = "$space.2" }
					for i, node in out do
						body[i] = node
					end
					return ui.column(body)
				end),
			},
		}
	end)
end
