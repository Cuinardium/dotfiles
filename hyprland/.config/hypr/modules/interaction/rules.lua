--------------------------------
----      WINDOW RULES      ----
--------------------------------

-- Clipse (Clipboard Manager)
hl.window_rule({
    name = "clipse",
    match = { class = "^(clipse)$" },
    float = true,
    size = "622 652",
    stay_focused = true,
})

-- MPV Viewer
hl.window_rule({
    name = "mpv-viewer",
    match = { class = "^(mpv)$" },
    float = true,
    opaque = true,
})

-- Lofi Player
hl.window_rule({
    name = "mini-player",
    match = { class = "^(lofi.player)$" },
    float = true,
    size = "480 240",
})

-- File Explorer
hl.window_rule({
    name = "file-explorer",
    match = { class = "^(yazi|xdg-desktop-portal-gtk)$" },
    float = true,
    size = "800 700",
    center = false,
    pin = true,
})

-- Image Viewer
hl.window_rule({
    name = "image-viewer",
    match = { class = "^(feh)$" },
    float = true,
    size = "800 700",
    center = true,
    opaque = true,
})

-- Floating Terminals
hl.window_rule({
    name = "floating-terminal",
    match = { class = "^(term.float)$" },
    float = true,
    center = true,
    size = "800 500",
})

hl.window_rule({
    name = "proton pass",
    match = { class = "^(Proton Pass)$"},
    float = true,
    center = true,
    size = "800 500",
})

-- Opaque Tag
hl.window_rule({
    name = "opaque",
    match = { tag = "opaque" },
    opaque = true,
})

-- Global App Fixes
hl.window_rule({
    name = "global-app-fixes",
    match = { class = ".*" },
    suppress_event = "maximize",
})

-- SDDM / Empty Workspace Rule
hl.window_rule({
    name = "emptym",
    match = {
        workspace = "emptym",
        class = "^(sddm-greeter)$"
    },
    fullscreen = true,
    stay_focused = true,
    decorate = false,
    no_anim = true,
    border_size = 0,
    no_dim = true,
    rounding = 0,
    no_shadow = true,
})

-- Que agente vive en cada ventana (lo lee services/Agents.qml). Los patrones
-- de title matchean el titulo COMPLETO ("^Claude-" solo no matchea nada).
-- Son tags dinamicos ("agent-kind:claude*"): siguen al titulo, asi que
-- OpenCode queda taggeado tanto como "OpenCode" como "OC | <sesion>".
-- agent-launch ademas pone el tag estatico al lanzar, y agent-window el de los
-- agentes que corren en una terminal comun.
for kind, title in pairs({
    claude = "Claude-.*",
    pi = "Pi-.*",
    opencode = "OpenCode|OC \\| .*",
}) do
    hl.window_rule({
        name = "agent-kind " .. kind,
        match = { class = "^(agent)$", title = title },
        tag = "+agent-kind:" .. kind,
    })
end

-- Claude code no funciona bien para setear el urgent nativo de wayland
-- Entonces lo manejamos con agregarle este tag a la ventana de claude
-- Cada vez que necesita un input, al focusearla se lo sacamos
-- (el efecto "-urgent" borra el tag dinamico "urgent*": en modo dinamico se
-- le agrega el * antes de matchear).
hl.window_rule({
    name = "clear urgent",
    match = { tag = "urgent", focus = true },
    tag = "-urgent"
})

--------------------------------
----      LAYER RULES       ----
--------------------------------

hl.layer_rule({
    name = "rofi-slide-bottom",
    match = { namespace = "rofi" },
    animation = "slide bottom",
})

hl.layer_rule({
    name = "quickshell blur",
    match = { namespace = "quickshell" },
    blur = true,
    ignore_alpha = 0.1
})

--------------------------------
----        XWAYLAND        ----
--------------------------------

hl.config({
    xwayland = {
        force_zero_scaling = true,
    },
})
