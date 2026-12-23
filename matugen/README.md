# Matugen Configuration & Dank16 Integration

This is an auxiliary README documenting the `.config/matugen/` directory within these dotfiles with all the templates for theming other apps.

> **Attribution Notice:** > Templates for kitty and neovim realy heavily on [AvengeMedia/DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell). Specifically, the `dank16` Go binary (for calculating Delta Phi Star contrast) and the Neovim live-reload template (`template.lua`) are almost direct copies of the source code from that repository. They have been extracted and modified here to work in a standalone Matugen environment without requiring the full DMS daemon.

## Directory Structure

```text
~/.config/matugen/
├── config.toml                # Matugen configuration and template outputs
├── dank16/                    # Standalone Go module for DPS contrast math (Derived from DMS)
│   ├── dank-gen.go            
│   ├── go.mod                 
│   └── go.sum                 
└── templates/                 # Matugen templates
    ├── template.lua           # Neovim base46 live-reload template (Derived from DMS)
    ├── hyprland-colors.conf   
    ├── ...
```

## Setup Instructions

### 1. Compile the `dank-gen` Binary
The custom Go binary calculates 16-color ANSI palettes using DPS contrast. 

```bash
cd ~/.config/matugen/dank16
go build -o dank-gen
mv dank-gen ~/.local/bin/
```

### 2. Wrapper Script (`set-theme`)
This script handles the execution order: extracting the seed color, generating the `dank16` JSON, and passing it to Matugen. 

Save to `~/.local/bin/set-theme` and make executable (`chmod +x`):

### 3. Hyprland Integration
To utilize the script within Hyprland ensure the go binary and wrapper script are in hyprland's `PATH`.

## Template Usage

Templates inside `~/.config/matugen/templates/` have access to both standard Matugen variables (`{{colors...}}`) and the injected `dank16` object.

* **Standard Hex:** `{{ dank16.color0.default.hex }}` (outputs `#1e1e2e`)
* **Stripped Hex (Hyprland):** `{{ dank16.color1.default.strip }}` (outputs `1e1e2e`)

## Neovim Integration

The Neovim integration uses the `NvChad/base46` fork to tint a base colorscheme (e.g., Gruvbox) using the Matugen seed color. The template logic is adapted directly from DMS.

## OpenCode

Two separate theme systems:

- **TUI/CLI**: `templates/opencode-colors.json` -> `~/.config/opencode/themes/matugen.json` (V2 format). Selected in `cli.json` (`theme.name: "matugen"`). The `post_hook` sends `SIGUSR2` to the `opencode` TUI process to reload it after changing wallpaper.
- **Desktop GUI**: `templates/opencode-desktop.json` (format `desktop-theme.json`) writes:
  - `~/.config/opencode/plugins/matugen-theme/theme.json`, used by the local GUI plugin (shows as `matugen:matugen`) for live hot reload.
  - `~/.config/opencode/themes/matugen-desktop.json`, for Desktop's native custom-theme discovery (listed as `matugen`).

**Why the plugin is still here**: since v2.6.3 Desktop reads `themes/matugen-desktop.json` natively, but only rescans at startup or when opening Settings > Appearance / the theme picker — there is no filesystem watcher yet, so changing wallpaper with Desktop open does not update the native theme. The plugin is loaded with `--plugin-dir ... --plugin-hot` (bypasses the trust prompt and watches `theme.json`), so select `matugen:matugen` in Settings > Appearance > Theme. Once Desktop's native discovery watches files (or rescans automatically), remove `--plugin-dir /home/cuini/.config/opencode/plugins/matugen-theme --plugin-hot` from `Exec=` in `~/.local/share/applications/opencode-desktop.desktop`, select nativo `matugen`, delete `templates.opencode-desktop` from `config.toml`, and remove `plugins/matugen-theme/` from the dotfiles repo.


