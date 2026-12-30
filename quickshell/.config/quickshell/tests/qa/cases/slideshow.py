from qalib.case import ShellCase

MODES = ["floating", "pseudo", "tiled"]
INTERVALS = [2, 3, 5, 8, 10, 15, 20, 30, 45, 60, 90, 120, 180, 300, 600]


class Slideshow(ShellCase):
    def wait_feeds(self):
        self.eventually(lambda: len(self.ipc("slideshow", "state")["feeds"]) == 2, "the feeds")

    def wait_sessions(self):
        self.wait_feeds()
        self.eventually(lambda: len(self.ipc("slideshow", "state")["sessions"]) == 2, "the sessions")

    def select_feed(self, name):
        self.wait_feeds()
        self.ipc("slideshow", "select", name)
        self.eventually(lambda: self.info("slideshow")["feed"] == name, f"feed {name}")

    def open_slideshow(self, feed=None):
        self.open("slideshow")
        if feed:
            self.select_feed(feed)

    def ensure_cover_shown(self):
        reply = self.ipc("slideshow", "toggleCover", "alpha")
        if reply.get("hidden"):
            self.ipc("slideshow", "toggleCover", "alpha")

    def test_opens_in_feeds_area_on_selected_feed(self):
        self.open_slideshow("alpha")
        self.wait_sessions()
        self.key("Up")
        self.assertEqual(self.info("slideshow")["area"], "cards")
        self.ipc("panels", "close", "slideshow")
        self.eventually(lambda: not self.is_open("slideshow"), "the picker to close")
        self.open("slideshow")
        info = self.info("slideshow")
        self.assertEqual(info["area"], "feeds")
        self.assertEqual(info["feed"], "alpha")

    def test_right_and_left_switch_feeds(self):
        self.open_slideshow("alpha")
        self.key("Right")
        self.assertEqual(self.info("slideshow")["feed"], "beta")
        self.key("Left")
        self.assertEqual(self.info("slideshow")["feed"], "alpha")

    def test_m_cycles_mode(self):
        self.open_slideshow("alpha")
        before = self.info("slideshow")["mode"]
        self.key("m")
        self.assertEqual(self.info("slideshow")["mode"], MODES[(MODES.index(before) + 1) % len(MODES)])

    def test_bracket_keys_step_interval(self):
        self.open_slideshow("alpha")
        if self.info("slideshow")["interval"] == INTERVALS[-1]:
            self.click("slideshow", "Shorter interval")
        before = self.info("slideshow")["interval"]
        self.key("]")
        self.assertEqual(self.info("slideshow")["interval"], next(step for step in INTERVALS if step > before))
        self.key("[")
        self.assertEqual(self.info("slideshow")["interval"], before)

    def test_c_toggles_crop(self):
        self.open_slideshow("alpha")
        before = self.info("slideshow")["crop"]
        self.key("c")
        self.assertEqual(self.info("slideshow")["crop"], not before)
        self.key("c")
        self.assertEqual(self.info("slideshow")["crop"], before)

    def test_shorter_interval_button(self):
        self.open_slideshow("alpha")
        if self.info("slideshow")["interval"] == INTERVALS[0]:
            self.click("slideshow", "Longer interval")
        before = self.info("slideshow")["interval"]
        self.click("slideshow", "Shorter interval")
        self.assertEqual(self.info("slideshow")["interval"], max(step for step in INTERVALS if step < before))

    def test_mode_chip_picks_tiled(self):
        self.open_slideshow("alpha")
        self.click("slideshow", "floating")
        self.assertEqual(self.info("slideshow")["mode"], "floating")
        self.click("slideshow", "tiled")
        self.assertEqual(self.info("slideshow")["mode"], "tiled")

    def test_hover_feed_reveals_cover_toggle(self):
        self.open_slideshow("alpha")
        self.ensure_cover_shown()
        self.eventually(lambda: "alpha" in self.labels("slideshow"), "the alpha card")
        self.ui("hover", "slideshow", "alpha")
        self.eventually(lambda: "Hide cover (v)" in self.labels("slideshow"), "the hide cover button")
        self.click("slideshow", "Hide cover (v)")
        self.ui("hover", "slideshow", "alpha")
        self.eventually(lambda: "Show cover (v)" in self.labels("slideshow"), "the show cover button")
        reply = self.ipc("slideshow", "toggleCover", "alpha")
        self.assertFalse(reply.get("hidden"), reply)

    def test_hover_session_next_control(self):
        self.open_slideshow()
        self.wait_sessions()
        self.eventually(lambda: "Session s1" in self.labels("slideshow"), "the s1 card")
        self.ui("hover", "slideshow", "Session s1")
        self.eventually(lambda: "Next" in self.labels("slideshow"), "the session controls")
        self.calls()
        self.click("slideshow", "Next")
        lines = self.called("slideshow [next] [s1]")
        self.assertTrue(any("slideshow [next] [s1]" in line for line in lines), lines)

    def test_up_enters_cards_on_last_session(self):
        self.open_slideshow()
        self.wait_sessions()
        self.key("Up")
        info = self.info("slideshow")
        self.assertEqual(info["area"], "cards")
        self.assertEqual(info["session"], "s2")

    def test_p_pauses_selected_session(self):
        self.open_slideshow()
        self.wait_sessions()
        self.key("Up")
        self.calls()
        self.key("p")
        lines = self.called("slideshow [pause] [s2]")
        self.assertTrue(any("slideshow [pause] [s2]" in line for line in lines), lines)

    def test_tab_returns_to_feeds_from_cards(self):
        self.open_slideshow()
        self.wait_sessions()
        self.key("Up")
        self.assertEqual(self.info("slideshow")["area"], "cards")
        self.key("Tab")
        self.assertEqual(self.info("slideshow")["area"], "feeds")

    def test_open_button_starts_feed_and_closes(self):
        self.open_slideshow("beta")
        self.calls()
        self.click("slideshow", "Open")
        lines = self.called("slideshow [start] [beta]")
        self.assertTrue(any("slideshow [start] [beta]" in line for line in lines), lines)
        self.eventually(lambda: not self.is_open("slideshow"), "the picker to close")
