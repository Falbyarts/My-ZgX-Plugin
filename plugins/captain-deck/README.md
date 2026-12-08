# Captain Deck v2

Lightweight multi-agent orchestration plugin for **Zeron**.

One Captain owns one mission. The Captain agent coordinates its crew and decides worker approvals; you monitor from a compact strip above the composer and the Crew Inspector, and get a Zeron notification for every Captain decision.

## Highlights

- **Composer Orchestrator Strip** — live Captain/crew status, read-only Needs You list, quick access to the Inspector, and a restore pill.
- **Crew Inspector** — mission, shared rules, Live Digest, crew list, quick spawn, and Stop / Retry / Steer / Open / Detach per worker.
- **Fast access** — type `/captain` in the composer or press `Ctrl+Shift+O` (`Cmd+Shift+O`) to open the Crew Inspector; sidebar badges keep Captain and worker roles visible during inline rename.
- **Two workflows** — Build → Review with automatic `{{REPORT}}` handoff, and Parallel Swarm with up to 8 workers.
- **Fixed harness set** — OpenCode, Claude Code, Pi, Antigravity.
- **Six native agent tools** — `captain_status`, `captain_promote`, `captain_spawn_worker`, `captain_message_worker`, `captain_attach_worker`, `captain_update_digest` (now with `decision` for answering a worker's awaited input).
- **Background service** — tracks turn events, auto-reports worker results to the Captain, and notifies the human on every decision.

## What changed in v2

The Floating Deck, right-click session menus, file/image attachments, Compare/New presets, virtual Captain/Synthesize, quick presets, sticky defaults, and the batch/compact token-saving engine were removed. Captain status stays `done` after a mission instead of being archived. Installing v2 requires allowing the updated permissions once in Zeron.

See `docs/captain-deck.md` in the repository for the full guide.
