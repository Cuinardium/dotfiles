import json

from qalib.case import ShellCase


class Launcher(ShellCase):
    def open_launcher(self, mode="apps"):
        self.ipc("launcher", "open", mode)
        self.settled("run")

    def state(self):
        return self.ipc("launcher", "state")

    def agents_cache(self):
        try:
            return json.loads((self.qa.home / ".cache/launcher-agents.json").read_text())
        except (OSError, ValueError):
            return {}

    def seed_agents_cache(self, history, last_kind="pi"):
        (self.qa.home / ".cache/launcher-agents.json").write_text(json.dumps({"lastKind": last_kind, "history": history}))
        self.qa.restart_shell()

    def test_opens_in_apps_mode(self):
        self.open_launcher()
        state = self.state()
        self.assertTrue(state["open"])
        self.assertEqual(state["mode"], "apps")

    def test_calculator_copies_result_on_enter(self):
        self.open_launcher()
        self.type("2+2")
        self.eventually(lambda: self.state()["results"][:1] == ["4"], "the calc result")
        self.key("Return")
        self.called("wl-copy [--] [4]")
        self.eventually(lambda: not self.is_open("run"), "the launcher to close")

    def test_prefix_switches_to_calc(self):
        self.open_launcher()
        self.type("=2+2")
        self.eventually(lambda: self.state()["mode"] == "calc", "calc mode")
        state = self.state()
        self.assertEqual(state["query"], "2+2")
        self.assertEqual(state["results"][:1], ["4"])

    def test_mode_tabs_switch_modes(self):
        self.open_launcher()
        self.type("zz")
        self.click("run", "Clipboard")
        self.eventually(lambda: self.state()["mode"] == "clipboard" and self.state()["query"] == "", "clipboard mode")
        for label, mode in (("Calc", "calc"), ("Agents", "agents"), ("Apps", "apps")):
            with self.subTest(label):
                self.click("run", label)
                self.eventually(lambda mode=mode: self.state()["mode"] == mode, mode)

    def test_ctrl_tab_cycles_modes(self):
        self.open_launcher()
        for combo, mode in (("ctrl+Tab", "agents"), ("ctrl+Tab", "clipboard"), ("ctrl+Tab", "calc"), ("ctrl+shift+Tab", "clipboard")):
            with self.subTest(f"{combo} -> {mode}"):
                self.key(combo)
                self.eventually(lambda mode=mode: self.state()["mode"] == mode, mode)

    def test_clipboard_lists_entries(self):
        self.open_launcher("clipboard")
        self.eventually(lambda: self.state()["results"] == ["third clip", "second clip", "first clip"], "the clipboard entries")

    def test_clipboard_moves_selection_with_keys_and_hover(self):
        self.open_launcher("clipboard")
        self.eventually(lambda: self.state()["results"], "the clipboard entries")
        self.key("Down")
        self.eventually(lambda: self.state()["selected"] == 1, "row 1 selected")
        self.key("ctrl+j")
        self.eventually(lambda: self.state()["selected"] == 2, "row 2 selected")
        self.key("Up")
        self.eventually(lambda: self.state()["selected"] == 1, "row 1 selected")
        self.ui("hover", "run", "first clip")
        self.eventually(lambda: self.state()["selected"] == 2, "the hovered row selected")
        self.ui("unhover", "run")

    def test_click_clipboard_entry_copies_and_closes(self):
        self.open_launcher("clipboard")
        self.eventually(lambda: self.state()["results"], "the clipboard entries")
        self.click("run", "second clip")
        seen = []

        def copied():
            seen.extend(self.calls())
            return any("cliphist [decode] [2]" in line for line in seen) and any(line.startswith("wl-copy") for line in seen)

        self.eventually(copied, "the clipboard copy")
        self.eventually(lambda: not self.is_open("run"), "the launcher to close")

    def test_prefix_switches_to_agents(self):
        self.open_launcher()
        self.type(">")
        self.eventually(lambda: self.state()["mode"] == "agents" and self.state()["step"] == "dir", "the project step")

    def test_agent_alias_picks_kind_and_filters(self):
        self.open_launcher("agents")
        self.type("c web")
        self.eventually(lambda: self.state()["kind"] == "claude" and self.state()["results"][:1] == ["website"], "the claude alias")

    def test_enter_on_project_opens_prompt(self):
        self.open_launcher("agents")
        self.eventually(lambda: self.state()["results"], "the agent projects")
        self.type("web")
        self.eventually(lambda: self.state()["results"] == ["website"], "the website project")
        self.key("Return")
        self.eventually(lambda: self.state()["step"] == "prompt", "the message prompt")
        self.assertEqual(self.state()["project"], str(self.qa.home / "projects/website"))

    def test_prompt_kind_chip_and_multiline_message_launch(self):
        self.open_launcher("agents")
        self.eventually(lambda: self.state()["results"], "the agent projects")
        self.type("web")
        self.eventually(lambda: self.state()["results"] == ["website"], "the website project")
        self.key("Return")
        self.eventually(lambda: self.state()["step"] == "prompt", "the message prompt")
        self.type("hola ñ")
        self.key("shift+Return")
        self.type("dos")
        self.click("run", "OpenCode")
        self.eventually(lambda: self.state()["kind"] == "opencode", "the opencode chip")
        self.assertEqual(self.state()["query"], "hola ñ\ndos")
        self.click("run", "Launch")
        project = self.qa.home / "projects/website"
        self.called(rf"agent-launch [opencode] [{project}] [--] [--prompt] [hola ñ\ndos]")
        self.eventually(lambda: not self.is_open("run"), "the launcher to close")

    def test_clear_button_empties_query(self):
        self.open_launcher()
        self.type("zz")
        self.eventually(lambda: self.state()["query"] == "zz", "the typed query")
        self.eventually(lambda: "Clear" in self.labels("run"), "the Clear button")
        self.click("run", "Clear")
        self.eventually(lambda: self.state()["query"] == "", "the empty query")

    def test_escape_closes_launcher(self):
        self.open_launcher()
        self.key("Escape")
        self.eventually(lambda: not self.is_open("run"), "the launcher to close")

    def test_launcher_ipc_refuses_when_closed(self):
        self.assertFalse(self.is_open("run"))
        for args in (("query", "x"), ("activate", 0), ("pickKind", "pi"), ("back",)):
            with self.subTest(args):
                reply = self.ipc("launcher", *args)
                self.assertFalse(reply["ok"], args)

    def test_pick_kind_over_ipc(self):
        self.open_launcher("agents")
        self.assertTrue(self.ipc("launcher", "pickKind", "claude")["ok"])
        self.eventually(lambda: self.state()["kind"] == "claude", "claude kind")
        self.assertTrue(self.ipc("launcher", "pickKind", "pi")["ok"])
        self.eventually(lambda: self.state()["kind"] == "pi", "pi kind")

    def test_back_over_ipc_returns_to_projects(self):
        self.open_launcher("agents")
        self.eventually(lambda: self.state()["results"], "the agent projects")
        self.assertTrue(self.ipc("launcher", "activate", 0)["ok"])
        self.eventually(lambda: self.state()["step"] == "prompt", "the message prompt")
        self.assertTrue(self.ipc("launcher", "back")["ok"])
        self.eventually(lambda: self.state()["step"] == "dir", "the project step")

    def test_bar_agents_button_toggles_menu(self):
        self.click(self.bar, "Agents", "right")
        self.eventually(lambda: self.visible("menu:agents"), "the agents menu")
        self.click(self.bar, "Agents", "right")
        self.eventually(lambda: not self.visible("menu:agents"), "the agents menu to close")

    def test_agents_menu_ipc_toggles(self):
        self.ipc("agents", "menu")
        self.eventually(lambda: self.visible("menu:agents"), "the agents menu")
        self.ipc("agents", "menu")
        self.eventually(lambda: not self.visible("menu:agents"), "the agents menu to close")

    def test_search_field_accepts_click_and_drag(self):
        self.open_launcher()
        self.type("firefox chro")
        field = self.elements("run", kind="input")[0]
        self.click("run", field["id"])
        self.assertTrue(self.elements("run", kind="input")[0]["focused"])
        self.ui("drag", "run", field["id"], 60, 0)
        self.assertEqual(self.state()["query"], "firefox chro")
        self.assertEqual(self.elements("run", kind="input")[0]["text"], "firefox chro")

    def test_long_message_scrolls(self):
        self.open_launcher("agents")
        self.eventually(lambda: self.state()["results"], "the agent projects")
        self.type("web")
        self.eventually(lambda: self.state()["results"] == ["website"], "the website project")
        self.key("Return")
        self.eventually(lambda: self.state()["step"] == "prompt", "the message prompt")
        message = "\n".join(f"line {k}" for k in range(14))
        self.type(message)
        self.eventually(lambda: self.state()["query"] == message, "the long message")
        field = self.elements("run", kind="input")[0]
        self.click("run", field["id"])
        self.assertTrue(self.elements("run", kind="input")[0]["focused"])
        scroll = self.elements("run", kind="scroll")[0]
        self.assertGreater(scroll["contentHeight"], scroll["height"])
        before = scroll["contentY"]
        self.ui("wheel", "run", scroll["id"], 3 if before > 0 else -3, False)
        self.eventually(lambda: self.elements("run", kind="scroll")[0]["contentY"] != before, "the message to scroll")

    def test_ipc_agents_launch_tracks_history(self):
        self.seed_agents_cache({"/old/project": {"launches": 7, "lastLaunch": 1}}, last_kind="pi")
        self.ipc("agents", "launch", "claude", "/tmp/new", "")
        lines = self.called("agent-launch [claude] [/tmp/new]")
        self.assertIn("agent-launch [claude] [/tmp/new]", lines)

        def recorded():
            data = self.agents_cache()
            return data if "/tmp/new" in data.get("history", {}) else None

        data = self.eventually(recorded, "the launch to be recorded")
        self.assertIn("/old/project", data["history"])
        self.assertEqual(data["history"]["/tmp/new"]["launches"], 1)
        self.assertEqual(data["lastKind"], "claude")

    def test_ipc_agents_launch_ignores_unknown_kind(self):
        self.ipc("agents", "launch", "nope", "/tmp/bad", "")
        self.ipc("agents", "launch", "pi", "/tmp/ok", "")

        def recorded():
            data = self.agents_cache()
            return data if "/tmp/ok" in data.get("history", {}) else None

        lines = self.called("agent-launch [pi] [/tmp/ok]")
        data = self.eventually(recorded, "the valid launch to be recorded")
        self.assertNotIn("/tmp/bad", data["history"])
        self.assertFalse(any("/tmp/bad" in line for line in lines), lines)

    def test_menu_agent_launch_tracks_history(self):
        self.seed_agents_cache({"/old/project": {"launches": 7, "lastLaunch": 1}}, last_kind="claude")
        self.click(self.bar, "Agents", "right")
        self.eventually(lambda: self.visible("menu:agents"), "the agents menu")
        self.click("menu:agents", "New pi in")
        lines = self.called("agent-launch [pi]")
        launches = [line for line in lines if line.startswith("agent-launch")]
        self.assertEqual(launches, [f"agent-launch [pi] [{self.qa.home}]"])

        def recorded():
            data = self.agents_cache()
            return data if str(self.qa.home) in data.get("history", {}) else None

        data = self.eventually(recorded, "the menu launch to be recorded")
        self.assertEqual(data["history"]["/old/project"]["launches"], 7)
        self.assertEqual(data["history"][str(self.qa.home)]["launches"], 1)
        self.assertEqual(data["lastKind"], "pi")
