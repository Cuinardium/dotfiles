---@class MyPrograms
---@field terminal string The primary terminal emulator
---@field fileManager string Terminal-based file manager (yazi)
---@field musicterm string Mixtape TUI (feed del algoritmo + vault + radios)
---@field browser string Web browser command
---@field notes string Note-taking application command

local terminal = "kitty --single-instance"

---@type MyPrograms
local programs = {
    terminal = terminal,
    fileManager = terminal .. " --class=yazi -e yazi",
    musicterm = terminal .. " --class=mixtape.player --title=\"Mixtape\" --instance-group=music -e mixtape",
    browser = "firefox",
    notes = "obsidian",
}

return programs
