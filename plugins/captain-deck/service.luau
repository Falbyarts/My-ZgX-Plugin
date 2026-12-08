--!strict
-- Captain Deck v2 — headless orchestration service.
-- Satu Captain = satu misi. Captain agent yang memutuskan, manusia memantau.

local zeron = require("./zeron")("captain-deck")

local MAX_EVENTS = 40
local MAX_REPLY = 1400
local MAX_NEEDS_YOU = 24
local HARNESS = { opencode = true, ["claude-code"] = true, pi = true, antigravity = true }

local store = zeron.store("deck-v2", {
	rev = 1,
	captains = {},
	workers = {},
	events = {},
	prefs = {
		token_saver = true,
		clarity_guard = true,
	},
} :: any)

type ReportEntry = {
	role: string,
	task: string,
	harness: string,
	outcome: string,
	chat_id: string,
	excerpt: string,
}

local seq = 0
local last_error_at: { [string]: number } = {}
local pending_reports: { [string]: { ReportEntry } } = {}
local pending_flush_gen: { [string]: number } = {}
local pending_flush_mode: { [string]: string } = {}

local function next_id(prefix: string): string
	seq += 1
	return `{prefix}_{os.time()}_{seq}`
end

local function trim(s: any): string
	if type(s) ~= "string" then
		return ""
	end
	return (string.gsub(s, "^%s*(.-)%s*$", "%1"))
end

local function non_empty(s: any): string?
	local t = trim(s)
	return if t ~= "" then t else nil
end

local function clip(s: any, n: number): string
	local t = trim(s)
	if #t <= n then
		return t
	end
	return string.sub(t, 1, n - 1) .. "…"
end

local function sanitize_harness(raw: any): string
	local s = trim(raw)
	local comma = string.find(s, ",", 1, true)
	if comma then
		s = trim(string.sub(s, 1, comma - 1))
	end
	s = string.lower(s)
	if s ~= "" and not HARNESS[s] then
		return ""
	end
	return s
end

local function current_device(): string?
	local d = (zeron :: any).device
	if type(d) == "table" then
		return non_empty(d.id)
	elseif type(d) == "string" then
		return non_empty(d)
	end
	return nil
end

local function load_state(): any
	local s = store:get()
	if type(s) ~= "table" then
		s = {}
	end
	s.rev = tonumber(s.rev) or 1
	if type(s.captains) ~= "table" then s.captains = {} end
	if type(s.workers) ~= "table" then s.workers = {} end
	if type(s.events) ~= "table" then s.events = {} end
	if type(s.prefs) ~= "table" then
		s.prefs = { token_saver = true, clarity_guard = true }
	else
		if s.prefs.token_saver == nil then s.prefs.token_saver = true end
		if s.prefs.clarity_guard == nil then s.prefs.clarity_guard = true end
	end
	return s
end

local state: any = load_state()

local function is_token_saver_on(): boolean
	return not (type(state.prefs) == "table" and state.prefs.token_saver == false)
end

local function is_clarity_guard_on(): boolean
	return not (type(state.prefs) == "table" and state.prefs.clarity_guard == false)
end

local function sanitize_execution_mode(raw: any): string
	local s = string.lower(trim(raw))
	if s == "ask_first" or s == "autonomous" or s == "follow_harness" then
		return s
	end
	return "follow_harness"
end

local HIGH_RISK_PATTERNS = {
	"rm%s+%-rf",
	"reset%s+%-%-hard",
	"force%s*%-?push",
	"git%s+clean%s+%-fd",
	"drop%s+table",
	"drop%s+database",
	"truncate%s+table",
	"hapus%s+semua",
	"delete%s+all",
	"refactor%s+semua",
	"refactor%s+seluruh",
	"refactor%s+all",
	"rewrite%s+all",
	"timpa%s+semua",
	"overwrite%s+all",
	"migrasi%s+database",
	"schema%s+migration",
}

local function detect_high_risk(text: any): string?
	local lower = string.lower(trim(text))
	if lower == "" then return nil end
	for _, pat in HIGH_RISK_PATTERNS do
		local hit = string.match(lower, pat)
		if hit then return hit end
	end
	return nil
end

local function is_underspecified(prompt: any): boolean
	return #trim(prompt) < 18
end

local function clarity_guard_guidance(mode: string): string
	if mode == "autonomous" then
		return "Mode otonom aktif atas permintaan eksplisit user. Tetap jaga keamanan proyek dan hindari aksi destruktif di luar instruksi."
	end
	return "Ikuti mode izin asli chat harness-mu (supervised/auto/full-access). JANGAN langsung spawn worker jika tujuan belum lengkap, ambigu, atau berisiko merusak proyek — gunakan tool tanya/interview bawaan harness (mis. ask_question / grill / pertanyaan singkat di chat) sampai paham penuh, kecuali user memang meminta jalan langsung/otonom atau /goal. Setelah jelas, kirim mission_clear = true saat memanggil captain_spawn_worker."
end

local function has_running_workers(captain_id: string): boolean
	for _, w in state.workers do
		if w.captain_id == captain_id and w.status == "running" then
			return true
		end
	end
	return false
end

local function clear_pending_reports(captain_id: string)
	pending_flush_gen[captain_id] = (pending_flush_gen[captain_id] or 0) + 1
	pending_flush_mode[captain_id] = nil
	pending_reports[captain_id] = nil
end

local function extract_compact_report(reply_text: any, max_len: number): string
	local t = trim(reply_text)
	if t == "" then
		return ""
	end
	if #t <= max_len then
		return t
	end
	-- Ambil bagian akhir (kesimpulan/hasil utama) dengan potongan bersih di batas baris/kata.
	local budget = math.max(80, max_len - 2)
	local tail = string.sub(t, #t - budget + 1)
	local nl = string.find(tail, "\n", 1, true)
	if nl and nl <= math.floor(budget * 0.35) then
		local after_nl = trim(string.sub(tail, nl + 1))
		if after_nl ~= "" then
			return "…" .. after_nl
		end
	end
	local sp = string.find(tail, "%s")
	if sp and sp <= 32 then
		local after_sp = trim(string.sub(tail, sp + 1))
		if after_sp ~= "" then
			return "…" .. after_sp
		end
	end
	return "…" .. trim(tail)
end

local function save_and_emit()
	state.rev = (tonumber(state.rev) or 0) + 1
	store:set(state)
	pcall(function()
		zeron.emit("state", state)
	end)
end

local function push_event(kind: string, summary: string, captain_id: string?, chat_id: string?)
	local item = {
		kind = kind,
		summary = clip(summary, 180),
		captain_id = captain_id,
		chat_id = chat_id,
		at = os.time(),
	}
	table.insert(state.events, 1, item)
	while #state.events > MAX_EVENTS do
		table.remove(state.events)
	end
end

-- Notifikasi selalu aktif: setiap keputusan Captain diberitahukan ke manusia.
local function notify_decision(title: string, body: string, session: string?)
	pcall(function()
		zeron.notify({
			title = clip(title, 80),
			body = clip(body, 220),
			session = session,
		})
	end)
end

local function add_needs_you(captain_id: string, title: string, detail: string, worker_chat: string?)
	local cap = state.captains[captain_id]
	if not cap then
		return nil
	end
	if type(cap.needs_you) ~= "table" then
		cap.needs_you = {}
	end
	local id = next_id("ny")
	cap.needs_you[id] = {
		id = id,
		title = clip(title, 120),
		detail = clip(detail, 360),
		worker_chat = worker_chat,
		resolved = false,
		created_at = os.time(),
	}
	local count = 0
	for _ in cap.needs_you do
		count += 1
	end
	if count > MAX_NEEDS_YOU then
		for key, item in cap.needs_you do
			if item.resolved == true then
				cap.needs_you[key] = nil
				break
			end
		end
	end
	push_event("needs_you", `Captain "{cap.name}": {title}`, captain_id, worker_chat)
	notify_decision(`Perlu perhatian · {cap.name}`, title, worker_chat or captain_id)
	save_and_emit()
	return id
end

local function ensure_captain(chat_id: string, opts: any): any
	local now = os.time()
	local cap = state.captains[chat_id]
	if cap then
		if type(opts) == "table" then
			cap.name = non_empty(opts.name) or cap.name
			cap.mission = non_empty(opts.mission) or cap.mission
			cap.rules = non_empty(opts.rules) or cap.rules
			if type(opts.auto_report) == "boolean" then
				cap.auto_report = opts.auto_report
			end
			if non_empty(opts.execution_mode) then
				cap.execution_mode = sanitize_execution_mode(opts.execution_mode)
			end
			if type(opts.mission_clear) == "boolean" then
				cap.mission_confirmed = opts.mission_clear
			end
		end
		if cap.status ~= "errored" and cap.status ~= "awaiting_input" then
			cap.status = cap.status == "done" and "done" or "running"
		end
		cap.updated_at = now
		save_and_emit()
		return cap
	end
	opts = if type(opts) == "table" then opts else {}
	cap = {
		chat_id = chat_id,
		name = non_empty(opts.name) or clip(opts.mission or "Captain", 36),
		mission = non_empty(opts.mission) or "",
		rules = non_empty(opts.rules) or "",
		digest = non_empty(opts.digest) or "",
		project = non_empty(opts.project),
		device = non_empty(opts.device) or current_device(),
		cwd = non_empty(opts.cwd),
		harness = sanitize_harness(opts.harness),
		model = non_empty(opts.model),
		effort = non_empty(opts.effort),
		auto_report = if type(opts.auto_report) == "boolean" then opts.auto_report else true,
		execution_mode = sanitize_execution_mode(opts.execution_mode),
		mission_confirmed = if type(opts.mission_clear) == "boolean" then opts.mission_clear else (sanitize_execution_mode(opts.execution_mode) == "autonomous"),
		status = non_empty(opts.status) or "running",
		needs_you = {},
		created_at = now,
		updated_at = now,
		last_digest_at = 0,
	}
	state.captains[chat_id] = cap
	state.workers[chat_id] = nil
	push_event("captain_promoted", `Captain "{cap.name}" aktif untuk misi ini.`, chat_id, chat_id)
	notify_decision(`Captain aktif · {cap.name}`, cap.mission ~= "" and clip(cap.mission, 160) or "Misi siap dijalankan.", chat_id)
	save_and_emit()
	return cap
end

local function new_chat(opts: any): any
	local cap = if opts.captain_id then state.captains[opts.captain_id] else nil
	local device = non_empty(opts.device) or (if cap then cap.device else nil) or current_device()
	local project = non_empty(opts.project) or (if cap then cap.project else nil)
	local cwd = non_empty(opts.cwd) or (if cap then cap.cwd else nil)
	local last_err: any = nil
	local function attempt(p: string?)
		local ok, res = pcall(function()
			return zeron.new_chat({
				prompt = opts.prompt,
				device = device,
				project = p,
				harness = sanitize_harness(opts.harness),
				model = non_empty(opts.model),
				effort = non_empty(opts.effort),
				cwd = cwd,
			}):await()
		end)
		if ok and type(res) == "table" and non_empty(res.chat) then
			return res
		end
		last_err = if not ok then res else "Zeron tidak mengembalikan id chat"
		return nil
	end
	local res = attempt(project)
	if not res and project == nil and non_empty(opts.fallback_project) then
		res = attempt(non_empty(opts.fallback_project))
	end
	if not res then
		error(tostring(last_err), 0)
	end
	return res
end

local function read_meta(chat_id: string): (string?, string?)
	local ok, meta = pcall(function()
		return zeron.chat_model(chat_id)
	end)
	if ok and type(meta) == "table" then
		return non_empty(meta.provider) or non_empty(meta.harness), non_empty(meta.model)
	end
	return nil, nil
end

local function worker_prompt(worker: any): string
	local cap = state.captains[worker.captain_id]
	local lines = {
		`[Worker: {worker.role}] {worker.task}`,
		"",
		worker.prompt,
	}
	if cap and cap.rules ~= "" then
		table.insert(lines, "\nShared Rules from Captain:\n" .. cap.rules)
	end
	if is_token_saver_on() then
		table.insert(lines, "\n[Format ringkas: jawab padat <=120 kata — Hasil, File, Verifikasi, Kendala.]")
	end
	return table.concat(lines, "\n")
end

local function spawn_worker_internal(args: any): any
	if type(args) ~= "table" then
		error("args dibutuhkan", 0)
	end
	local captain_id = non_empty(args.captain_id)
	if not captain_id or not state.captains[captain_id] then
		error("Captain tidak ditemukan", 0)
	end
	local prompt = non_empty(args.prompt) or non_empty(args.task)
	if not prompt then
		error("prompt atau task dibutuhkan", 0)
	end
	local worker = {
		chat_id = "",
		captain_id = captain_id,
		role = non_empty(args.role) or "worker",
		task = clip(args.task or prompt, 120),
		prompt = prompt,
		harness = sanitize_harness(args.harness),
		model = non_empty(args.model),
		effort = non_empty(args.effort),
		auto_report = if type(args.auto_report) == "boolean" then args.auto_report else nil,
		status = "running",
		last_reply = "",
		next_stage = if type(args.handoff) == "table" then args.handoff else nil,
		created_at = os.time(),
		updated_at = os.time(),
	}
	local res = new_chat({
		prompt = worker_prompt(worker),
		captain_id = captain_id,
		device = args.device,
		project = args.project,
		fallback_project = args.fallback_project,
		cwd = args.cwd,
		harness = worker.harness,
		model = worker.model,
		effort = worker.effort,
	})
	worker.chat_id = res.chat
	local h, m = read_meta(res.chat)
	worker.harness = worker.harness or h
	worker.model = worker.model or m
	state.workers[res.chat] = worker
	push_event("worker_spawned", `{worker.role} spawn di {worker.harness or "default"}`, captain_id, res.chat)
	save_and_emit()
	return worker
end

local function create_captain_internal(args: any): any
	args = if type(args) == "table" then args else {}
	local name = non_empty(args.name) or clip(args.mission or "Captain", 36)
	local exec_mode = sanitize_execution_mode(args.execution_mode)
	local guard_note = if is_clarity_guard_on() and exec_mode ~= "autonomous"
		then "\n\nGUARD KEJELASAN MISI (WAJIB):\n- Ikuti mode izin chat harness-mu (supervised/auto/full-access).\n- Jika misi di atas masih kurang lengkap, ambigu, punya beberapa pilihan desain, atau berisiko merusak proyek, JANGAN langsung spawn worker. Gunakan tool pertanyaan bawaan harness (mis. ask_question / grill / pertanyaan ringkas di chat) untuk mengklarifikasi dengan user terlebih dahulu.\n- Hanya langsung jalankan worker bila ruang lingkup sudah sangat jelas & aman, atau user memang meminta mode otonom / full access / /goal.\n- Setelah yakin misi jelas, kirim `mission_clear = true` saat memanggil `captain_spawn_worker`."
		else ""
	local prompt = non_empty(args.prompt)
		or `Kamu adalah Captain untuk misi berikut:\n\n{trim(args.mission or "")}\n\nAtur crew lewat tool captain_*, dengarkan laporan worker, dan tulis ringkasan akhir dengan captain_update_digest. Kamu yang memutuskan permintaan input worker yang aman dan sesuai izin user.{guard_note}`
	local res = new_chat({
		prompt = prompt,
		device = args.device,
		project = args.project,
		fallback_project = args.fallback_project,
		cwd = args.cwd,
		harness = args.harness,
		model = args.model,
		effort = args.effort,
	})
	local cap = ensure_captain(res.chat, {
		name = name,
		mission = args.mission,
		rules = args.rules,
		project = args.project,
		device = args.device,
		cwd = args.cwd,
		harness = args.harness,
		model = args.model,
		effort = args.effort,
		execution_mode = exec_mode,
		mission_clear = args.mission_clear,
	})
	local h, m = read_meta(res.chat)
	cap.harness = cap.harness or h
	cap.model = cap.model or m
	cap.status = "running"
	push_event("captain_created", `Captain "{cap.name}" dibuat untuk misi baru.`, res.chat, res.chat)
	save_and_emit()
	return cap
end

local function flush_pending_reports(captain_id: string)
	pending_flush_gen[captain_id] = (pending_flush_gen[captain_id] or 0) + 1
	pending_flush_mode[captain_id] = nil
	local entries = pending_reports[captain_id]
	pending_reports[captain_id] = nil
	if type(entries) ~= "table" or #entries == 0 then
		return
	end
	local cap = state.captains[captain_id]
	if not cap then
		return
	end
	local body: string
	if #entries == 1 then
		local e = entries[1]
		local header = `[Captain Deck · Laporan Worker]\nRole: {e.role} | Task: {e.task} | Harness: {e.harness} | Hasil: {e.outcome} | Chat: {e.chat_id}`
		body = if e.excerpt ~= "" then `{header}\n\nRingkasan:\n{e.excerpt}` else header
	else
		local blocks = { `[Captain Deck · Laporan Gabungan ({#entries} worker)]` }
		for i, e in entries do
			local line = `{i}. {e.role} | {e.task} | {e.harness} | {e.outcome} | Chat: {e.chat_id}`
			if e.excerpt ~= "" then
				line ..= `\n{e.excerpt}`
			end
			table.insert(blocks, line)
		end
		body = table.concat(blocks, "\n\n")
	end
	local ok, err = pcall(function()
		zeron.send_message({ chat = captain_id, text = body, mode = "queue" }):await()
	end)
	if ok then
		push_event("reported", `Laporan gabungan {#entries} worker dikirim ke {cap.name}`, captain_id, captain_id)
	else
		push_event("report_failed", `Gagal kirim laporan gabungan: {tostring(err)}`, captain_id, captain_id)
	end
	save_and_emit()
end

local function schedule_report_flush(captain_id: string, delay_secs: number, mode: string)
	local gen = (pending_flush_gen[captain_id] or 0) + 1
	pending_flush_gen[captain_id] = gen
	pending_flush_mode[captain_id] = mode
	zeron.task(function()
		zeron.sleep(delay_secs):await()
		if pending_flush_gen[captain_id] == gen then
			flush_pending_reports(captain_id)
		end
	end)
end

local function report_to_captain(worker: any, outcome: string, reply: string)
	local cap = state.captains[worker.captain_id]
	if not cap or worker.captain_id == worker.chat_id then
		return
	end
	if outcome == "interrupted" then
		local existing = pending_reports[worker.captain_id]
		if type(existing) == "table" and #existing > 0 and not has_running_workers(worker.captain_id) then
			schedule_report_flush(worker.captain_id, 1.5, "fast")
		end
		return
	end
	local should_report = if type(worker.auto_report) == "boolean" then worker.auto_report else (cap.auto_report ~= false)
	if not should_report then
		return
	end
	if (tonumber(worker.updated_at) or 0) <= (tonumber(cap.last_digest_at) or 0) then
		return
	end
	local excerpt = extract_compact_report(reply, if is_token_saver_on() then 520 else 600)
	if is_token_saver_on() then
		local bucket = pending_reports[worker.captain_id]
		if type(bucket) ~= "table" then
			bucket = {}
			pending_reports[worker.captain_id] = bucket
		end
		table.insert(bucket, {
			role = worker.role or "worker",
			task = worker.task or "",
			harness = worker.harness or "default",
			outcome = outcome,
			chat_id = worker.chat_id,
			excerpt = excerpt,
		})
		if not has_running_workers(worker.captain_id) then
			schedule_report_flush(worker.captain_id, 1.5, "fast")
		elseif pending_flush_mode[worker.captain_id] == nil then
			schedule_report_flush(worker.captain_id, 45, "barrier_cap")
		end
		return
	end
	local header = `[Captain Deck · Laporan Worker]\nRole: {worker.role} | Task: {worker.task} | Harness: {worker.harness or "default"} | Hasil: {outcome} | Chat: {worker.chat_id}`
	local body = if excerpt ~= "" then `{header}\n\nRingkasan:\n{excerpt}` else header
	local ok, err = pcall(function()
		zeron.send_message({ chat = worker.captain_id, text = body, mode = "queue" }):await()
	end)
	if ok then
		push_event("reported", `{worker.role} dilaporkan ke {cap.name} ({outcome})`, worker.captain_id, worker.chat_id)
	else
		push_event("report_failed", `Gagal lapor {worker.role}: {tostring(err)}`, worker.captain_id, worker.chat_id)
	end
end

local function trigger_handoff(worker: any, reply: string)
	local stage = worker.next_stage
	if type(stage) ~= "table" or not non_empty(stage.prompt_template) then
		return
	end
	worker.next_stage = nil
	local laporan = if trim(reply) ~= "" then trim(reply) else "(Tidak ada teks balasan — periksa diff/chat worker.)"
	local prompt = string.gsub(stage.prompt_template, "{{REPORT}}", function()
		return laporan
	end)
	local ok, result = pcall(spawn_worker_internal, {
		captain_id = worker.captain_id,
		role = stage.role or "reviewer",
		task = stage.task or `Review dari {worker.role}`,
		prompt = prompt,
		harness = stage.harness,
		model = stage.model,
		effort = stage.effort,
		project = stage.project,
		device = stage.device,
		cwd = stage.cwd,
	})
	if ok then
		push_event("handoff", `Handoff {worker.role} → {stage.role or "reviewer"}`, worker.captain_id, result.chat_id)
	else
		push_event("handoff_failed", `Handoff gagal: {tostring(result)}`, worker.captain_id, worker.chat_id)
		add_needs_you(worker.captain_id, "Handoff gagal", tostring(result), worker.chat_id)
	end
end

-- ── Event listener ──────────────────────────────────────────────────────────

zeron.on("model.changed", function(e: any)
	if type(e) ~= "table" or e.default == true then
		return
	end
	local chat_id = non_empty(e.chat)
	if not chat_id then
		return
	end
	local h = sanitize_harness(e.provider or e.harness)
	local m = non_empty(e.model)
	local eff = non_empty(e.effort)
	local changed = false
	local targets = {}
	if state.captains[chat_id] then table.insert(targets, state.captains[chat_id]) end
	if state.workers[chat_id] then table.insert(targets, state.workers[chat_id]) end
	for _, t in targets do
		if h ~= "" and t.harness ~= h then t.harness = h; changed = true end
		if m and t.model ~= m then t.model = m; changed = true end
		if eff and t.effort ~= eff then t.effort = eff; changed = true end
	end
	if changed then save_and_emit() end
end)

zeron.on("turn.started", function(e: any)
	local chat_id = non_empty(e and e.chat)
	if not chat_id then return end
	last_error_at[chat_id] = nil
	local now = os.time()
	local cap = state.captains[chat_id]
	if cap then
		if cap.status ~= "done" then cap.status = "running" end
		cap.updated_at = now
	end
	local worker = state.workers[chat_id]
	if worker then
		worker.status = "running"
		worker.pending_input = nil
		worker.updated_at = now
		if cap then cap.updated_at = now end
	end
	save_and_emit()
end)

zeron.on("turn.finished", function(e: any)
	local chat_id = non_empty(e and e.chat)
	if not chat_id then return end
	local reply = non_empty(e and e.reply) or ""
	local outcome = non_empty(e and e.outcome) or "completed"
	local now = os.time()
	local cap = state.captains[chat_id]
	if cap then
		if outcome == "completed" then
			cap.status = "done"
		elseif outcome ~= "interrupted" then
			cap.status = outcome
		end
		if reply ~= "" then cap.digest = clip(reply, MAX_REPLY) end
		cap.updated_at = now
		if outcome ~= "completed" and (now - (last_error_at[chat_id] or 0)) > 5 then
			last_error_at[chat_id] = now
			push_event("captain_error", `Captain "{cap.name}" ({outcome})`, chat_id, chat_id)
			notify_decision(`Captain butuh perhatian · {cap.name}`, clip(reply, 160), chat_id)
		end
		save_and_emit()
		return
	end
	local worker = state.workers[chat_id]
	if not worker then return end
	worker.status = if outcome == "completed" then "completed" else outcome
	worker.last_reply = clip(reply, MAX_REPLY)
	worker.updated_at = now
	local parent = state.captains[worker.captain_id]
	if parent then parent.updated_at = now end
	push_event("worker_finished", `{worker.role} selesai ({outcome})`, worker.captain_id, chat_id)
	if outcome == "completed" and type(worker.next_stage) == "table" then
		trigger_handoff(worker, reply)
	elseif outcome ~= "completed" and outcome ~= "interrupted" and (now - (last_error_at[chat_id] or 0)) > 5 then
		last_error_at[chat_id] = now
		notify_decision(`Worker gagal · {worker.role}`, clip(reply, 160), chat_id)
	end
	report_to_captain(worker, outcome, reply)
	save_and_emit()
end)

zeron.on("turn.errored", function(e: any)
	local chat_id = non_empty(e and e.chat)
	if not chat_id then return end
	local reason = non_empty(e and e.error) or non_empty(e and e.reason) or "error"
	local now = os.time()
	if (now - (last_error_at[chat_id] or 0)) <= 5 then return end
	last_error_at[chat_id] = now
	local worker = state.workers[chat_id]
	if worker then
		worker.status = "errored"
		worker.last_reply = clip(reason, MAX_REPLY)
		worker.updated_at = now
		push_event("worker_error", `{worker.role} error: {clip(reason, 120)}`, worker.captain_id, chat_id)
		notify_decision(`Worker error · {worker.role}`, clip(reason, 160), chat_id)
		report_to_captain(worker, "errored", reason)
		save_and_emit()
		return
	end
	local cap = state.captains[chat_id]
	if cap then
		cap.status = "errored"
		cap.updated_at = now
		push_event("captain_error", `Captain "{cap.name}" error`, chat_id, chat_id)
		notify_decision(`Captain error · {cap.name}`, clip(reason, 160), chat_id)
		save_and_emit()
	end
end)

zeron.on("chat.awaiting_input", function(e: any)
	local chat_id = non_empty(e and e.chat)
	if not chat_id then return end
	local request = non_empty(e and e.request) or non_empty(e and e.request_id)
	local title = non_empty(e and e.title) or non_empty(e and e.header) or non_empty(e and e.question)
	local detail = non_empty(e and e.detail) or non_empty(e and e.command) or non_empty(e and e.message)
	if type(e) == "table" and type(e.questions) == "table" and type(e.questions[1]) == "table" then
		local q = e.questions[1]
		title = title or non_empty(q.header) or non_empty(q.question)
		detail = detail or non_empty(q.question) or non_empty(q.detail)
	end
	local pending = {
		at = os.time(),
		request = request,
		title = clip(title or "Persetujuan diperlukan", 160),
		detail = clip(detail or "", 360),
		kind = non_empty(e and e.kind) or "approval",
	}
	local worker = state.workers[chat_id]
	if not worker then return end
	worker.status = "awaiting_input"
	worker.pending_input = pending
	worker.updated_at = os.time()
	local cap = state.captains[worker.captain_id]
	push_event("awaiting_input", `{worker.role} butuh keputusan Captain: {pending.title}`, worker.captain_id, chat_id)
	if cap then
		local safety_hint = if is_clarity_guard_on() and cap.execution_mode ~= "autonomous"
			then "\nPERHATIAN GUARD: Jika permintaan izin ini berisiko merusak proyek atau belum disetujui user, JANGAN asal `allow` — gunakan `flag_needs_you` dan tanya user dulu."
			else ""
		local message = `[Captain Deck · Keputusan Diperlukan]\nWorker: {worker.role} ({worker.task})\nPertanyaan: {pending.title}\nDetail: {pending.detail}{safety_hint}\n\nJawab sebagai Captain dengan captain_update_digest `
			.. '{ decision = { chat_id = "' .. chat_id .. '", answer = "allow" | "deny" | "<jawaban>" } }'
		pcall(function()
			zeron.send_message({ chat = worker.captain_id, text = message, mode = "steer" }):await()
		end)
	end
	notify_decision(`Keputusan Captain · {worker.role}`, pending.title, chat_id)
	save_and_emit()
end)

zeron.on("chat.input_answered", function(e: any)
	local chat_id = non_empty(e and e.chat)
	if not chat_id then return end
	local worker = state.workers[chat_id]
	if worker then
		worker.pending_input = nil
		if worker.status == "awaiting_input" then worker.status = "running" end
		worker.updated_at = os.time()
	end
	local cap = state.captains[chat_id]
	if cap then
		cap.pending_input = nil
		if cap.status == "awaiting_input" then cap.status = "running" end
	end
	push_event("input_answered", "Jawaban sudah dikirim", nil, chat_id)
	save_and_emit()
end)

local function decide_input(chat_id: string, answer: string): (boolean, string?)
	local worker = state.workers[chat_id]
	local cap = state.captains[chat_id]
	local pending = if worker then worker.pending_input elseif cap then cap.pending_input else nil
	local request = if type(pending) == "table" then non_empty(pending.request) else nil
	local a = trim(answer)
	local lower = string.lower(a)
	local candidates: { { string } }
	if lower == "allow" then
		candidates = { { "Allow" }, { "Allow once" }, { "Yes" } }
	elseif lower == "always" then
		candidates = { { "Always allow" }, { "Allow" } }
	elseif lower == "deny" then
		candidates = { { "Deny" }, { "No" } }
	elseif a ~= "" then
		candidates = { { a } }
	else
		return false, "Jawaban kosong"
	end
	local last_err: any = nil
	for _, cand in candidates do
		local ok, res = pcall(function()
			return zeron.answer({ chat = chat_id, answers = cand, request = request }):await()
		end)
		if ok then
			if worker then
				worker.pending_input = nil
				if worker.status == "awaiting_input" then worker.status = "running" end
				worker.updated_at = os.time()
			elseif cap then
				cap.pending_input = nil
				if cap.status == "awaiting_input" then cap.status = "running" end
			end
			push_event("captain_decision", `Captain memutuskan "{a}" untuk {chat_id}`, if worker then worker.captain_id else nil, chat_id)
			notify_decision(`Captain memutuskan · {a}`, clip(pending and pending.title or "Keputusan input", 120), chat_id)
			save_and_emit()
			return true, nil
		end
		last_err = res
		local ok_r, reason = pcall(function() return zeron.reason(res) end)
		if ok_r and (reason == "not_allowed" or reason == "not_found") then break end
	end
	return false, tostring(last_err)
end

-- ── RPC ─────────────────────────────────────────────────────────────────────

zeron.serve("get_state", function()
	return state
end)

zeron.serve("sync_settings", function(args: any)
	if type(args) == "table" then
		local changed = false
		if type(args.token_saver) == "boolean" and state.prefs.token_saver ~= args.token_saver then
			state.prefs.token_saver = args.token_saver
			changed = true
		end
		if type(args.clarity_guard) == "boolean" and state.prefs.clarity_guard ~= args.clarity_guard then
			state.prefs.clarity_guard = args.clarity_guard
			changed = true
		end
		if changed then save_and_emit() end
	end
	return { ok = true, prefs = state.prefs }
end)

zeron.serve("promote_captain", function(args: any)
	local a = if type(args) == "table" then args else {}
	local chat_id = non_empty(a.chat_id)
	if not chat_id then error("chat_id dibutuhkan", 0) end
	local cap = ensure_captain(chat_id, a)
	notify_decision(`Captain ditunjuk · {cap.name}`, "Captain siap menjalankan misi.", chat_id)
	return { chat_id = chat_id, captain = cap }
end)

zeron.serve("create_captain", function(args: any)
	local cap = create_captain_internal(args)
	notify_decision(`Captain baru · {cap.name}`, clip(cap.mission, 160), cap.chat_id)
	return { chat_id = cap.chat_id, captain = cap }
end)

zeron.serve("update_captain", function(args: any)
	local a = if type(args) == "table" then args else {}
	local chat_id = non_empty(a.chat_id)
	local cap = if chat_id then state.captains[chat_id] else nil
	if not cap then error("Captain tidak ditemukan", 0) end
	cap.name = non_empty(a.name) or cap.name
	cap.mission = non_empty(a.mission) or cap.mission
	cap.rules = non_empty(a.rules) or cap.rules
	if non_empty(a.digest) then
		cap.digest = a.digest
		cap.last_digest_at = os.time()
		clear_pending_reports(chat_id)
	end
	if non_empty(a.status) then cap.status = a.status end
	cap.updated_at = os.time()
	save_and_emit()
	return { captain = cap }
end)

zeron.serve("remove_captain", function(args: any)
	local chat_id = non_empty(args and args.chat_id)
	if not chat_id then return { removed = false } end
	clear_pending_reports(chat_id)
	state.captains[chat_id] = nil
	for id, w in state.workers do
		if w.captain_id == chat_id then state.workers[id] = nil end
	end
	push_event("captain_removed", "Captain dan crew dihapus dari pantauan", chat_id, chat_id)
	save_and_emit()
	return { removed = true }
end)

zeron.serve("spawn_worker", function(args: any)
	local worker = spawn_worker_internal(args)
	notify_decision(`Worker spawn · {worker.role}`, worker.task, worker.chat_id)
	return { chat_id = worker.chat_id, worker = worker }
end)

zeron.serve("attach_worker", function(args: any)
	local a = if type(args) == "table" then args else {}
	local captain_id = non_empty(a.captain_id)
	local worker_chat = non_empty(a.worker_chat)
	if not captain_id or not state.captains[captain_id] then error("Captain tidak ditemukan", 0) end
	if not worker_chat then error("worker_chat dibutuhkan", 0) end
	if state.workers[worker_chat] then error("Chat ini sudah menjadi worker", 0) end
	local worker = {
		chat_id = worker_chat,
		captain_id = captain_id,
		role = non_empty(a.role) or "worker",
		task = non_empty(a.task) or "Tugas dari Captain",
		status = "running",
		last_reply = "",
		created_at = os.time(),
		updated_at = os.time(),
	}
	state.workers[worker_chat] = worker
	push_event("worker_attached", `{worker.role} dikaitkan ke Captain`, captain_id, worker_chat)
	notify_decision(`Worker dikaitkan · {worker.role}`, worker.task, worker_chat)
	save_and_emit()
	return { worker = worker }
end)

zeron.serve("detach_worker", function(args: any)
	local chat_id = non_empty(args and args.chat_id)
	if chat_id then state.workers[chat_id] = nil end
	push_event("worker_detached", "Worker dilepas dari Captain", nil, chat_id)
	save_and_emit()
	return { detached = true }
end)

zeron.serve("message_chat", function(args: any)
	local a = if type(args) == "table" then args else {}
	local chat = non_empty(a.chat)
	local text = non_empty(a.text)
	if not chat or not text then error("chat dan text dibutuhkan", 0) end
	zeron.send_message({ chat = chat, text = text, mode = non_empty(a.mode) or "queue" }):await()
	if non_empty(a.mode) == "steer" then
		notify_decision("Steer dikirim Captain", clip(text, 160), chat)
	end
	push_event("message_sent", `Pesan terkirim ke {chat}`, nil, chat)
	return { ok = true }
end)

zeron.serve("stop_worker", function(args: any)
	local chat_id = non_empty(args and args.chat_id)
	local worker = if chat_id then state.workers[chat_id] else nil
	if not worker then return { ok = false } end
	pcall(function()
		zeron.send_message({ chat = chat_id, text = "STOP. Hentikan kerja sekarang dan laporkan apa yang sudah selesai.", mode = "steer" }):await()
	end)
	worker.status = "interrupted"
	worker.updated_at = os.time()
	notify_decision(`Worker dihentikan · {worker.role}`, worker.task, chat_id)
	save_and_emit()
	return { ok = true }
end)

zeron.serve("retry_worker", function(args: any)
	local a = if type(args) == "table" then args else {}
	local chat_id = non_empty(a.chat_id)
	local worker = if chat_id then state.workers[chat_id] else nil
	if not worker then return { ok = false } end
	if a.fresh == true then
		local fresh = spawn_worker_internal({
			captain_id = worker.captain_id,
			role = worker.role,
			task = worker.task,
			prompt = worker.prompt,
			harness = worker.harness,
			model = worker.model,
			effort = worker.effort,
		})
		notify_decision(`Worker diulang · {worker.role}`, worker.task, fresh.chat_id)
		return { chat_id = fresh.chat_id }
	end
	pcall(function()
		zeron.send_message({ chat = chat_id, text = worker.prompt, mode = "queue" }):await()
	end)
	worker.status = "running"
	worker.updated_at = os.time()
	notify_decision(`Worker diulang · {worker.role}`, worker.task, chat_id)
	save_and_emit()
	return { chat_id = chat_id }
end)

zeron.serve("decide_input", function(args: any)
	local a = if type(args) == "table" then args else {}
	local chat_id = non_empty(a.chat_id)
	local answer = non_empty(a.answer)
	if not chat_id or not answer then error("chat_id dan answer dibutuhkan", 0) end
	local ok, err = decide_input(chat_id, answer)
	if not ok then error(tostring(err), 0) end
	return { ok = true }
end)

zeron.serve("resolve_attention", function(args: any)
	local a = if type(args) == "table" then args else {}
	local cap = if a.captain_id then state.captains[a.captain_id] else nil
	local item = if cap and type(cap.needs_you) == "table" then cap.needs_you[a.item_id] else nil
	if item then
		item.resolved = true
		notify_decision("Item Needs You diselesaikan", item.title, item.worker_chat)
		save_and_emit()
	end
	return { ok = item ~= nil }
end)

zeron.serve("clear_events", function()
	state.events = {}
	save_and_emit()
	return { ok = true }
end)

zeron.serve("clear_all", function()
	for cid in state.captains do
		clear_pending_reports(cid)
	end
	state.captains = {}
	state.workers = {}
	state.events = {}
	save_and_emit()
	return { ok = true }
end)

zeron.serve("launch_workflow", function(args: any)
	local a = if type(args) == "table" then args else {}
	local kind = non_empty(a.kind) or non_empty(a.preset) or "build_review"
	if kind ~= "build_review" and kind ~= "fanout" then
		error("Preset tidak didukung di v2", 0)
	end
	local task = trim(a.task or "")
	if task == "" then error("Deskripsi tugas dibutuhkan", 0) end
	local exec_mode = sanitize_execution_mode(a.execution_mode)
	local subtasks = {}
	for line in string.gmatch(trim(a.subtasks or ""), "[^\r\n]+") do
		local clean = trim((string.gsub(line, "^[-*%d%.%)]+%s*", "")))
		if clean ~= "" then table.insert(subtasks, clean) end
	end
	local risk_hit = detect_high_risk(task)
	local should_clarify_first = exec_mode == "ask_first"
		or (exec_mode == "follow_harness" and is_clarity_guard_on() and #subtasks == 0 and (#task < 32 or risk_hit ~= nil))

	local captain_id = non_empty(a.captain_id)
	if not captain_id then
		local worker_hint = ""
		if non_empty(a.primary_harness) or non_empty(a.primary_model) then
			worker_hint = `\nPreferensi worker utama user: harness={non_empty(a.primary_harness) or "default"}, model={non_empty(a.primary_model) or "default"}, effort={non_empty(a.primary_effort) or "auto"}.`
		end
		if kind == "build_review" and (non_empty(a.secondary_harness) or non_empty(a.secondary_model)) then
			worker_hint ..= `\nPreferensi reviewer user: harness={non_empty(a.secondary_harness) or "default"}, model={non_empty(a.secondary_model) or "default"}, effort={non_empty(a.secondary_effort) or "auto"}.`
		end
		local clarify_prompt: string? = nil
		if should_clarify_first then
			clarify_prompt = `Kamu adalah Captain untuk alur {kind} dengan misi:\n\n{task}{worker_hint}\n\nGUARD KEJELASAN MISI AKTIF:\n1. Periksa apakah misi ini sudah cukup lengkap, jelas, dan aman untuk proyek.\n2. Jika masih ada yang ambigu, belum lengkap, atau berisiko merusak proyek{if risk_hit then ` (terdeteksi kata berisiko: "{risk_hit}")` else ""}, JANGAN langsung spawn worker — tanyakan klarifikasi ringkas ke user memakai tool pertanyaan/interview bawaan harness (mis. ask_question / tanya langsung di chat) terlebih dahulu.\n3. Setelah user mengonfirmasi (atau jika misi memang sudah sangat jelas & read-only), baru jalankan worker dengan captain_spawn_worker (sertakan mission_clear = true) lalu tulis ringkasan via captain_update_digest.`
		end
		local cap = create_captain_internal({
			name = non_empty(a.captain_name) or clip(task, 36),
			mission = task,
			rules = a.rules,
			prompt = clarify_prompt,
			harness = a.captain_harness or a.primary_harness,
			model = a.captain_model or a.primary_model,
			effort = a.captain_effort or a.primary_effort,
			project = a.project,
			device = a.device,
			cwd = a.cwd,
			execution_mode = exec_mode,
			mission_clear = not should_clarify_first,
		})
		captain_id = cap.chat_id
	end
	if should_clarify_first then
		push_event("workflow_clarify", `Captain "{clip(task, 40)}" memeriksa kejelasan misi dulu`, captain_id, captain_id)
		notify_decision("Captain memeriksa kejelasan misi", clip(task, 160), captain_id)
		save_and_emit()
		return { captain_id = captain_id, workers = {}, awaiting_clarification = true }
	end
	local spawned = {}
	local base = {
		captain_id = captain_id,
		project = a.project,
		device = a.device,
		cwd = a.cwd,
		harness = a.primary_harness,
		model = a.primary_model,
		effort = a.primary_effort,
	}
	if kind == "build_review" then
		local builder = spawn_worker_internal({
			captain_id = captain_id,
			role = "builder",
			task = clip(task, 72),
			prompt = `Kerjakan tugas berikut dengan bersih, jalankan verifikasi, dan ringkas semua perubahan:\n\n{task}`,
			project = a.project, device = a.device, cwd = a.cwd,
			harness = a.primary_harness, model = a.primary_model, effort = a.primary_effort,
			handoff = {
				role = "reviewer",
				task = `Review: {clip(task, 60)}`,
				harness = sanitize_harness(a.secondary_harness),
				model = non_empty(a.secondary_model),
				effort = non_empty(a.secondary_effort),
				project = a.project, device = a.device, cwd = a.cwd,
				prompt_template = "Review pekerjaan ini secara read-only (jangan edit atau commit).\n\nTugas awal:\n"
					.. task
					.. "\n\nLaporan Builder:\n{{REPORT}}\n\nPeriksa file dan git diff, sebutkan temuan Critical/Minor beserta file:line, dan nyatakan apakah siap digabung.",
			},
		})
		table.insert(spawned, builder.chat_id)
	else
		if #subtasks == 0 then table.insert(subtasks, task) end
		for i, sub in subtasks do
			if i > 8 then break end
			local ok, w = pcall(spawn_worker_internal, {
				captain_id = captain_id,
				role = `worker-{i}`,
				task = clip(sub, 72),
				prompt = `Tujuan keseluruhan:\n{task}\n\nSubtugas #{i}:\n{sub}\n\nFokus hanya pada subtugas ini dan laporkan ringkasan perubahan + verifikasi.`,
				project = base.project, device = base.device, cwd = base.cwd,
				harness = base.harness, model = base.model, effort = base.effort,
			})
			if ok then
				table.insert(spawned, w.chat_id)
			else
				add_needs_you(captain_id, "Worker gagal spawn", tostring(w), nil)
			end
		end
		if #spawned == 0 then error("Tidak ada worker yang berhasil dibuat", 0) end
	end
	push_event("workflow_launched", `Misi {kind} dijalankan ({#spawned} worker)`, captain_id, captain_id)
	notify_decision(`Misi dijalankan · {kind}`, clip(task, 160), captain_id)
	save_and_emit()
	return { captain_id = captain_id, workers = spawned }
end)

-- ── Agent tools ─────────────────────────────────────────────────────────────

local function resolve_captain_for_tool(args: any, call: any): string?
	local explicit = non_empty(args and args.captain_id)
	if explicit then return explicit end
	local caller = non_empty(call and call.chat)
	if not caller then return nil end
	if state.captains[caller] then return caller end
	if state.workers[caller] then return state.workers[caller].captain_id end
	return caller
end

zeron.tool {
	name = "captain_status",
	run = function(args: any, call: any)
		local include_replies = type(args) == "table" and args.include_replies == true
		local target = non_empty(args and args.captain_id)
		if not target and call and non_empty(call.chat) then
			if state.captains[call.chat] then
				target = call.chat
			elseif state.workers[call.chat] then
				target = state.workers[call.chat].captain_id
			end
		end
		local function format_cap(cap: any): any
			local crew = {}
			for _, w in state.workers do
				if w.captain_id == cap.chat_id then
					table.insert(crew, {
						chat_id = w.chat_id, role = w.role, task = w.task,
						harness = w.harness, model = w.model, status = w.status,
						last_reply = if include_replies then clip(w.last_reply, 240) else nil,
					})
				end
			end
			local needs = {}
			for id, item in cap.needs_you do
				if not item.resolved then
					table.insert(needs, { id = id, title = item.title, detail = item.detail })
				end
			end
			return {
				chat_id = cap.chat_id, name = cap.name, status = cap.status,
				mission = cap.mission, rules = cap.rules, digest = cap.digest,
				crew = crew, needs_you = needs,
			}
		end
		if target then
			local cap = state.captains[target]
			if not cap then return { error = "Captain tidak ditemukan" } end
			return { captain = format_cap(cap) }
		end
		local caps = {}
		for _, cap in state.captains do table.insert(caps, format_cap(cap)) end
		return { captains = caps, total_captains = #caps }
	end,
}

zeron.tool {
	name = "captain_promote",
	run = function(args: any, call: any)
		local a = if type(args) == "table" then args else {}
		local chat_id = non_empty(a.chat_id) or non_empty(call and call.chat)
		if not chat_id then return { error = "chat_id dibutuhkan" } end
		local cap = ensure_captain(chat_id, a)
		notify_decision(`Captain ditunjuk · {cap.name}`, "Agent mempromosikan chat menjadi Captain.", chat_id)
		return {
			ok = true,
			chat_id = chat_id,
			name = cap.name,
			execution_mode = cap.execution_mode,
			guard = {
				clarity_guard = is_clarity_guard_on(),
				guidance = clarity_guard_guidance(cap.execution_mode),
			},
		}
	end,
}

zeron.tool {
	name = "captain_spawn_worker",
	run = function(args: any, call: any)
		local a = if type(args) == "table" then args else {}
		local caller = non_empty(call and call.chat)
		if caller and state.workers[caller] then
			return { error = "Worker tidak boleh membuat worker lain." }
		end
		local captain_id = resolve_captain_for_tool(a, call)
		if not captain_id then return { error = "Captain tidak ditemukan" } end
		if not state.captains[captain_id] then
			ensure_captain(captain_id, { name = "Captain", mission = "Misi tanpa judul" })
		end
		local cap = state.captains[captain_id]
		if a.mission_clear == true then
			cap.mission_confirmed = true
		end
		-- Guard Kejelasan Misi: cegah spawn worker bila misi belum jelas / berisiko tinggi
		-- (mengikuti mode izin harness, kecuali mode autonomous atau sudah dikonfirmasi mission_clear = true).
		if is_clarity_guard_on() and cap.execution_mode ~= "autonomous" then
			local confirmed = a.mission_clear == true or cap.mission_confirmed == true
			if a.mission_clear == false then
				return {
					blocked_by_guard = true,
					error = "Spawn ditahan oleh Guard Kejelasan Misi karena mission_clear = false.",
					next_step = "Gunakan tool pertanyaan bawaan harness (mis. ask_question / tanya langsung user) untuk memperjelas tujuan & batasan dulu, lalu panggil ulang dengan mission_clear = true.",
				}
			end
			if cap.execution_mode == "ask_first" and not confirmed then
				return {
					blocked_by_guard = true,
					error = "Captain ini berjalan dengan mode ask_first — wajib klarifikasi dengan user sebelum menjalankan worker.",
					next_step = "Tanyakan detail yang belum jelas ke user memakai tool pertanyaan bawaan harness, lalu panggil ulang captain_spawn_worker dengan mission_clear = true.",
				}
			end
			local check_list: { { prompt: string, task: string } } = {}
			if type(a.workers) == "table" then
				for _, w in a.workers do
					if type(w) == "table" then
						table.insert(check_list, { prompt = trim(w.prompt or ""), task = trim(w.task or "") })
					end
				end
			else
				table.insert(check_list, { prompt = trim(a.prompt or ""), task = trim(a.task or "") })
			end
			for _, item in check_list do
				if not confirmed then
					if is_underspecified(item.prompt) then
						return {
							blocked_by_guard = true,
							error = "Prompt worker terlalu singkat / belum jelas untuk dijalankan otomatis.",
							next_step = "Perjelas tujuan, ruang lingkup file, dan kriteria selesai bersama user dulu (pakai tool pertanyaan bawaan harness bila perlu), lalu panggil ulang dengan prompt lengkap atau mission_clear = true.",
						}
					end
					local risk = detect_high_risk(item.prompt .. " " .. item.task)
					if risk then
						return {
							blocked_by_guard = true,
							error = `Terdeteksi instruksi berisiko tinggi ("{risk}") tanpa konfirmasi kejelasan misi.`,
							next_step = "Tanyakan konfirmasi ke user terlebih dahulu menggunakan tool pertanyaan bawaan harness (kecuali user memang sudah meminta full-access/otonom), lalu panggil ulang dengan mission_clear = true.",
						}
					end
				end
			end
		end
		local spawned = {}
		if type(a.workers) == "table" then
			for i, w in a.workers do
				if i > 8 then break end
				local ok, res = pcall(spawn_worker_internal, {
					captain_id = captain_id,
					role = w.role, task = w.task, prompt = w.prompt,
					harness = w.harness, model = w.model, effort = w.effort,
					project = w.project, device = w.device, cwd = w.cwd,
					auto_report = if type(w.auto_report) == "boolean" then w.auto_report else a.auto_report,
					handoff = w.handoff,
				})
				if ok then
					table.insert(spawned, { chat_id = res.chat_id, role = res.role })
					notify_decision(`Worker spawn · {res.role}`, res.task, res.chat_id)
				else
					table.insert(spawned, { error = tostring(res) })
				end
			end
		else
			local ok, res = pcall(spawn_worker_internal, {
				captain_id = captain_id,
				role = a.role, task = a.task, prompt = a.prompt,
				harness = a.harness, model = a.model, effort = a.effort,
				project = a.project, device = a.device, cwd = a.cwd,
				auto_report = a.auto_report,
				handoff = a.handoff,
			})
			if not ok then return { error = tostring(res) } end
			notify_decision(`Worker spawn · {res.role}`, res.task, res.chat_id)
			return { ok = true, chat_id = res.chat_id, role = res.role }
		end
		return { ok = true, workers = spawned }
	end,
}

zeron.tool {
	name = "captain_message_worker",
	run = function(args: any, call: any)
		local a = if type(args) == "table" then args else {}
		local chat_id = non_empty(a.chat_id)
		local text = non_empty(a.text)
		if not chat_id or not text then return { error = "chat_id dan text dibutuhkan" } end
		local mode = non_empty(a.mode) == "steer" and "steer" or "queue"
		local ok, err = pcall(function()
			zeron.send_message({ chat = chat_id, text = text, mode = mode }):await()
		end)
		if not ok then return { error = tostring(err) } end
		if mode == "steer" then notify_decision("Steer dikirim Captain", clip(text, 160), chat_id) end
		return { ok = true }
	end,
}

zeron.tool {
	name = "captain_attach_worker",
	run = function(args: any, call: any)
		local a = if type(args) == "table" then args else {}
		local captain_id = resolve_captain_for_tool(a, call)
		local worker_chat = non_empty(a.worker_chat)
		if not captain_id or not state.captains[captain_id] then return { error = "Captain tidak ditemukan" } end
		if not worker_chat then return { error = "worker_chat dibutuhkan" } end
		if state.workers[worker_chat] then return { error = "Chat sudah menjadi worker" } end
		state.workers[worker_chat] = {
			chat_id = worker_chat, captain_id = captain_id,
			role = non_empty(a.role) or "worker",
			task = non_empty(a.task) or "Tugas dari Captain",
			status = "running", last_reply = "",
			created_at = os.time(), updated_at = os.time(),
		}
		push_event("worker_attached", "Worker dikaitkan", captain_id, worker_chat)
		notify_decision("Worker dikaitkan Captain", non_empty(a.task) or "Worker baru", worker_chat)
		save_and_emit()
		return { ok = true }
	end,
}

zeron.tool {
	name = "captain_update_digest",
	run = function(args: any, call: any)
		local a = if type(args) == "table" then args else {}
		local captain_id = resolve_captain_for_tool(a, call)
		if not captain_id then return { error = "Captain tidak ditemukan" } end
		local cap = state.captains[captain_id]
		if not cap then return { error = "Captain tidak ditemukan" } end
		if non_empty(a.mission) then cap.mission = a.mission end
		if non_empty(a.rules) then cap.rules = a.rules end
		if non_empty(a.digest) then
			cap.digest = a.digest
			cap.last_digest_at = os.time()
			clear_pending_reports(captain_id)
		end
		local decisions = {}
		if type(a.decision) == "table" then
			local ok, err = decide_input(non_empty(a.decision.chat_id) or "", non_empty(a.decision.answer) or "")
			table.insert(decisions, { ok = ok, error = err })
		end
		if type(a.flag_needs_you) == "table" then
			local f = a.flag_needs_you
			add_needs_you(captain_id, non_empty(f.title) or "Butuh keputusan", non_empty(f.detail) or "", non_empty(f.worker_chat))
		end
		if non_empty(a.resolve_item_id) and type(cap.needs_you) == "table" then
			local item = cap.needs_you[a.resolve_item_id]
			if item then
				item.resolved = true
				notify_decision("Item Needs You diselesaikan", item.title, item.worker_chat)
			end
		end
		cap.updated_at = os.time()
		if non_empty(a.digest) or type(a.flag_needs_you) == "table" or type(a.decision) == "table" or non_empty(a.resolve_item_id) then
			notify_decision(`Keputusan Captain · {cap.name}`, clip(a.digest or a.decision and "Keputusan input worker" or "Digest diperbarui", 160), captain_id)
		end
		save_and_emit()
		return { ok = true, digest = cap.digest, decisions = decisions }
	end,
}

print("captain-deck v2: service loaded")
