import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.services

import "../util/IpcReply.js" as Reply

// Workspaces, power, dictation and the resource gauges.
Scope {
    IpcHandler {
        target: "workspaces"

        // JSON [{id, name, monitor, focused, active, urgent}], without special ones (they get no pill).
        function list(): string {
            return JSON.stringify(Hyprland.workspaces.values.filter(w => !w.name.startsWith("special:")).map(w => ({
                id: w.id, name: w.name, monitor: w.monitor?.name ?? "", focused: w.focused, active: w.active, urgent: w.urgent
            })));
        }
        // workspace: an id or name from `list`.
        function focus(workspace: string): string {
            const found = Reply.pick(Hyprland.workspaces.values.filter(w => !w.name.startsWith("special:")), workspace, w => w.id, w => w.name);
            if (found.error)
                return Reply.fail(found.error);
            found.item.activate();
            return Reply.ok();
        }
    }

    IpcHandler {
        target: "session"

        // JSON {"dryRun", "last", "canRebootToFirmware"}; `last` is the last action asked for, "" for none.
        function state(): string {
            return JSON.stringify({ dryRun: Session.dryRun, last: Session.last, canRebootToFirmware: Session.canRebootToFirmware });
        }
        // For testing the power menu: until `seconds` pass, actions are only
        // noted in `state`. 0 ends it.
        function dryRun(seconds: int): string {
            Session.pretend(seconds);
            return Reply.ok({ dryRun: Session.dryRun });
        }
        // action: "lock" | "suspend" | "reboot" | "poweroff" | "rebootToFirmware"
        function run(action: string): string {
            if (!Session.actions.includes(action))
                return Reply.fail(`expected ${Session.actions.join(" | ")}`);
            if (action === "rebootToFirmware" && !Session.canRebootToFirmware)
                return Reply.fail("not supported by this firmware");
            Session[action]();
            return Reply.ok({ dryRun: Session.dryRun });
        }
    }

    IpcHandler {
        target: "dictation"

        // JSON {"state": "absent" | "idle" | "listening" | "processing", "menuReady"}
        function state(): string {
            return JSON.stringify({ state: Vocalinux.state, menuReady: Vocalinux.menuReady });
        }
        // action: "toggle" | "start" | "stop"
        function control(action: string): string {
            if (!["toggle", "start", "stop"].includes(action))
                return Reply.fail("expected toggle | start | stop");
            if (!Vocalinux.running)
                return Reply.fail("vocalinux isn't running");
            Vocalinux[action]();
            return Reply.ok();
        }
        // An entry of its right-click menu, by the start of its text.
        function menu(entry: string): string {
            const found = entry === "" ? null : Vocalinux.menuEntry(entry);
            if (!found)
                return Reply.fail(`no menu entry "${entry}"`);
            if (!found.enabled)
                return Reply.fail(`"${entry}" is disabled`);
            Vocalinux.trigger(entry);
            return Reply.ok();
        }
    }

    IpcHandler {
        target: "resources"

        // JSON {"cpu", "memory", "swap"} as 0..1 and "temperature" in °C (0 when unknown).
        function state(): string {
            return JSON.stringify({
                cpu: Resources.cpuUsage, memory: Resources.memoryUsedPercentage,
                swap: Resources.swapUsedPercentage, temperature: Resources.cpuTemp
            });
        }
    }
}
