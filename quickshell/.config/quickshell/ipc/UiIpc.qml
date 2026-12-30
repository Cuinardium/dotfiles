import Quickshell
import Quickshell.Io
import qs.services

// Operates whatever is on screen like a hand would. See services/UiDriver.qml
// and docs/ipc.md.
//
// window: a name from `windows`, or "" for the open menu, else the open panel.
// element: an id or a label from `tree`. Every reply is JSON with `ok`.
Scope {
    IpcHandler {
        target: "ui"

        function windows(): string {
            return JSON.stringify(UiDriver.windows());
        }
        // {window, info, elements: [{id, kind, label, enabled, onScreen, ...}]}
        function tree(window: string): string {
            return JSON.stringify(UiDriver.tree(window));
        }
        // button: "left" | "right" | "middle"
        function click(window: string, element: string, button: string): string {
            return JSON.stringify(UiDriver.click(window, element, button));
        }
        // Stays hovered until `unhover` or the next click, wheel or drag.
        function hover(window: string, element: string): string {
            return JSON.stringify(UiDriver.hover(window, element));
        }
        function unhover(window: string): string {
            return JSON.stringify(UiDriver.unhover(window));
        }
        // steps: wheel notches, positive is up (or right).
        function wheel(window: string, element: string, steps: int, horizontal: bool): string {
            return JSON.stringify(UiDriver.wheel(window, element, steps, horizontal));
        }
        function drag(window: string, element: string, dx: int, dy: int): string {
            return JSON.stringify(UiDriver.drag(window, element, dx, dy));
        }
        // value: 0..1
        function slide(window: string, element: string, value: real): string {
            return JSON.stringify(UiDriver.slide(window, element, value));
        }
        // combo: "Down", "ctrl+shift+Tab", "a"...
        function key(window: string, combo: string): string {
            return JSON.stringify(UiDriver.key(window, combo));
        }
        // Into the focused field. Not for passwords: arguments show in `ps`.
        function type(window: string, text: string): string {
            return JSON.stringify(UiDriver.type(window, text));
        }
    }
}
