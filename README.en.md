# My-ZgX-Plugin

**Zeron** plugins by Falbyarts — free, open-source, and fully local. No project
data ever leaves your computer.

**Language:** [Indonesia](README.md) · English

![Heatmap-LocLabs under the New Chat composer](assets/heatmap-loclabs.png)

---

## Plugins

This repository hosts **all** Falbyarts plugins. Each plugin has a single release
page that always points to its newest version.

| Plugin | What it does | Version | Links |
| --- | --- | --- | --- |
| **Captain Deck** | Multi-agent orchestration: one Captain runs a crew of workers for a single mission, with a Crew Inspector, inline Model & Reasoning card, mission clarity guard, and token-saving mode. Harnesses: OpenCode, Claude Code, Pi, Antigravity. | `2.0.0` | [Guide](docs/captain-deck.md) · [Release](https://github.com/Falbyarts/My-ZgX-Plugin/releases/tag/captain-deck-v2.0.0) |
| **Heatmap-LocLabs** | A year-long local Git commit heatmap under the New Chat composer. Follows the composer width, shows hover commit cards, has a refresh button and commit-scope settings. | `1.4.4` | [Guide](docs/heatmap-loclabs.md) · [Release](https://github.com/Falbyarts/My-ZgX-Plugin/releases/tag/heatmap-loclabs-v1.4.4) |

Full usage guides live in `docs/` and in each plugin's own `README.md`.

---

## Installation

**Requirements:** the latest Zeron and an internet connection. For Heatmap-LocLabs,
install [Git](https://git-scm.com/download/win) first.

### 1. Release link *(recommended)*

Open **Settings → Plugins → Install…**, paste one of the links below, then click
**Install** and **Allow**.

| Plugin | Release link |
| --- | --- |
| Captain Deck | `https://github.com/Falbyarts/My-ZgX-Plugin/releases/tag/captain-deck-v2.0.0` |
| Heatmap-LocLabs | `https://github.com/Falbyarts/My-ZgX-Plugin/releases/tag/heatmap-loclabs-v1.4.4` |

### 2. `.zeron-plugin` file

Download the file from the **Assets** section of a release *(do not extract it)*,
then use **Settings → Plugins → Install… → Choose file…**.

### 3. Straight from the repository *(Git required)*

This method supports the **Update** button in Zeron. Paste a plugin folder link:

```text
https://github.com/Falbyarts/My-ZgX-Plugin/tree/main/plugins/heatmap-loclabs
```

---

## Updating & Uninstalling

| Action | Steps |
| --- | --- |
| Update from a release link / file | Install the newer version — Zeron replaces the old one. |
| Update from the repository | **Settings → Plugins** → pick the plugin → **Update**. |
| Uninstall | **Settings → Plugins** → pick the plugin → **Remove**. Projects and Git history stay untouched. |

---

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| **Install…** button is missing | Update Zeron to the latest version. |
| `git_missing` error | Install Git, then restart Zeron. |
| `tampered` / `other_signer` error | Re-download from the official release page; never edit plugin files. |
| Empty (gray) heatmap | The project folder must be a Git repo with at least 1 commit. |
| *"Reading your commits…"* never finishes | Check `git --version`, click refresh, or restart Zeron. |
| **Allow** keeps being requested | **Settings → Plugins** → pick the plugin → **Allow**. |

Still stuck? Open an **Issue** with your Zeron version, OS, and the error message.

---

## Repository Layout

```text
plugins/
  captain-deck/               Captain Deck v2.0.0 (signed, ready to install)
  heatmap-loclabs/            Heatmap-LocLabs v1.4.4 (signed, ready to install)
skills/
  captain-deck-orchestrator/  Captain Deck orchestrator skill
docs/
  captain-deck.md             Captain Deck guide
  heatmap-loclabs.md          Heatmap-LocLabs guide
  development.md              Repository maintenance workflow
assets/
  heatmap-loclabs.png         Plugin preview
```

> Folders in `plugins/` are cryptographically signed. Editing their contents
> breaks the signature.

---

## Privacy & License

- **100% local.** Plugins only read Git history on your own machine — no login, no
  data sent anywhere.
- **License:** [MIT](LICENSE) — free to use, modify, and share with attribution.
