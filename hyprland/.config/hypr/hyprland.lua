require("modules.appearance.look")

require("modules.environment.env")

require("modules.hardware.input")
require("modules.hardware.monitors")

require("modules.interaction.binds")
require("modules.interaction.rules")
require("modules.interaction.zen_mode")

-- Binds and rules only this machine has (gitignored, optional)
local extra = os.getenv("HOME") .. "/.config/hypr/modules/interaction/extra.local.lua"
local extraFile = io.open(extra)
if extraFile then
    extraFile:close()
    dofile(extra)
end

require("modules.programs.autostart")
require("modules.programs.programs")
