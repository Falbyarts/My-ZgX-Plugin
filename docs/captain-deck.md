# Captain Deck v2

**Captain Deck v2** adalah plugin orkestrasi multi-agent native untuk **Zeron** dengan satu prinsip: **satu Captain untuk satu misi**. Kamu tidak perlu mengawasi setiap langkah — Captain (agent AI) yang mengatur crew dan memutuskan setiap permintaan input worker. Kamu hanya memantau lewat strip di atas composer dan **Crew Inspector**, dan mendapat notifikasi untuk setiap keputusan Captain.

V2 adalah penyederhanaan besar-besaran dari v1: **tanpa Floating Deck, tanpa lampiran file/gambar, tanpa menu klik-kanan, tanpa preset Compare/New, tanpa virtual Captain/Synthesize**, sambil **tetap mempertahankan Mode Hemat Token** (penggabungan laporan worker paralel / batch auto-report, instruksi & cuplikan ringkas, anti-double-turn, serta `include_replies=false`). Semua bekerja lokal di Zeron, tanpa CLI eksternal tanpa kirim data keluar.

Harness yang didukung v2: **OpenCode, Claude Code, Pi, Antigravity**.

---

## Cara kerja singkat

1. Misi dapat dimulai langsung dari tombol **Mulai Misi Baru** atau **Jadikan chat ini Captain** di **Crew Inspector** (`/captain` atau `Ctrl+Shift+O`), atau dengan meminta agent memanggil tool `captain_promote` & `captain_spawn_worker`.
2. Captain mempromosikan/membuat worker lewat 6 tool `captain_*` dan mengirim instruksi (`queue`) atau koreksi (`steer`).
3. Saat worker paralel selesai, laporannya digabungkan secara otomatis dalam satu pesan (**Mode hemat token**) lalu dikirim ke chat Captain. Captain menulis ringkasan di **Live Digest**.
4. Saat worker butuh keputusan, Captain Deck mengirim pertanyaan ke chat Captain. Captain menjawab lewat `captain_update_digest { decision = { chat_id, answer } }`; kamu mendapat notifikasi dan bisa membuka chat terkait langsung dari daftar **Perlu Perhatian**.
5. Saat Captain selesai, statusnya menjadi **Selesai** (`done`) dan tetap terlihat — tidak diarsipkan atau dihapus otomatis.

---

## Fitur Utama

### 1. Slash command + shortcut
- Ketik **`/captain`** (muncul langsung di menu `/` saat mengetik `/c` atau `/deck`) untuk membuka **Crew Inspector** tanpa menghapus teks draft yang sudah kamu ketik.
- Atau tekan **`Ctrl+Shift+O`** (`Cmd+Shift+O`). Inspector selalu terbuka (bahkan saat belum ada Captain) dengan panduan awal dan tombol 1-klik untuk memulai misi.

### 2. Composer Orchestrator Strip
- Bar ringkas solid di atas composer saat kamu berada di chat Captain/Worker.
- Menampilkan status live (`Berjalan`, `Menunggu keputusan`, `Error`, `Selesai`), jumlah worker selesai, dan ringkasan hal yang perlu perhatian.
- Tombol jelas dengan tooltip: **Buka Inspector** dan **Sembunyikan strip**. Saat disembunyikan, muncul tombol **Tampilkan strip · {nama}** untuk memunculkannya kembali.
- Spacer di transkrip menjaga baris streaming dan dialog persetujuan native tidak tertutup.

### 3. Crew Inspector
- Tab di panel samping bertata letak kartu rapi untuk memulai dan memantau misi: kartu header Captain (dengan ikon asli provider & indikator **Guard kejelasan aktif** / **Hemat token aktif**), kartu **Misi · Aturan Bersama · Ringkasan Hasil** (`Baca semua` / `Ringkas`), indikator status **Semua berjalan lancar** atau kartu **Perlu Perhatian** yang bisa diklik (**Buka chat**), dan kartu per worker yang terurut rapi.
- **Kartu Model & Penalaran Inline:** tertanam langsung sebagai kartu ringkas di dalam panel kanan (bukan popup) dengan **ikon SVG asli semua provider** (Antigravity, Claude Code, OpenCode, Pi), pencarian model, bintang favorit, daftar model asli dari Zeron tanpa entri dummy, serta **slider ASCII interaktif untuk tingkat penalaran (Reasoning / Effort)**.
- **Guard Kejelasan Misi (ikut izin chat harness):** Captain menahan spawn worker dan bertanya klarifikasi dulu (memakai tool pertanyaan/interview bawaan harness) apabila misi kurang lengkap, ambigu, atau berisiko merusak proyek — kecuali user memang memilih mode **Langsung jalankan (Otonom / Full access)** atau memakai perintah otonom seperti `/goal`.
- Aksi operasional berbahasa Indonesia lengkap dengan tooltip & konfirmasi aman: **Buka chat**, **Arahkan**, **Ulangi**, **Hentikan** *(hanya muncul saat worker aktif)*, **Lepas** (dengan konfirmasi), dan **Hapus** (dengan konfirmasi; chat asli tetap aman).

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

> **Catatan upgrade dari v1.x:** izin berubah (`files.read` dicopot) dan versi naik ke 2.0.0. Zeron akan meminta persetujuan ulang. Floating Deck, menu klik-kanan, lampiran file, preset Compare/New, virtual Captain, dan sticky defaults diganti dengan Crew Inspector + Mode hemat token bawaan.

---

## Pengaturan (Settings → Plugins → Captain Deck)

| Pengaturan | Default | Fungsi |
| --- | --- | --- |
| **Show sidebar badges** | Aktif | Menampilkan badge Captain / `↳ role` di samping judul chat. |
| **Show composer orchestrator strip** | Aktif | Menampilkan bar ringkas Captain/Crew di atas composer dengan akses ke Inspector. |
| **Mode hemat token** | Aktif | Menggabungkan laporan worker paralel menjadi satu pesan (*batch*), meringkas output & cuplikan laporan worker, serta mencegah balasan dobel setelah digest diperbarui. |
| **Guard kejelasan misi Captain** | Aktif | Menahan Captain agar tidak langsung spawn worker jika misi belum jelas, ambigu, atau berisiko merusak proyek; Captain bertanya dulu mengikuti mode izin chat harness kecuali user memilih otonom/full access. |

Notifikasi keputusan Captain selalu aktif sebagai bagian dari desain v2; `auto_report` dapat dikontrol per Captain/worker oleh agent melalui tool `captain_promote` dan `captain_spawn_worker`.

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
- **Mode hemat token built-in:** menggabungkan laporan worker paralel (*batch auto-report* dalam 1 pesan), instruksi output ringkas + cuplikan akhir yang padat, anti-double-turn saat digest diperbarui, dukungan flag `auto_report`, dan `include_replies=false` default pada `captain_status`.
- **UI & akses ramah pengguna awam:** Crew Inspector terbuka langsung lewat `/captain` (muncul di menu `/` tanpa menghapus draft) atau `Ctrl+Shift+O`, dilengkapi onboarding + tombol **Mulai Misi Baru** & **Jadikan chat ini Captain**, label Bahasa Indonesia seragam dengan tooltip, item **Perlu Perhatian** bisa diklik **Buka chat**, dan konfirmasi 2-langkah untuk **Hapus dari pantauan** & **Lepas**.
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
