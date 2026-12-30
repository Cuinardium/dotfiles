import json

from qalib import capture
from qalib.case import ShellCase


class QuickSettings(ShellCase):
    def audio(self):
        return self.ipc("audio", "state")

    def output(self):
        return self.audio()["output"]

    def program(self, name="QA Music"):
        return next(program for program in self.audio()["programs"] if program["name"] == name)

    def current_output(self):
        return next(device["name"] for device in self.output()["devices"] if device["current"])

    def reset_audio(self):
        self.ipc("audio", "setOutput", "QA Speakers")
        self.ipc("audio", "setInput", "QA Microphone")
        self.ipc("audio", "setVolume", 0.4)
        self.ipc("audio", "mute", "off")
        self.ipc("audio", "muteInput", "off")
        self.ipc("audio", "setProgramVolume", "QA Music", 1)
        self.ipc("audio", "muteProgram", "QA Music", "off")

    def output_expanded(self):
        return self.elements("quick", label="Output devices")[0]["expanded"]

    def ensure_output_expanded(self, expanded):
        if self.output_expanded() != expanded:
            self.click("quick", "Output devices")
        if expanded:
            self.eventually(lambda: self.output_expanded() and self.elements("quick", label="QA Headphones")
                            and self.elements("quick", label="QA Headphones")[0]["height"] >= 29, "the output list to expand")
        else:
            self.eventually(lambda: not self.output_expanded() and "QA Headphones" not in self.labels("quick"), "the output list to collapse")

    def test_pill_toggles_panel(self):
        self.click(self.bar, "Quick settings")
        self.eventually(lambda: self.is_open("quick"), "quick settings to open")
        self.settled("quick")
        self.assertEqual(self.info("quick")["page"], "main")
        self.click(self.bar, "Quick settings")
        self.eventually(lambda: not self.is_open("quick"), "quick settings to close")

    def test_unavailable_page_is_not_opened(self):
        self.ipc("quickSettings", "open", "bluetooth")
        self.eventually(lambda: self.is_open("quick"), "quick settings to open")
        self.settled("quick")
        self.assertEqual(self.info("quick")["page"], "main")

    def test_escape_closes_menu_then_panel(self):
        self.open("quick")
        self.click("quick", "Fake Tray", "right")
        self.eventually(lambda: self.info("quick")["menuOpen"], "the tray menu")
        self.key("Escape", "quick")
        self.eventually(lambda: not self.info("quick")["menuOpen"] and self.is_open("quick"), "the menu to close")
        self.key("Escape", "quick")
        self.eventually(lambda: not self.is_open("quick"), "quick settings to close")

    def test_panel_reopens_while_closing(self):
        self.open("quick")
        self.ipc("panels", "close", "quick")
        self.ipc("panels", "open", "quick")
        self.settled("quick")
        self.assertTrue(self.is_open("quick"))
        self.assertTrue(self.visible("quick"))

    def test_menu_reopens_while_closing_with_its_flyout(self):
        self.open("quick")
        self.click("quick", "Fake Tray", "right")
        self.eventually(lambda: self.visible("menu:quick"), "the tray menu")
        self.key("Escape", "quick")
        self.click("quick", "Fake Tray", "right")
        self.eventually(lambda: self.info("quick")["menuOpen"] and self.visible("menu:quick"), "the tray menu to reopen")
        self.ui("hover", "menu:quick", "More")
        self.eventually(lambda: self.visible("menu:quick/flyout"), "the submenu flyout")
        self.key("Escape", "quick")
        self.eventually(lambda: not self.info("quick")["menuOpen"] and not self.visible("menu:quick"), "the reopened menu to close")
        self.assertTrue(self.is_open("quick"))

    def test_radio_tiles_are_disabled(self):
        wifi = self.ipc("wifi", "state")
        bluetooth = self.ipc("bluetooth", "state")
        self.assertFalse(wifi["available"])
        self.assertFalse(bluetooth["available"])
        self.open("quick")
        title = wifi["status"]
        for label in (f"{title} settings", f"Toggle {title}", "Bluetooth settings", "Toggle Bluetooth"):
            with self.subTest(label):
                found = self.elements("quick", label=label)
                self.assertEqual(len(found), 1, label)
                self.assertFalse(found[0]["enabled"], label)
        for label in (f"{title} settings", "Bluetooth settings"):
            with self.subTest(click=label):
                self.assertFalse(self.ipc("ui", "click", "quick", label, "left")["ok"])
        self.assertEqual(self.info("quick")["page"], "main")

    def record_quick(self, name, *words):
        return capture.record(self.qa, "quick", [list(words)], name=name)

    def test_expanding_lists_do_not_cut_off_their_rows(self):
        self.addCleanup(self.reset_audio)
        self.ipc("audio", "setOutput", "QA Speakers")
        self.eventually(lambda: self.current_output() == "QA Speakers", "QA Speakers as output")
        self.open("quick")
        self.ensure_output_expanded(False)
        steps = (
            ("output-expand", "Output devices", self.output_expanded),
            ("output-collapse", "Output devices", lambda: not self.output_expanded()),
            ("tray-expand", "Background apps", None),
            ("tray-collapse", "Background apps", None),
        )
        for name, label, check in steps:
            with self.subTest(name):
                report = self.record_quick(f"test-quick-{name}", "ui", "click", "quick", label, "left")
                # The devices are uncovered as their list opens; the rest must stay whole.
                cut = [p for p in report["problems"] if p["kind"] == "cut off" and "AudioDeviceRow" not in p["item"]]
                self.assertEqual(cut, [], f"{label} {name}: {cut}")
                if check:
                    self.eventually(check, f"{label} {name}")

    def test_card_top_is_never_clipped_while_sliding(self):
        for name, *words in (("open", "panels", "open", "quick"), ("close", "panels", "close", "quick")):
            with self.subTest(name):
                report = self.record_quick(f"test-quick-slide-{name}", *words)
                self.assertEqual([p for p in report["problems"] if p["kind"] == "cut off"], [])
                trace = json.loads((self.qa.dir / "trace.json").read_text())
                card = next(i for i, item in enumerate(trace["items"])
                            if item["path"] == "QQuickRectangle" and item["text"] == "")
                parts = [change[6] for _, changes, _ in trace["frames"]
                         for change in changes if change[0] == card and len(change) > 1]
                self.assertTrue(any(p > 0 for p in parts))
                clipped = [p for p in parts if 0 < p < 1]
                self.assertEqual(clipped, [], f"the card was clipped during {name}")

    def test_output_row_expands_and_collapses(self):
        self.addCleanup(self.reset_audio)
        self.ipc("audio", "setOutput", "QA Speakers")
        self.eventually(lambda: self.current_output() == "QA Speakers", "QA Speakers as output")
        self.open("quick")
        self.ensure_output_expanded(False)
        self.click("quick", "Output devices")
        self.eventually(lambda: self.output_expanded() and "QA Headphones" in self.labels("quick"), "the output list to expand")
        self.assertIn("QA Speakers", self.labels("quick"))
        self.click("quick", "Output devices")
        self.eventually(lambda: not self.output_expanded() and "QA Headphones" not in self.labels("quick"), "the output list to collapse")

    def test_selecting_output_device_switches_and_collapses(self):
        self.addCleanup(self.reset_audio)
        self.ipc("audio", "setOutput", "QA Speakers")
        self.eventually(lambda: self.current_output() == "QA Speakers", "QA Speakers as output")
        self.open("quick")
        self.ensure_output_expanded(True)
        self.click("quick", "QA Headphones")
        self.eventually(lambda: self.current_output() == "QA Headphones", "QA Headphones as output")
        self.eventually(lambda: not self.output_expanded() and "QA Headphones" not in self.labels("quick"), "the output list to collapse")

    def test_output_mute_button_flips_label_and_state(self):
        self.addCleanup(self.reset_audio)
        self.ipc("audio", "mute", "off")
        self.eventually(lambda: not self.output()["muted"], "output unmuted")
        self.open("quick")
        self.click("quick", "Mute Output")
        self.eventually(lambda: self.output()["muted"], "output muted")
        self.assertIn("Unmute Output", self.labels("quick"))
        self.click("quick", "Unmute Output")
        self.eventually(lambda: not self.output()["muted"], "output unmuted")
        self.assertIn("Mute Output", self.labels("quick"))

    def test_input_mute_button_flips_label_and_state(self):
        self.addCleanup(self.reset_audio)
        self.ipc("audio", "muteInput", "off")
        self.eventually(lambda: not self.audio()["input"]["muted"], "input unmuted")
        self.open("quick")
        self.click("quick", "Mute Input")
        self.eventually(lambda: self.audio()["input"]["muted"], "input muted")
        self.assertIn("Unmute Input", self.labels("quick"))
        self.click("quick", "Unmute Input")
        self.eventually(lambda: not self.audio()["input"]["muted"], "input unmuted")
        self.assertIn("Mute Input", self.labels("quick"))

    def test_input_row_disabled_with_one_device(self):
        self.assertEqual([device["name"] for device in self.audio()["input"]["devices"]], ["QA Microphone"])
        self.open("quick")
        found = self.elements("quick", label="Input devices")
        self.assertEqual(len(found), 1)
        self.assertFalse(found[0]["enabled"])

    def test_app_volume_slider_sets_volume(self):
        self.addCleanup(self.reset_audio)
        self.ipc("audio", "setProgramVolume", "QA Music", 1)
        self.eventually(lambda: abs(self.program()["volume"] - 1) < 0.005, "app volume 1")
        self.open("quick")
        self.ui("slide", "quick", "QA Music volume", 0.25)
        self.eventually(lambda: abs(self.program()["volume"] - 0.25) < 0.011, "app volume 0.25")

    def test_app_volume_slider_wheel_steps(self):
        self.addCleanup(self.reset_audio)
        self.ipc("audio", "setProgramVolume", "QA Music", 0.5)
        self.eventually(lambda: abs(self.program()["volume"] - 0.5) < 0.005, "app volume 0.5")
        self.open("quick")
        self.ui("wheel", "quick", "QA Music volume", 1, False)
        self.eventually(lambda: abs(self.program()["volume"] - 0.52) < 0.011, "app volume 0.52")
        self.ui("wheel", "quick", "QA Music volume", -2, False)
        self.eventually(lambda: abs(self.program()["volume"] - 0.48) < 0.011, "app volume 0.48")

    def test_app_mute_button_flips_label_and_state(self):
        self.addCleanup(self.reset_audio)
        self.ipc("audio", "muteProgram", "QA Music", "off")
        self.eventually(lambda: not self.program()["muted"], "app unmuted")
        self.open("quick")
        self.click("quick", "Mute QA Music")
        self.eventually(lambda: self.program()["muted"], "app muted")
        self.assertIn("Unmute QA Music", self.labels("quick"))
        self.click("quick", "Unmute QA Music")
        self.eventually(lambda: not self.program()["muted"], "app unmuted")
        self.assertIn("Mute QA Music", self.labels("quick"))

    def test_audio_ipc_state_lists_devices_and_program(self):
        state = self.audio()
        self.assertEqual([device["name"] for device in state["output"]["devices"]], ["QA Speakers", "QA Headphones"])
        self.assertEqual([device["name"] for device in state["input"]["devices"]], ["QA Microphone"])
        self.assertEqual([program["name"] for program in state["programs"]], ["QA Music"])

    def test_audio_ipc_sets_volume_and_mute(self):
        self.addCleanup(self.reset_audio)
        self.assertTrue(self.ipc("audio", "setVolume", 0.25)["ok"])
        self.eventually(lambda: abs(self.output()["volume"] - 0.25) < 0.011, "volume 0.25")
        self.assertTrue(self.ipc("audio", "mute", "on")["ok"])
        self.eventually(lambda: self.output()["muted"], "output muted")
        self.assertTrue(self.ipc("audio", "mute", "toggle")["ok"])
        self.eventually(lambda: not self.output()["muted"], "output unmuted")
        self.assertTrue(self.ipc("audio", "mute", "off")["ok"])
        self.eventually(lambda: not self.output()["muted"], "output unmuted")

    def test_audio_ipc_mutes_input(self):
        self.addCleanup(self.reset_audio)
        self.assertTrue(self.ipc("audio", "muteInput", "on")["ok"])
        self.eventually(lambda: self.audio()["input"]["muted"], "input muted")
        self.assertTrue(self.ipc("audio", "muteInput", "toggle")["ok"])
        self.eventually(lambda: not self.audio()["input"]["muted"], "input unmuted")

    def test_audio_ipc_switches_devices(self):
        self.addCleanup(self.reset_audio)
        self.assertTrue(self.ipc("audio", "setOutput", "QA Headphones")["ok"])
        self.eventually(lambda: self.current_output() == "QA Headphones", "QA Headphones as output")
        self.assertTrue(self.ipc("audio", "setOutput", "QA Speakers")["ok"])
        self.eventually(lambda: self.current_output() == "QA Speakers", "QA Speakers as output")
        self.assertTrue(self.ipc("audio", "setInput", "QA Microphone")["ok"])
        self.eventually(lambda: next(d["name"] for d in self.audio()["input"]["devices"] if d["current"]) == "QA Microphone", "QA Microphone as input")

    def test_audio_ipc_controls_program(self):
        self.addCleanup(self.reset_audio)
        self.assertTrue(self.ipc("audio", "setProgramVolume", "QA Music", 0.3)["ok"])
        self.eventually(lambda: abs(self.program()["volume"] - 0.3) < 0.011, "app volume 0.3")
        self.assertTrue(self.ipc("audio", "muteProgram", "QA Music", "on")["ok"])
        self.eventually(lambda: self.program()["muted"], "app muted")
        self.assertTrue(self.ipc("audio", "muteProgram", "QA Music", "toggle")["ok"])
        self.eventually(lambda: not self.program()["muted"], "app unmuted")
