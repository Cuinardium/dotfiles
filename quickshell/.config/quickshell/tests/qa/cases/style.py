import json
import time

from qalib.case import ShellCase


class Style(ShellCase):
    """style.json is read live."""

    def setUp(self):
        super().setUp()
        self.file = self.qa.config / "style/style.json"
        before = self.file.read_text()
        self.addCleanup(time.sleep, 0.5)
        self.addCleanup(self.file.write_text, before)

    def set(self, **values):
        self.file.write_text(json.dumps(json.loads(self.file.read_text()) | values))
        time.sleep(0.5)

    def opening(self):
        """Seconds the notifications panel takes to stop moving."""
        self.ipc("panels", "close", "notifications")
        self.eventually(lambda: not self.visible("notifications"), "the panel to go", timeout=10)
        start = time.monotonic()
        self.ipc("panels", "open", "notifications")
        self.settled("notifications")
        return time.monotonic() - start

    def test_speed(self):
        self.set(speed=0.5)
        slow = self.opening()
        self.set(speed=5)
        fast = self.opening()
        self.assertGreater(slow, 0.8)
        self.assertLess(fast, 0.6)

    def test_reduced_motion_opens_and_closes_everything(self):
        self.set(motion="reduced")
        for panel in ("power", "run", "notifications", "quick", "wallpaper", "slideshow"):
            with self.subTest(panel):
                self.open(panel)
                self.ipc("panels", "close", panel)
                self.eventually(lambda: not self.visible(panel), "the panel to go")
        self.click(self.bar, "Agents", "right")
        self.eventually(lambda: self.visible("menu:agents"), "the agents menu")
        self.click(self.bar, "Agents", "right")
        self.eventually(lambda: not self.visible("menu:agents"), "the agents menu to close")
        self.open("quick")
        self.click("quick", "Fake Tray", "right")
        self.eventually(lambda: self.visible("menu:quick"), "the tray menu")
        self.key("Escape", "quick")
        self.eventually(lambda: not self.info("quick")["menuOpen"] and not self.visible("menu:quick"), "the tray menu to close")
        self.ipc("panels", "close", "quick")
        self.eventually(lambda: not self.visible("quick"), "quick settings to close")

    def test_nonsense_is_survived(self):
        self.set(speed=0, roundness=-3, motion="wild")
        self.file.write_text("{ not json")
        time.sleep(0.5)
        self.ipc("panels", "open", "quick")
        self.eventually(lambda: self.is_open("quick"), "quick settings to open")
