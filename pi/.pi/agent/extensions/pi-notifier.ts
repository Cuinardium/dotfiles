/**
 * Pi agent state reporter.
 *
 * Maps Pi's lifecycle onto the shared `agent-signal` protocol (Hyprland
 * window tags, the bar's single source of truth):
 *   turn_start     -> working (a new turn is running)
 *   ui_prompt_start -> waiting (needs the user: permission, question, input)
 *   agent_settled   -> done (idle after a run ends)
 *
 * agent-signal resolves the window itself (from $AGENT_WINDOW, set by the zsh
 * function, or $PI_INSTANCE_ID, set by agent-launch, else by walking up to the owning agent window),
 * beeps only when it isn't focused, and emits agent-state so Quickshell
 * refreshes. Outside an agent window it exits silently.
 */

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { execFileSync } from "node:child_process";

function signal(state: "working" | "waiting" | "done"): void {
	try {
		execFileSync("agent-signal", [state, "--kind", "pi"], { stdio: "ignore" });
	} catch {
		// Hyprland not around, or agent-signal missing — the bar just won't update.
	}
}

export default function (pi: ExtensionAPI) {
	pi.on("turn_start", () => {
		signal("working");
	});

	pi.on("ui_prompt_start", () => {
		signal("waiting");
	});

	pi.on("agent_settled", (_event, ctx) => {
		// agent_settled fires after a run ends, possibly followed by retries /
		// auto-compaction or queued follow-ups. Only report done once Pi is
		// truly idle and waiting for the user.
		if (!ctx.isIdle()) return;
		signal("done");
	});
}
