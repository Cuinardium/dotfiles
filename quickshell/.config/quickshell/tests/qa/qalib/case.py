"""What the tests in cases/ are made of."""
import json
import subprocess
import unittest

from .instance import QaError, wait


class ShellCase(unittest.TestCase):
    """One instance serves the whole run: every test starts with nothing open,
    no notifications and no calls pending, but the shell remembers the rest
    (last tab, last agent kind, a volume). Set up what a test depends on."""

    qa = None
    bar = "bar:QA"

    def setUp(self):
        self.ipc("panels", "closeAll")
        self.ipc("notifications", "clear")
        self.ipc("session", "dryRun", 0)
        self.eventually(lambda: not any(w["visible"] for w in self.ipc("ui", "windows") if w["name"] != self.bar), "every window to close")
        self.calls()

    # --- Acting ---

    def ipc(self, *words):
        """The reply of `qs ipc call`: parsed if it is JSON, else a string."""
        reply = self.qa.run("qs", "ipc", "call", *(str(w).lower() if isinstance(w, bool) else w for w in words)).stdout.strip()
        try:
            return json.loads(reply)
        except ValueError:
            return reply

    def ui(self, function, *args):
        """An action of the `ui` target, which has to work."""
        reply = self.ipc("ui", function, *args)
        self.assertTrue(isinstance(reply, dict) and reply.get("ok"), f"ui {function} {args}: {reply}")
        return reply

    def click(self, window, element, button="left"):
        return self.ui("click", window, element, button)

    def key(self, combo, window=""):
        return self.ui("key", window, combo)

    def type(self, text, window=""):
        return self.ui("type", window, text)

    def open(self, panel):
        """Opens a panel and waits for it to stop moving."""
        self.ipc("panels", "open", panel)
        self.settled(panel)

    def notify(self, summary, app="QA", body="", actions=(), hints="{}"):
        """Sends a notification; `actions` are (id, text) pairs ("inline-reply" for a
        reply field). Returns its id once the shell lists it."""
        flat = json.dumps([word for pair in actions for word in pair]) if actions else "@as []"
        out = self.qa.run("gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
                          "--method", "org.freedesktop.Notifications.Notify", app, "0", "", summary, body, flat, hints, "0").stdout
        number = int(out.split()[1].strip(",)"))
        self.eventually(lambda: any(n["id"] == number for n in self.ipc("notifications", "list")), "the notification")
        return number

    # --- Reading ---

    def elements(self, window="", **match):
        """What `ui tree` lists, filtered: elements("run", kind="input")."""
        tree = self.ipc("ui", "tree", window)
        return [e for e in tree.get("elements", []) if all(e.get(k) == v for k, v in match.items())]

    def labels(self, window="", **match):
        return [e["label"] for e in self.elements(window, **match)]

    def info(self, window=""):
        return self.ipc("ui", "tree", window).get("info")

    def is_open(self, panel):
        return self.ipc("panels", "state")[panel]

    def visible(self, window):
        return any(w["name"] == window and w["visible"] for w in self.ipc("ui", "windows"))

    def calls(self):
        """Fake commands run since last asked: ["wl-copy [--] [4]"]."""
        return self.qa.calls()

    # --- Waiting ---

    def eventually(self, check, what="", timeout=4):
        """Waits for `check()` to be true and returns it; the test fails if it never is."""
        try:
            return wait(check, timeout, what)
        except QaError as error:
            self.fail(str(error))

    def settled(self, window):
        self.eventually(lambda: any(w["name"] == window and w["settled"] for w in self.ipc("ui", "windows")), f"{window} to settle")

    def called(self, text, timeout=4):
        """Waits for a fake command whose line has `text`; returns every call seen."""
        seen = []

        def check():
            seen.extend(self.calls())
            return any(text in line for line in seen)

        try:
            wait(check, timeout)
        except QaError:
            self.fail(f"no call with {text!r}, only {seen}")
        return seen

    def bus_signals(self):
        """Starts listening to notification signals; call what it returns to read
        them so far (a reply sent, an action invoked)."""
        process = self.qa.spawn("signals", ["gdbus", "monitor", "--session", "--dest", "org.freedesktop.Notifications"])
        self.addCleanup(process.kill)
        log = self.qa.dir / "logs/signals.log"
        self.eventually(lambda: "is owned by" in log.read_text(), "the signal monitor")
        return log.read_text


def run(instance, names, folder):
    """Runs cases/<name>.py for each name, or all. Returns whether they passed."""
    ShellCase.qa = instance
    loader = unittest.TestLoader()
    files = [folder / f"{n.removesuffix('.py')}.py" for n in names] or sorted(folder.glob("*.py"))
    for file in files:
        if not file.exists():
            raise QaError(f"no cases/{file.name}")
    suite = unittest.TestSuite()
    for file in files:
        module = __import__(f"cases.{file.stem}", fromlist=["*"])
        suite.addTests(loader.loadTestsFromModule(module))
    return unittest.TextTestRunner(verbosity=2).run(suite).wasSuccessful()
