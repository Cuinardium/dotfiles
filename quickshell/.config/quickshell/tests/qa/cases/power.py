from qalib.case import ShellCase

ACTIONS = {"Lock": "lock", "Suspend": "suspend", "Reboot": "reboot", "Power off": "poweroff"}


class Power(ShellCase):
    def test_bar_button_toggles_it(self):
        self.click(self.bar, "Power menu")
        self.settled("power")
        self.click(self.bar, "Power menu")
        self.eventually(lambda: not self.is_open("power"), "the menu to close")

    def test_dry_run_runs_nothing(self):
        self.ipc("session", "dryRun", 60)
        for label, action in ACTIONS.items():
            with self.subTest(label):
                self.open("power")
                self.click("power", label)
                self.eventually(lambda: self.ipc("session", "state")["last"] == action, action)
                self.assertFalse(self.is_open("power"))
        self.assertEqual(self.calls(), [])

    def test_lock_runs_the_locker(self):
        self.open("power")
        self.click("power", "Lock")
        self.called("hyprlock")

    def test_escape_closes(self):
        self.open("power")
        self.key("Escape")
        self.eventually(lambda: not self.is_open("power"), "the menu to close")
