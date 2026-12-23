/**
 * Agent state reporter for the bar (OpenCode v2 plugin API).
 *
 * Maps the server event stream onto the shared `agent-signal` protocol
 * (Hyprland window tags, the bar's single source of truth):
 *   session.execution.started            -> working
 *   permission.asked / form.created      -> waiting (needs the user)
 *   permission.replied / form.replied    -> working (you answered)
 *   form.cancelled                       -> working
 *   session.execution.succeeded          -> done
 *   session.execution.interrupted        -> done (you stopped it: your turn)
 *   session.execution.failed             -> error
 *
 * Subagent (child) sessions are ignored: their end is not the end of the
 * turn. Plugins run in the shared `opencode serve` process, not in the TUI,
 * so there is no pid chain to the window: agent-signal finds it by the
 * session title, which the TUI puts in the window title ("OC | <title>").
 * Sessions with no TUI window go to OpenCode Desktop's, tracked by session id.
 * Desktop notifications stay with the opencode-notifier plugin
 * (--no-notify here), which also owns the BEL.
 */

import { spawn } from "node:child_process";

function signal(state, { id, title } = {}) {
	try {
		const args = [state, "--kind", "opencode", "--no-notify"];
		if (title) args.push("--session-title", title);
		if (id) args.push("--session-id", id);
		const child = spawn("agent-signal", args, {
			stdio: "ignore",
			detached: true,
		});
		child.on("error", () => {});
		child.unref();
	} catch {
		// Hyprland not around, or agent-signal missing — the bar just won't update.
	}
}

const STATES = {
	"session.execution.started": "working",
	"session.execution.succeeded": "done",
	"session.execution.interrupted": "done",
	"session.execution.failed": "error",
	"permission.asked": "waiting",
	"form.created": "waiting",
	"permission.replied": "working",
	"form.replied": "working",
	"form.cancelled": "working",
};

export default {
	id: "agent-signal",
	setup(ctx) {
		// Fetched on every event: the title is generated after the first
		// prompt, so it changes early in a session's life.
		async function sessionInfo(sessionID) {
			if (!sessionID) return {};
			try {
				return (await ctx.session.get({ sessionID })) ?? {};
			} catch {
				return {};
			}
		}

		// A permission/question raised by a subagent blocks the whole turn and
		// shows in its parent's window, so signal it there.
		async function rootSession(sessionID) {
			let info = await sessionInfo(sessionID);
			const seen = new Set();
			while (info?.parentID && !seen.has(info.parentID)) {
				seen.add(info.parentID);
				info = await sessionInfo(info.parentID);
			}
			return info;
		}

		const controller = new AbortController();
		void (async () => {
			const stream = ctx.event.subscribe({ types: Object.keys(STATES), signal: controller.signal });
			for await (const event of stream) {
				const state = STATES[event?.type];
				if (!state) continue;
				const data = event.data ?? event.properties ?? {};
				if (/^(permission|form)\./.test(event.type)) {
					signal(state, await rootSession(data.sessionID));
					continue;
				}
				const info = await sessionInfo(data.sessionID);
				if (info.parentID) continue;
				signal(state, info);
			}
		})().catch(() => {});

		return () => controller.abort();
	},
};
