// Bridge to hot-reload the Matugen theme in OpenCode Desktop: native theme discovery
// (themes/matugen-desktop.json, since v2.6.3) only rescans on startup or when opening
// Settings > Appearance, not on file changes. This plugin is loaded with
// `--plugin-dir ... --plugin-hot` so rewriting theme.json reloads the theme without
// the plugin trust prompt.
// Cleanup steps: ~/dotfiles/matugen/README.md#opencode
const plugin = require("@opencode/plugin")
const theme = require("./theme.json")

module.exports = plugin.defineWindow((ctx) => {
  ctx.AddTheme(theme)
})
