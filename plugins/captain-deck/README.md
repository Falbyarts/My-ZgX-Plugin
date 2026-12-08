# Captain Deck v2

Lightweight multi-agent orchestration plugin for **Zeron**.

One Captain owns one mission. The Captain agent coordinates its crew and decides worker approvals; you monitor from a compact strip above the composer and the Crew Inspector, and get a Zeron notification for every Captain decision.

## Highlights

- **Composer Orchestrator Strip** — live Captain/crew status, attention summary, quick access to the Inspector, and a recoverable restore pill.
- **Crew Inspector** — beginner-friendly onboarding & quick mission launcher (Parallel Swarm / Build → Review), compact native Zeron **ModelPicker** (original provider icons, live search, favorites, and animated ASCII reasoning/effort slider), 1-click promote, mission, shared rules, collapsible Live Digest, clickable attention list, quick worker spawn, and safe Stop / Retry / Steer / Open / Detach controls with inline confirmations.
- **Permission-aware Mission Clarity Guard (default on)** — Captain follows the chat harness's native permission mode and asks clarifying questions (using harness question/grill tools) whenever a mission is incomplete, ambiguous, or risky before spawning workers, unless the user explicitly requested autonomous / full-access execution.
- **Token-saving mode (default on)** — batches parallel worker auto-reports into a single Captain turn (`[Captain Deck · Laporan Gabungan]`), adds concise output guidance & compact excerpts, respects `auto_report` and `include_replies=false`, and cancels redundant pending reports after digest updates.
- **Fast access** — type `/captain` (appears immediately in Zeron's `/` menu without erasing your draft) or press `Ctrl+Shift+O` (`Cmd+Shift+O`) to open the Crew Inspector; sidebar badges keep Captain and worker roles visible during inline rename.
- **Two workflows** — Build → Review with automatic `{{REPORT}}` handoff, and Parallel Swarm with up to 8 workers.
- **Fixed harness set** — OpenCode, Claude Code, Pi, Antigravity.
- **Six native agent tools** — `captain_status`, `captain_promote`, `captain_spawn_worker`, `captain_message_worker`, `captain_attach_worker`, `captain_update_digest` (now with `decision` for answering a worker's awaited input).
- **Background service** — tracks turn events, batches auto-reports to the Captain, and notifies the human on every decision.

## What changed in v2

The Floating Deck, right-click session menus, file/image attachments, Compare/New presets, virtual Captain/Synthesize, quick presets, and sticky defaults were removed in favor of a lightweight Crew Inspector + composer strip. Token-saving (batched auto-reports, compact prompt hints & excerpts, anti-double-turn flush clearing, and `include_replies=false`) remains built in and configurable via **Mode hemat token** in Settings. Captain status stays `done` after a mission instead of being archived. Installing v2 requires allowing the updated permissions once in Zeron.

See `docs/captain-deck.md` in the repository for the full guide.
