# Quickshell desktop shell

The bar, panels and notifications around a Hyprland session: what the user
opens, glances at and dismisses on top of their windows.

## Language

**Panel**:
A named surface the user opens on top of their windows (power, run,
notifications, quick, wallpaper, slideshow). At most one is open at a time.
_Avoid_: menu, popup, drawer

**Edge panel**:
A panel glued to a screen edge, whose card flares into that edge and slides out
of it.
_Avoid_: flared panel, sliding panel

**Panel argument**:
What a panel is asked to open on, such as a feed or a quick-settings page. It
only applies to that one open.
_Avoid_: mailbox, pending page, requested feed

**Polkit dialog**:
The password prompt an app triggers by asking for privileges. It is not a
panel: the user doesn't open it, and only answering or cancelling closes it.
_Avoid_: auth panel, agent (that's a coding agent)

**Popup menu**:
A context menu anchored to an item, inside or outside a panel. It is not a
panel and doesn't close the open one.
_Avoid_: menu (alone), dropdown
