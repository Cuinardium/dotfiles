from qalib.case import ShellCase


class Wallpaper(ShellCase):
    def click_tab(self, name):
        self.eventually(lambda: name in self.labels("wallpaper"), f"the {name} tab")
        self.click("wallpaper", name)

    def open_wallpaper(self, tab=None):
        self.open("wallpaper")
        if tab:
            self.click_tab(tab)

    def wait_palette(self):
        self.eventually(lambda: "Seed 1" in self.labels("wallpaper"), "the palette")

    def test_opens_on_first_image_of_folder(self):
        self.open_wallpaper("rotation")
        self.ipc("panels", "close", "wallpaper")
        self.eventually(lambda: not self.is_open("wallpaper"), "the picker to close")
        self.open("wallpaper")
        info = self.info("wallpaper")
        self.assertEqual(info["tab"], "dir:rotation")
        self.assertTrue(info["selected"].endswith("img00.png"), info)

    def test_keys_move_selection(self):
        self.open_wallpaper("rotation")
        before = self.info("wallpaper")["selected"]
        self.key("Right")
        right = self.info("wallpaper")["selected"]
        self.assertNotEqual(right, before)
        self.key("j")
        self.assertNotEqual(self.info("wallpaper")["selected"], right)

    def test_bracket_keys_step_seed(self):
        self.open_wallpaper("rotation")
        self.wait_palette()
        before = self.info("wallpaper")["seed"]
        self.key("]")
        self.assertEqual(self.info("wallpaper")["seed"], (before + 1) % 2)
        self.key("[")
        self.assertEqual(self.info("wallpaper")["seed"], before)

    def test_seed_chip_picks_candidate(self):
        self.open_wallpaper("rotation")
        self.wait_palette()
        self.click("wallpaper", "Seed 2")
        self.assertEqual(self.info("wallpaper")["seed"], 1)
        self.click("wallpaper", "Seed 1")
        self.assertEqual(self.info("wallpaper")["seed"], 0)

    def test_return_applies_with_seed(self):
        self.open_wallpaper("rotation")
        self.wait_palette()
        self.click("wallpaper", "Seed 2")
        self.calls()
        self.key("Return")
        lines = self.called("wallpaper [set]")
        self.assertTrue(any("img00.png" in line and "[--seed] [1]" in line for line in lines), lines)

    def test_apply_button_applies_selected(self):
        self.open_wallpaper("rotation")
        self.click("wallpaper", "Apply")
        lines = self.called("wallpaper [set]")
        self.assertTrue(any("img00.png" in line for line in lines), lines)

    def test_wheel_then_click_unloaded_cell(self):
        self.open_wallpaper("rotation")
        self.assertFalse(any(e["label"] == "img24.png" and e["onScreen"] for e in self.elements("wallpaper")))
        self.ui("wheel", "wallpaper", "WallpaperPanelContent:scroll#1", -20, False)
        self.eventually(lambda: any(e["label"] == "img24.png" and e["onScreen"] for e in self.elements("wallpaper")), "img24 in view")
        self.click("wallpaper", "img24.png")
        lines = self.called("wallpaper [set]")
        self.assertTrue(any("img24.png" in line for line in lines), lines)

    def test_random_key_in_folder(self):
        self.open_wallpaper("rotation")
        self.calls()
        self.key("r")
        lines = self.called("wallpaper [random]")
        self.assertTrue(any("[random] [rotation]" in line for line in lines), lines)

    def test_tab_switches_folder(self):
        self.open_wallpaper("rotation")
        self.key("Tab")
        self.assertEqual(self.info("wallpaper")["tab"], "dir:static")

    def test_clicking_feed_tab_selects_feed(self):
        self.open_wallpaper("rotation")
        self.click_tab("full")
        self.assertEqual(self.info("wallpaper")["tab"], "feed:full")

    def test_apply_to_monitor_ipc(self):
        path = str(self.qa.dir / "images/img03.png")
        reply = self.ipc("wallpaper", "applyTo", path, "QA", -1)
        self.assertTrue(reply.get("ok"), reply)
        lines = self.called("wallpaper [set]")
        self.assertTrue(any("img03.png" in line and "[--monitor] [QA]" in line for line in lines), lines)

    def test_apply_to_all_ipc(self):
        path = str(self.qa.dir / "images/img03.png")
        reply = self.ipc("wallpaper", "applyTo", path, "", -1)
        self.assertTrue(reply.get("ok"), reply)
        lines = self.called("wallpaper [set]")
        self.assertTrue(any("img03.png" in line and "[--all]" in line for line in lines), lines)

    def test_apply_to_unknown_target_fails(self):
        path = str(self.qa.dir / "images/img03.png")
        reply = self.ipc("wallpaper", "applyTo", path, "nope", -1)
        self.assertFalse(reply.get("ok"), reply)
        self.assertIn("error", reply)
        self.assertFalse(any("wallpaper [set]" in line for line in self.calls()))

    def test_library_lists_folders_and_feeds(self):
        self.eventually(lambda: len(self.ipc("wallpaper", "library")) == 4, "the library")
        names = [source["name"] for source in self.ipc("wallpaper", "library")]
        self.assertEqual(names, ["rotation", "static", "walls", "full"])

    def test_opening_fetches_nothing(self):
        self.ipc("wallpaper", "openFeed", "walls")
        self.settled("wallpaper")
        self.eventually(lambda: self.info("wallpaper")["tab"] == "feed:walls", "the walls tab")
        self.ipc("panels", "close", "wallpaper")
        self.eventually(lambda: not self.is_open("wallpaper"), "the picker to close")
        self.calls()
        self.open("wallpaper")
        self.assertEqual(self.info("wallpaper")["tab"], "feed:walls")
        self.assertEqual(self.ipc("wallpaper", "state")["fetching"], [])
        self.assertFalse(any("[fetch]" in line for line in self.calls()))

    def test_chords_are_ignored(self):
        self.open_wallpaper("rotation")
        self.wait_palette()
        self.calls()
        before = self.info("wallpaper")
        for combo in ("ctrl+r", "ctrl+f", "alt+t", "ctrl+Return"):
            self.key(combo)
        self.assertEqual(self.calls(), [])
        self.assertTrue(self.is_open("wallpaper"))
        self.assertEqual(self.info("wallpaper"), before)

    def test_feed_lands_on_newest_image(self):
        # From folders with more and with fewer images than it.
        for folder in ("rotation", "static"):
            with self.subTest(folder):
                self.open_wallpaper(folder)
                self.click_tab("full")
                self.eventually(lambda: self.info("wallpaper")["selected"].endswith("img29.png"), "the newest image")
                self.assertEqual(self.info("wallpaper")["tab"], "feed:full")

    def test_folder_lands_on_first_image(self):
        self.open_wallpaper("rotation")
        self.click_tab("static")
        info = self.info("wallpaper")
        self.assertEqual(info["tab"], "dir:static")
        self.assertTrue(info["selected"].endswith("img25.png"), info)

    def test_empty_feed_fetches_once(self):
        self.open_wallpaper("static")
        self.calls()
        self.click_tab("walls")
        seen = self.called("wallpaper [fetch] [walls]")
        self.eventually(lambda: "walls" not in self.ipc("wallpaper", "state")["fetching"], "the fetch to finish")
        seen += self.calls()
        fetches = [line for line in seen if "wallpaper [fetch] [walls]" in line]
        self.assertEqual(len(fetches), 1, seen)
        self.assertEqual(self.info("wallpaper")["tab"], "feed:walls")

    def test_shift_tab_selects_previous_tab(self):
        self.open_wallpaper("static")
        self.key("shift+Tab")
        self.assertEqual(self.info("wallpaper")["tab"], "dir:rotation")

    def test_plain_r_randomizes_after_shift_tab(self):
        self.open_wallpaper("static")
        self.key("shift+Tab")
        self.assertEqual(self.info("wallpaper")["tab"], "dir:rotation")
        self.calls()
        self.key("r")
        lines = self.called("wallpaper [random]")
        self.assertTrue(any("[random] [rotation]" in line for line in lines), lines)
