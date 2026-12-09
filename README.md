# My-ZgX-Plugin

Plugin **Zeron** buatan Falbyarts — gratis, *open-source*, dan berjalan sepenuhnya
di komputer kamu. Tidak ada data project yang dikirim ke mana pun.

**Bahasa:** Indonesia · [English](README.en.md)

![Heatmap-LocLabs di bawah kotak chat New Chat](assets/heatmap-loclabs.png)

---

## Daftar Plugin

Repo ini menampung **semua** plugin Falbyarts. Setiap plugin punya satu halaman
rilis yang selalu berisi versi terbaru.

| Plugin | Fungsi | Versi | Tautan |
| --- | --- | --- | --- |
| **Captain Deck** | Orkestrasi multi-agent: satu Captain mengatur kru worker untuk satu misi. Dilengkapi Crew Inspector, kartu Model & Penalaran, guard kejelasan misi, dan mode hemat token. Harness: OpenCode, Claude Code, Pi, Antigravity. | `2.0.0` | [Panduan](docs/captain-deck.md) · [Rilis](https://github.com/Falbyarts/My-ZgX-Plugin/releases/tag/captain-deck-v2.0.0) |
| **Heatmap-LocLabs** | Heatmap commit Git lokal setahun terakhir di bawah kotak chat New Chat. Lebar mengikuti composer, kartu detail saat hover, tombol refresh, dan pengaturan cakupan commit. | `1.4.4` | [Panduan](docs/heatmap-loclabs.md) · [Rilis](https://github.com/Falbyarts/My-ZgX-Plugin/releases/tag/heatmap-loclabs-v1.4.4) |

Panduan pemakaian lengkap tiap plugin ada di folder `docs/` dan di `README.md`
masing-masing plugin.

---

## Instalasi

**Prasyarat:** Zeron versi terbaru dan koneksi internet. Khusus Heatmap-LocLabs,
pasang [Git](https://git-scm.com/download/win) lebih dulu.

### 1. Link rilis *(disarankan)*

Buka **Settings → Plugins → Install…**, tempel salah satu link berikut, lalu klik
**Install** dan **Allow**.

| Plugin | Link rilis |
| --- | --- |
| Captain Deck | `https://github.com/Falbyarts/My-ZgX-Plugin/releases/tag/captain-deck-v2.0.0` |
| Heatmap-LocLabs | `https://github.com/Falbyarts/My-ZgX-Plugin/releases/tag/heatmap-loclabs-v1.4.4` |

### 2. File `.zeron-plugin`

Unduh file dari bagian **Assets** di halaman rilis *(jangan diekstrak)*, lalu buka
**Settings → Plugins → Install… → Choose file…**.

### 3. Langsung dari repository *(butuh Git)*

Cara ini mendukung tombol **Update** di Zeron. Tempel link folder plugin:

```text
https://github.com/Falbyarts/My-ZgX-Plugin/tree/main/plugins/heatmap-loclabs
```

---

## Memperbarui & Menghapus

| Aksi | Langkah |
| --- | --- |
| Perbarui dari link rilis / file | Pasang versi terbaru — Zeron menimpa versi lama. |
| Perbarui dari repository | **Settings → Plugins** → pilih plugin → **Update**. |
| Hapus plugin | **Settings → Plugins** → pilih plugin → **Remove**. Data project dan riwayat Git tidak tersentuh. |

---

## Troubleshooting

| Gejala | Solusi |
| --- | --- |
| Tombol **Install…** tidak ditemukan | Perbarui Zeron ke versi terbaru. |
| Error `git_missing` | Pasang Git, lalu tutup dan buka kembali Zeron. |
| Error `tampered` / `other_signer` | Unduh ulang dari halaman rilis resmi; jangan mengedit file plugin. |
| Heatmap kosong (abu-abu) | Folder project harus repo Git dengan minimal 1 commit. |
| Tulisan *"Reading your commits…"* macet | Cek `git --version`, klik ikon refresh, atau buka ulang Zeron. |
| Permintaan **Allow** muncul terus | **Settings → Plugins** → pilih plugin → **Allow**. |

Masih ada kendala? Buka **Issue** dengan menyertakan versi Zeron, sistem operasi,
dan pesan error yang muncul.

---

## Struktur Repository

```text
plugins/
  captain-deck/               Captain Deck v2.0.0 (signed, siap dipasang)
  heatmap-loclabs/            Heatmap-LocLabs v1.4.4 (signed, siap dipasang)
skills/
  captain-deck-orchestrator/  Skill orkestrator Captain Deck
docs/
  captain-deck.md             Panduan Captain Deck
  heatmap-loclabs.md          Panduan Heatmap-LocLabs
  development.md              Alur kerja pemeliharaan repo
assets/
  heatmap-loclabs.png         Pratinjau plugin
```

> Folder di `plugins/` adalah plugin yang sudah ditandatangani secara
> kriptografis. Mengubah isinya membuat signature tidak cocok.

---

## Privasi & Lisensi

- **100% lokal.** Plugin hanya membaca riwayat commit Git di komputer kamu, tidak
  perlu login, dan tidak mengirim data ke internet.
- **Lisensi:** [MIT](LICENSE) — bebas digunakan, diubah, dan dibagikan dengan
  mencantumkan atribusi.
