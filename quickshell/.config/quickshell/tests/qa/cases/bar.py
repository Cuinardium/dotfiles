from qalib.case import ShellCase


class Bar(ShellCase):
    def output(self):
        return self.ipc("audio", "state")["output"]

    def reset_audio(self):
        self.ipc("audio", "setOutput", "QA Speakers")
        self.ipc("audio", "setInput", "QA Microphone")
        self.ipc("audio", "setVolume", 0.4)
        self.ipc("audio", "mute", "off")
        self.ipc("audio", "muteInput", "off")
        self.ipc("audio", "setProgramVolume", "QA Music", 1)
        self.ipc("audio", "muteProgram", "QA Music", "off")

    def current_title(self):
        titles = [player["title"] for player in self.ipc("media", "list")]
        shown = [label for label in self.labels(self.bar) if label in titles]
        self.assertEqual(len(shown), 1, shown)
        return shown[0]

    def player_for(self, title):
        return next(player["name"] for player in self.ipc("media", "list") if player["title"] == title)

    def close_agents_menu(self):
        if self.visible("menu:agents"):
            self.ipc("agents", "menu")

    def workspaces(self):
        return self.ipc("workspaces", "list")

    def focused_workspace(self):
        return next(w["name"] for w in self.workspaces() if w["focused"])

    def two_workspaces(self):
        self.qa.run("hyprctl", "eval", "hl.workspace_rule({ workspace = 2, persistent = true })")
        self.qa.run("hyprctl", "dispatch", "hl.dsp.focus({ workspace = 9 })")
        self.eventually(lambda: self.focused_workspace() == "9" and "2" in [w["name"] for w in self.workspaces()], "workspaces 2 and 9")
        self.addCleanup(self.qa.run, "hyprctl", "dispatch", "hl.dsp.focus({ workspace = 2 })")
        return "2"

    def test_media_lists_players(self):
        players = self.ipc("media", "list")
        self.assertEqual(sorted(player["name"] for player in players), ["One", "Two"])
        self.assertEqual(sorted(player["title"] for player in players), ["Song One", "Song Two"])

    def test_bar_play_pause_toggles_selected_player(self):
        name = self.player_for(self.current_title())
        self.click(self.bar, "Play/pause")
        self.assertEqual(self.called(f"{name} toggle"), [f"{name} toggle"])

    def test_bar_wheel_seeks_selected_player(self):
        name = self.player_for(self.current_title())
        self.ui("wheel", self.bar, "Play/pause", 1, False)
        self.assertEqual(self.called(f"{name} seek 5"), [f"{name} seek 5"])

    def test_bar_wheel_on_title_switches_player(self):
        titles = [player["title"] for player in self.ipc("media", "list")]
        current = self.current_title()
        other = next(title for title in titles if title != current)
        self.ui("wheel", self.bar, current, 1, False)
        self.eventually(lambda: [label for label in self.labels(self.bar) if label in titles] == [other], f"the title to show {other}")

    def test_media_ipc_controls_named_player(self):
        self.assertTrue(self.ipc("media", "toggle", "Two")["ok"])
        self.assertTrue(self.ipc("media", "seek", "Two", 5)["ok"])
        self.assertEqual(self.called("Two seek 5"), ["Two toggle", "Two seek 5"])

    def test_tray_lists_item(self):
        self.assertEqual(self.ipc("tray", "list"), [{"id": "faketray", "label": "Fake Tray", "hasMenu": True, "onlyMenu": False}])

    def test_tray_middle_click_triggers_secondary_action(self):
        self.open("quick")
        self.click("quick", "Fake Tray", "middle")
        self.assertEqual(self.called("tray secondary"), ["tray secondary"])

    def test_tray_wheel_scrolls_item(self):
        self.open("quick")
        self.ui("wheel", "quick", "Fake Tray", 1, False)
        seen = self.called("tray scroll")
        self.assertEqual(len(seen), 1)
        self.assertIn("tray scroll 120", seen[0])

    def test_tray_right_click_opens_menu(self):
        self.open("quick")
        self.click("quick", "Fake Tray", "right")
        self.eventually(lambda: self.visible("menu:quick"), "the tray menu")
        self.assertEqual(self.labels("menu:quick"), ["Open Thing", "More"])
        self.assertTrue(self.info("quick")["menuOpen"])

    def test_tray_hover_opens_flyout(self):
        self.open("quick")
        self.click("quick", "Fake Tray", "right")
        self.eventually(lambda: self.visible("menu:quick"), "the tray menu")
        self.ui("hover", "menu:quick", "More")
        self.eventually(lambda: self.visible("menu:quick/flyout"), "the submenu flyout")
        self.assertEqual(self.labels("menu:quick/flyout"), ["Deep"])

    def test_tray_flyout_entry_runs_and_closes_menu(self):
        self.open("quick")
        self.click("quick", "Fake Tray", "right")
        self.eventually(lambda: self.visible("menu:quick"), "the tray menu")
        self.ui("hover", "menu:quick", "More")
        self.eventually(lambda: self.visible("menu:quick/flyout"), "the submenu flyout")
        self.click("menu:quick/flyout", "Deep")
        self.assertEqual(self.called("tray menu 3"), ["tray menu 3"])
        self.eventually(lambda: not self.info("quick")["menuOpen"] and not self.visible("menu:quick"), "the menu to close")

    def test_tray_click_inside_dismisses_menu(self):
        self.open("quick")
        self.click("quick", "Fake Tray", "right")
        self.eventually(lambda: self.info("quick")["menuOpen"], "the tray menu")
        self.click("quick", "Dismiss menu")
        self.eventually(lambda: not self.info("quick")["menuOpen"] and not self.visible("menu:quick"), "the menu to close")
        self.assertTrue(self.is_open("quick"))

    def test_tray_background_apps_expands(self):
        self.open("quick")
        self.assertFalse(self.elements("quick", label="Background apps")[0]["expanded"])
        self.click("quick", "Background apps")
        self.eventually(lambda: self.elements("quick", label="Background apps")[0]["expanded"], "the tray grid to expand")
        self.click("quick", "Background apps")
        self.eventually(lambda: not self.elements("quick", label="Background apps")[0]["expanded"], "the tray grid to collapse")

    def test_tray_activate_closes_panel(self):
        self.open("quick")
        self.click("quick", "Fake Tray")
        self.assertEqual(self.called("tray activate"), ["tray activate"])
        self.eventually(lambda: not self.is_open("quick"), "quick settings to close")

    def test_agents_click_toggles_workspace(self):
        self.addCleanup(lambda: self.ipc("agents", "state")["workspaceOpen"] and self.ipc("agents", "toggle"))
        self.click(self.bar, "Agents")
        self.eventually(lambda: self.ipc("agents", "state")["workspaceOpen"], "the agents workspace to open")
        self.click(self.bar, "Agents")
        self.eventually(lambda: not self.ipc("agents", "state")["workspaceOpen"], "the agents workspace to close")

    def test_agents_right_click_toggles_menu(self):
        self.click(self.bar, "Agents", "right")
        self.eventually(lambda: self.visible("menu:agents"), "the agents menu")
        self.click(self.bar, "Agents", "right")
        self.eventually(lambda: not self.visible("menu:agents"), "the agents menu to close")

    def test_agents_menu_reopens_while_closing(self):
        self.click(self.bar, "Agents", "right")
        self.eventually(lambda: self.visible("menu:agents"), "the agents menu")
        self.click(self.bar, "Agents", "right")
        self.click(self.bar, "Agents", "right")
        self.eventually(lambda: self.visible("menu:agents"), "the agents menu to reopen")
        self.assertTrue(self.labels("menu:agents"))
        self.click(self.bar, "Agents", "right")
        self.eventually(lambda: not self.visible("menu:agents"), "the agents menu to close")

    def test_agents_menu_lists_new_agent_entries(self):
        dir_name = self.qa.home.name
        self.click(self.bar, "Agents", "right")
        self.addCleanup(self.close_agents_menu)
        self.eventually(lambda: self.visible("menu:agents"), "the agents menu")
        self.assertEqual(self.labels("menu:agents"), [
            "New agent in another project…",
            f"New Claude Code in {dir_name}",
            f"New OpenCode in {dir_name}",
            f"New pi in {dir_name}",
        ])

    def test_new_pi_row_launches_pi(self):
        self.click(self.bar, "Agents", "right")
        self.addCleanup(self.close_agents_menu)
        self.eventually(lambda: self.visible("menu:agents"), "the agents menu")
        self.click("menu:agents", f"New pi in {self.qa.home.name}")
        self.assertEqual(self.called("agent-launch [pi]"), [f"agent-launch [pi] [{self.qa.home}]"])
        self.eventually(lambda: not self.visible("menu:agents"), "the agents menu to close")

    def test_new_agent_in_another_project_opens_launcher(self):
        self.click(self.bar, "Agents", "right")
        self.addCleanup(self.close_agents_menu)
        self.eventually(lambda: self.visible("menu:agents"), "the agents menu")
        self.click("menu:agents", "New agent in another project…")
        self.eventually(lambda: self.ipc("launcher", "state")["mode"] == "agents" and self.is_open("run"), "the agent launcher")

    def test_workspaces_ipc_focus_switches(self):
        other = self.two_workspaces()
        self.assertTrue(self.ipc("workspaces", "focus", other)["ok"])
        self.eventually(lambda: self.focused_workspace() == other, f"workspace {other} to be focused")

    def test_workspace_pill_click_switches(self):
        other = self.two_workspaces()
        self.click(self.bar, f"Workspace {other}")
        self.eventually(lambda: self.focused_workspace() == other, f"workspace {other} to be focused")

    def test_bar_volume_wheel_steps_volume(self):
        self.addCleanup(self.reset_audio)
        self.ipc("audio", "setVolume", 0.4)
        self.eventually(lambda: abs(self.output()["volume"] - 0.4) < 0.005, "volume 0.4")
        self.ui("wheel", self.bar, "Volume", 1, False)
        self.eventually(lambda: abs(self.output()["volume"] - 0.42) < 0.011, "volume 0.42")
        self.ui("wheel", self.bar, "Volume", -3, False)
        self.eventually(lambda: abs(self.output()["volume"] - 0.36) < 0.011, "volume 0.36")

    def test_bar_volume_click_mutes_output(self):
        self.addCleanup(self.reset_audio)
        self.ipc("audio", "mute", "off")
        self.eventually(lambda: not self.output()["muted"], "output unmuted")
        self.click(self.bar, "Volume")
        self.eventually(lambda: self.output()["muted"], "output muted")
        self.click(self.bar, "Volume")
        self.eventually(lambda: not self.output()["muted"], "output unmuted")
