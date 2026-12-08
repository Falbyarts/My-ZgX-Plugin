---
name: captain-deck-orchestrator
description: >-
  MANUAL / EXPLICIT OPT-IN ONLY. Use this skill ONLY when the user explicitly asks to use
  Captain Deck, Captain Deck orchestrator tools (`captain_*`), or manually invokes this skill
  with an orchestrator jobdesk. NEVER activate automatically for ordinary subagent delegation,
  general coding, research, or normal multi-step tasks.
---

# Captain Deck Orchestrator (v2)

Kapten Deck v2 memakai model **satu Captain = satu misi**. Captain Agent yang memutuskan approval worker; manusia hanya memantau dan menerima notifikasi untuk setiap keputusan.

Harness yang didukung: **OpenCode, Claude Code, Pi, Antigravity**. Tidak ada dukungan Codex, Hermes, Cursor, atau ACP generik di v2.

## 1. Aturan aktivasi

- Pakai **hanya** saat user meminta Captain Deck / tool `captain_*` secara eksplisit, atau menjalankan skill ini dengan jobdesk orkestrasi.
- Jangan pakai untuk delegasi subagent biasa, riset cepat, atau pekerjaan multi-langkah normal.

## 2. Pra-pemeriksaan (jangan menebak id)

1. `whoami` → catat `chat.id`, `deviceId`, `project.id`, `cwd`.
2. `captain_status {}` → cek apakah chat ini sudah Captain, crew aktif, atau item `needs_you` yang belum selesai.
3. Bila perlu harness/model berbeda, panggil `list_harnesses` lalu `list_models(harness)`. Jangan mengarang string model.

## 3. Enam tool (tetap)

Bergantung harness, tool tampil sebagai `captain_<nama>` atau `captain_deck__captain_<nama>`.

| Tool | Wajib | Opsi penting | Fungsi |
| :--- | :--- | :--- | :--- |
| `captain_status` | – | `captain_id`, `include_replies` (default `false`) | Baca Captain, crew, status, digest, dan `needs_you`. |
| `captain_promote` | – | `chat_id` (default chat pemanggil), `name`, `mission`, `rules` | Jadikan chat seorang Captain untuk satu misi. |
| `captain_spawn_worker` | `prompt` atau `workers[]` | `captain_id`, `role`, `task`, `harness`, `model`, `effort`, `project`, `device`, `cwd`, `handoff`, `workers[]` (maks 8) | Spawn satu atau beberapa worker. |
| `captain_message_worker` | `chat_id`, `text` | `mode = "queue"` \| `"steer"` | Kirim instruksi lanjutan atau koreksi di tengah jalan. |
| `captain_attach_worker` | `worker_chat` | `captain_id`, `role`, `task` | Kaitkan chat yang sudah ada sebagai worker. |
| `captain_update_digest` | – | `captain_id`, `mission`, `rules`, `digest`, `flag_needs_you`, `resolve_item_id`, **`decision`** | Tulis ringkasan, eskalasi blocker, selesaikan item, atau **putuskan input worker**. |

### Objek bersarang

- `captain_spawn_worker.handoff`: `role`, `task`, `harness`, `model`, `effort`, `prompt_template`. Gunakan `{{REPORT}}` untuk menyisipkan laporan worker sebelumnya. Dipakai oleh alur **Build → Review**.
- `captain_update_digest.flag_needs_you`: `title`, `detail`, `worker_chat`. Membuat item **Needs You** dan notifikasi ke manusia.
- **`captain_update_digest.decision`**: `chat_id` (chat worker yang menunggu input) + `answer`. Untuk prompt izin, pakai `allow` / `always` / `deny`; untuk pertanyaan bebas, isi jawaban teks. Setiap keputusan memicu notifikasi ke manusia.

## 4. Playbook

### A. Build → Review

1. `captain_promote` pada chat saat ini dengan `name`, `mission`, `rules` singkat.
2. `captain_spawn_worker` dengan `role = "builder"`, `prompt` jelas, dan `handoff` berisi `role = "reviewer"`, `harness` berbeda, serta `prompt_template` bertanda `{{REPORT}}`.
3. Saat builder selesai bersih, reviewer otomatis muncul. Captain menulis `digest` akhir via `captain_update_digest`.

### B. Parallel Swarm

1. `captain_promote` sekali.
2. Bagi kerja menjadi subtitle **tanpa tumpang tindih** (file/module berbeda antar worker).
3. Spawn semuanya dalam **satu** panggilan: `captain_spawn_worker { workers: [...] }`, maksimal 8.
4. Setelah laporan masuk, tulis satu `digest` ringkas. Captain akan berakhir dengan status `done` dan tetap terlihat di strip/Inspector.

### C. Keputusan worker (Captain yang memutuskan)

Saat worker menunggu input, Captain Deck mengirim ringkasan ke chat Captain. Jawab dengan:

```json
{
  "decision": {
    "chat_id": "<worker_chat_id>",
    "answer": "allow"
  },
  "digest": "Builder diizinkan melanjutkan migrasi."
}
```

Manusia menerima notifikasi untuk keputusan ini. Jangan menunggu tombol Allow/Deny — tombol tersebut tidak ada di v2.

### D. Steer vs Queue

- `mode = "steer"`: koreksi mendesak untuk worker yang sedang berjalan.
- `mode = "queue"` (default): instruksi lanjutan setelah turn selesai.

## 5. Aturan kebersihan

1. `role` dan `task` selalu singkat dan jelas.
2. Setiap worker paralel dapat **daftar file/module sendiri** dan larangan menyentuh pekerjaan rekan.
3. Worker `reviewer` / `verifier` bersifat **read-only**: jangan edit, stage, atau commit.
4. Jangan menulis `digest` berulang kali untuk hal yang sama; sekali cukup.
5. Captain selesai = `done`. Misi lama tidak dihapus otomatis; hapus hanya jika user meminta.
6. Tanpa aksi destruktif yang tidak diminta: jangan commit, push, force-reset, atau hapus file/branch user.
