# Captain Deck v2

**Captain Deck v2** adalah plugin orkestrasi multi-agent native untuk **Zeron** dengan satu prinsip: **satu Captain untuk satu misi**. Kamu tidak perlu mengawasi setiap langkah — Captain (agent AI) yang mengatur crew dan memutuskan setiap permintaan input worker. Kamu hanya memantau lewat strip di atas composer dan **Crew Inspector**, dan mendapat notifikasi untuk setiap keputusan Captain.

V2 adalah penyederhanaan besar-besaran dari v1: **tanpa Floating Deck, tanpa lampiran file/gambar, tanpa menu klik-kanan, tanpa preset Compare/New, tanpa virtual Captain/Synthesize, tanpa penghemat-token otomatis**. Semua bekerja lokal di Zeron, tanpa CLI eksternal tanpa kirim data keluar.

Harness yang didukung v2: **OpenCode, Claude Code, Pi, Antigravity**.

---

## Cara kerja singkat

1. Captains dibuat otomatis saat kamu menjalankan misi **Build → Review** atau **Parallel Swarm**, atau dengan mempromosikan chat melalui tool `captain_promote`.
2. Captain mempromosikan/membuat worker lewat 6 tool `captain_*` dan mengirim instruksi (`queue`) atau koreksi (`steer`).
3. Saat worker selesai, laporannya dikirim langsung ke chat Captain. Captain menulis ringkasan di **Live Digest**.
4. Saat worker butuh keputusan, Captain Deck mengirim pertanyaan ke chat Captain. Captain menjawab lewat `captain_update_digest { decision = { chat_id, answer } }`; kamu mendapat notifikasi.
5. Saat Captain selesai, statusnya menjadi **done** dan tetap terlihat — tidak diarsipkan atau dihapus otomatis.

---

## Fitur Utama

### 1. Slash command + shortcut
- Ketik **`/captain`** di composer (atau `/captain-deck`, `/deck`) untuk langsung membuka **Crew Inspector**.
- Atau tekan **`Ctrl+Shift+O`** (`Cmd+Shift+O`). Tidak ada kartu Deck yang muncul — yang dibuka adalah panel Inspector di sisi chat.

### 2. Composer Orchestrator Strip
- Bar ringkas otomatis di atas composer saat kamu berada di chat Captain/Worker.
- Menampilkan status live (`working`, `input`, `failed`, `done`), ringkasan crew, dan daftar hal yang perlu kamu tahu (**Needs You**, bersifat **read-only** — tidak ada tombol Allow/Deny/Resolve).
- Akses cepat ke **Inspector** dan **Hide**. Saat disembunyikan, muncul *restore pill* mini untuk memunculkannya kembali.
- Spacer di transkrip menjaga baris streaming dan dialog persetujuan native tidak tertutup.

### 3. Crew Inspector
- Tab di panel samping untuk memantau satu misi: judul & status Captain, misi, shared rules, **Live Digest** yang bisa dilipat, dan daftar attention.
- Aksi operasional: **Quick Spawn Worker** (role, harness, model, effort, task, prompt) serta **Stop / Retry / Steer / Open / Detach** per worker.
- Tombol **Open chat** untuk lompat ke percakapan Captain.

### 4. Badge sidebar & hover card
- Badge **Captain** dan pill **`↳ role`** ditempatkan *setelah* `.session-title`, sehingga rename inline bawaan Zeron tetap berfungsi normal.
- Warna mengikuti tema Zeron. Hover card menampilkan ringkasan status, task, dan Captain induk.

### 5. Service latar belakang + 6 native agent tools
Service (`service.luau`) berjalan terus di engine Zeron, mendengarkan `turn.started`, `turn.finished`, `turn.errored`, `chat.awaiting_input`, `chat.input_answered`, dan `model.changed`.

Tool yang tersedia untuk agent di harness mana pun:
- `captain_status` — baca Captain, crew, digest, dan item Needs You.
- `captain_promote` — promosikan chat menjadi Captain.
- `captain_spawn_worker` — spawn satu worker atau batch hingga 8 worker (mendukung `handoff`).
- `captain_message_worker` — kirim `queue` atau `steer`.
- `captain_attach_worker` — kaitkan chat yang sudah ada.
- `captain_update_digest` — tulis mission/rules/digest, eskalasi `flag_needs_you`, selesaikan `resolve_item_id`, dan **putuskan input worker lewat `decision`**.

Setiap keputusan Captain memicu notifikasi Zeron. Tidak ada tombol persetujuan manusia di v2.

### 6. Dua alur siap pakai
- **Build → Review:** builder mengerjakan tugas; saat selesai bersih, reviewer di harness lain otomatis di-spawn dengan laporan builder disisipkan lewat `{{REPORT}}`.
- **Parallel Swarm:** daftar subtugas (satu per baris, maksimal 8) dijalankan paralel di bawah satu Captain.

Skill manual **`captain-deck-orchestrator`** ([`skills/captain-deck-orchestrator/SKILL.md`](../skills/captain-deck-orchestrator/SKILL.md)) menjelaskan keenam tool. Skill ini **hanya aktif bila diminta eksplisit**.

---

## Persyaratan

- Zeron versi terbaru.
- Minimal satu dari harness berikut sudah terpasang & login: **OpenCode, Claude Code, Pi, Antigravity**.
- Tidak perlu CLI eksternal, Docker, atau akun pihak ketiga.

---

## Cara Memasang

### Cara 1 — Link rilis (disarankan)
1. Salin: `https://github.com/Falbyarts/My-ZgX-Plugin/releases/tag/captain-deck-v2.0.0`
2. Zeron → **Settings** → **Plugins** → **Install…**, tempel link, klik **Install**.
3. Periksa izin, klik **Allow** / **Izinkan**.
4. Ketik **`/captain`** atau tekan **Ctrl+Shift+O** untuk membuka Crew Inspector.

### Cara 2 — File `.zeron-plugin`
1. Unduh `captain-deck-2.0.0.zeron-plugin` dari halaman rilis *(jangan diekstrak)*.
2. Zeron → **Settings** → **Plugins** → **Install…** → **Choose file…**, pilih file itu, klik **Allow**.

### Cara 3 — Langsung dari repository
Tempel `https://github.com/Falbyarts/My-ZgX-Plugin/tree/main/plugins/captain-deck` ke kolom **Link** di **Install…**, lalu **Allow**.

> **Catatan upgrade dari v1.x:** izin berubah (`files.read` dicopot) dan versi naik ke 2.0.0. Zeron akan meminta persetujuan ulang. Floating Deck, menu klik-kanan, lampiran file, dan fitur token-saving lama tidak lagi tersedia.

---

## Pengaturan (Settings → Plugins → Captain Deck)

| Pengaturan | Default | Fungsi |
| --- | --- | --- |
| **Show sidebar badges** | Aktif | Menampilkan badge Captain / `↳ role` di samping judul chat. |
| **Show composer orchestrator strip** | Aktif | Menampilkan bar ringkas Captain/Crew di atas composer dengan akses ke Inspector. |

Auto-report dan notifikasi kini **selalu aktif** sebagai bagian dari desain v2 — tidak ada lagi toggle untuk keduanya.

---

## Izin yang Diminta

| Izin | Kegunaan |
| --- | --- |
| `ui.add` | Badge sidebar, hover card, strip composer, slash command. |
| `panel.tabs` | Membuka tab Crew Inspector di panel samping. |
| `navigate` | Melompat ke chat Captain atau worker. |
| `draft` | Membaca draft composer untuk mendeteksi `/captain`. |
| `compose` | Membersihkan token `/captain` dari composer. |
| `sessions.read` | Membaca daftar chat/project dan event turn. |
| `messages.read` | Membaca balasan terakhir worker untuk laporan. |
| `messages.send` | Membuat chat Captain/worker dan mengirim pesan/steer. |
| `models.read` | Membaca katalog model dari harness yang tersedia. |
| `notifications` | Mengirim notifikasi untuk setiap keputusan Captain. |
| `service` | Menjalankan engine orkestrasi di latar belakang. |
| `tools` | Mengekspos 6 tool orkestrasi ke agent. |

Tidak ada izin `commands` (shell), `network`, `native`, atau `files.read`.

---

## Riwayat Pembaruan

### v2.0.0
- **Fokus satu misi:** satu Captain = satu misi; status akhir `done` tetap terlihat, tanpa arsip/hapus otomatis.
- **Captain yang memutuskan:** panel Needs You bersifat read-only; keputusan worker dijawab lewat `captain_update_digest.decision`, dengan notifikasi untuk setiap keputusan.
- **UI dirampingkan:** Floating Deck 4-tab, menu klik-kanan, preset Compare/New, lampiran file, shader border, quick preset, dan sticky defaults dihapus. `/captain` dan `Ctrl+Shift+O` kini membuka Crew Inspector.
- **Harness dibatasi** menjadi OpenCode, Claude Code, Pi, Antigravity.
- **Mesin token-saving dihapus:** batch auto-report, compact prompts, virtual Captain/Synthesize, probe harness, dan sinkronisasi setting orkestrasi.
- **Alur tetap dua:** Build → Review (handoff `{{REPORT}}`) dan Parallel Swarm (maks 8 worker).
- Tool `captain_update_digest` mendapat field `decision`.

### Riwayat versi 1.x
v1.3.1, v1.3.0, v1.2.2, v1.2.1, v1.2.0, v1.1.2, v1.1.1 — arsip dari implementasi framework penuh. Rincian ada di tag rilis masing-masing.

---

## Troubleshooting

| Gejala | Solusi |
| --- | --- |
| Banner *Orchestration service needs attention* | Pastikan plugin diizinkan di **Settings → Plugins → Captain Deck → Allow**, lalu klik **Retry**. |
| Harness target gagal saat spawn | Pastikan OpenCode/Claude Code/Pi/Antigravity terpasang & login di **Settings → Providers**. |
| `/captain` tidak membuka apa pun | Pastikan draft composer benar-benar `/captain` (spasi di akhir), atau pakai **Ctrl+Shift+O**. |
| Strip tersembunyi | Klik *restore pill* di kanan atas composer. |
| Auto-report berhenti setelah banyak giliran | Zeron punya loop guard 16 pesan otomatis berturut-turut. Kirim satu pesan manual di chat Captain untuk mereset. |
