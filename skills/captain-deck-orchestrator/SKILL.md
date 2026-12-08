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

## 2. Guard Kejelasan Misi & Izin Harness (WAJIB)

Captain adalah orkestrator yang bertanggung jawab penuh memahami tujuan sebelum membagi tugas ke worker:

1. **Ikuti mode izin asli chat Captain** (`supervised`, `auto-accept-edits`, `auto`, `full-access`) yang dipilih user di harness chat. Jangan melampaui tingkat otonomi yang diizinkan user.
2. **JANGAN langsung `captain_spawn_worker`** jika:
   - Prompt atau tujuan user masih kurang lengkap, samar, multi-tafsir, atau memiliki beberapa keputusan desain penting.
   - Misi berpotensi merusak atau mengubah banyak bagian proyek (refactor besar, hapus file/tabel, migrasi skema, ubah kontrak API/izin, perintah git destruktif).
3. **Wajib klarifikasi terlebih dahulu memakai tool pertanyaan / interview bawaan harness**:
   - Antigravity: `ask_question` (atau pertanyaan pilihan ganda ringkas, gaya `/grill-me`).
   - Claude Code / OpenCode / Pi: tool pertanyaan / interview bawaan harness masing-masing, atau pertanyaan singkat terstruktur langsung di chat.
   - Tanyakan hanya hal yang benar-benar menentukan arah kerja, ruang lingkup file, dan risiko — jangan bertele-tele.
4. **Kapan boleh langsung menjalankan worker tanpa bertanya**:
   - Misi bersifat *read-only* / audit / riset dengan ruang lingkup yang sudah jelas, **atau**
   - User secara eksplisit meminta langsung jalan / mode otonom / *full access* / `/goal` (atau perintah otonom serupa di harness lain).
5. **Konfirmasi ke Guard runtime**:
   - Pada `captain_promote`, kirim `execution_mode`: `"follow_harness"` (default), `"ask_first"`, atau `"autonomous"` (hanya bila user meminta langsung jalan/otonom).
   - Setelah kebutuhan & batasan jelas, kirim `mission_clear: true` saat memanggil `captain_spawn_worker`. Jika tool mengembalikan `blocked_by_guard: true`, **berhenti dan tanya user dulu**.
6. **Keputusan worker berisiko**: saat worker menunggu persetujuan yang berisiko merusak proyek atau belum disetujui user, JANGAN asal `allow` — naikkan ke user lewat `flag_needs_you` dan minta konfirmasi dulu.

## 3. Pra-pemeriksaan (jangan menebak id)

1. `whoami` → catat `chat.id`, `deviceId`, `project.id`, `cwd`.
2. `captain_status {}` → cek apakah chat ini sudah Captain, crew aktif, atau item `needs_you` yang belum selesai.
3. Bila perlu harness/model berbeda, panggil `list_harnesses` lalu `list_models(harness)`. Jangan mengarang string model.

## 3. Enam tool (tetap)

Bergantung harness, tool tampil sebagai `captain_<nama>` atau `captain_deck__captain_<nama>`.

| Tool | Wajib | Opsi penting | Fungsi |
| :--- | :--- | :--- | :--- |
| `captain_status` | – | `captain_id`, `include_replies` (default `false`) | Baca Captain, crew, status, digest, dan `needs_you`. |
| `captain_promote` | – | `chat_id` (default chat pemanggil), `name`, `mission`, `rules`, `execution_mode` (`follow_harness`\|`ask_first`\|`autonomous`), `mission_clear` | Jadikan chat seorang Captain untuk satu misi. |
| `captain_spawn_worker` | `prompt` atau `workers[]` | `captain_id`, `role`, `task`, `harness`, `model`, `effort`, `project`, `device`, `cwd`, `handoff`, `mission_clear`, `workers[]` (maks 8) | Spawn satu atau beberapa worker (dilindungi Guard Kejelasan Misi). |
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

1. `captain_promote` sekali (default `auto_report: true`).
2. Bagi kerja menjadi subtugas **tanpa tumpang tindih** (file/module berbeda antar worker).
3. Spawn semuanya dalam **satu** panggilan: `captain_spawn_worker { workers: [...] }`, maksimal 8.
4. **Hemat token (Anti Double-Turn):** setelah spawn dengan `auto_report: true`, akhiri turn tanpa `wait_for_turn` — Mode Hemat Token menggabungkan laporan worker paralel ke satu `[Captain Deck · Laporan Gabungan (N worker)]`. Jika perlu memblokir dengan `wait_for_turn`, kirim `auto_report: false`.
5. Setelah laporan masuk, tulis satu `digest` ringkas via `captain_update_digest` (otomatis membersihkan antrean laporan tertunda). Captain akan berakhir dengan status `done` dan tetap terlihat di strip/Inspector.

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
