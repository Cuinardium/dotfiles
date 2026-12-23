local mainMod  = "SUPER"
local cache    = os.getenv("HOME") .. "/.cache/hyprland/zen_mode"

local active = {
    decoration = {
        active_opacity   = 1.0,
        inactive_opacity = 0,
        blur             = { enabled = false },
    },
}

local inactive = {
    decoration = {
        active_opacity   = 0.9,
        inactive_opacity = 0.9,
        blur             = { enabled = true },
    },
}

local function read_state()
    local f = io.open(cache, "r")
    if not f then return false end
    local v = f:read("*l")
    f:close()
    return v == "enabled"
end

local function write_state(v)
    local f = io.open(cache, "w")
    if f then
        f:write(v and "enabled" or "disabled")
        f:close()
    end
end

-- Set the bar explicitly (hide/show, never toggle) so it can't drift out of
-- sync with the zen state. Retries for ~10s because at login this runs before
-- autostart has launched quickshell.
local function sync_bar(hide)
    local action = hide and "hide" or "show"
    os.execute("sh -c 'for i in $(seq 50); do qs ipc call bar " .. action
        .. " >/dev/null 2>&1 && exit 0; sleep 0.2; done' &")
end

local enabled = read_state()
hl.config(enabled and active or inactive)

-- Runs on login and on every config reload: keep the bar hidden while zen is
-- on. When zen is off we leave the bar alone, so a manual toggle-bar survives
-- config reloads.
if enabled then
    sync_bar(true)
end

local function toggle()
    enabled = not enabled
    write_state(enabled)
    os.execute("hyprctl reload &")
    sync_bar(enabled)
end

hl.bind(mainMod .. "+ SHIFT + I", toggle)
