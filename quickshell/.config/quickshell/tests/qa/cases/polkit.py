from qalib import capture
from qalib.case import ShellCase


class PolkitDialog(ShellCase):
    """The real dialog and service, over a fake polkit (FakePolkitAgent)."""

    def setUp(self):
        super().setUp()
        self.addCleanup(self.ipc, "polkit", "cancel")

    def ask(self):
        self.ipc("fakePolkit", "request")
        self.settled("polkit")

    def test_right_password_closes_it(self):
        self.ask()
        self.assertTrue(self.elements("polkit", kind="input")[0]["focused"])
        self.ipc("fakePolkit", "answer", "right")
        self.eventually(lambda: not self.visible("polkit"), "the dialog to close")

    def test_wrong_password_asks_again(self):
        self.ask()
        self.ipc("fakePolkit", "answer", "wrong")
        self.eventually(lambda: "That didn't work" in str(self.ipc("polkit", "state")) or self.elements("polkit", kind="input")[0]["focused"], "the dialog to ask again")
        self.assertTrue(self.visible("polkit"))

    def test_cancel(self):
        self.ask()
        self.ipc("polkit", "cancel")
        self.eventually(lambda: not self.visible("polkit"), "the dialog to close")

    def test_it_replaces_an_open_panel(self):
        self.open("quick")
        self.ask()
        self.assertFalse(self.is_open("quick"))

    def test_the_exit_is_seen_whole(self):
        self.ask()
        report = capture.record(self.qa, "polkit", [["polkit", "cancel"]], "test-polkit-close")
        self.assertEqual(report["problems"], [])
        self.assertGreater(report["duration"], 200)
