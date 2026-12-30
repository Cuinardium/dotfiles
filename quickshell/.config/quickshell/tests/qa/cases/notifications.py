from qalib.case import ShellCase

REPLY = (("inline-reply", "Reply"),)


class Notifications(ShellCase):
    def card_x(self, window, label):
        return next(e["x"] for e in self.elements(window, kind="card", label=label))

    def resting_card_x(self, window, label):
        seen = []

        def check():
            seen.append(self.card_x(window, label))
            return len(seen) > 3 and len(set(seen[-4:])) == 1

        self.eventually(check, f"the card {label} to settle")
        return seen[-1]

    def test_hover_pauses_toast_timers(self):
        self.notify("one", app="AppA")
        self.eventually(lambda: "AppA: one" in self.labels("toasts", kind="card"), "the toast")
        self.ui("hover", "toasts", "AppA: one")
        self.eventually(lambda: self.info("toasts")["paused"], "the timers to pause")
        self.ui("unhover", "toasts")
        self.eventually(lambda: not self.info("toasts")["paused"], "the timers to resume")

    def test_link_opens_in_external_handler(self):
        self.notify("one", app="AppA", body='body <a href="https://example.com/x">link</a> here')
        self.eventually(lambda: "https://example.com/x" in self.labels("toasts", kind="link"), "the link")
        self.click("toasts", "https://example.com/x")
        self.called("xdg-open [https://example.com/x]")

    def test_short_toast_swipe_returns_in_place(self):
        self.notify("one", app="AppA")
        self.eventually(lambda: "AppA: one" in self.labels("toasts", kind="card"), "the toast")
        x = self.resting_card_x("toasts", "AppA: one")
        self.ui("drag", "toasts", "AppA: one", 60, 0)
        self.eventually(lambda: self.card_x("toasts", "AppA: one") == x, "the toast to snap back")

    def test_short_panel_swipe_returns_in_place(self):
        self.notify("one", app="AppA")
        self.open("notifications")
        self.eventually(lambda: "AppA: one" in self.labels("notifications", kind="card"), "the card")
        x = self.resting_card_x("notifications", "AppA: one")
        self.ui("drag", "notifications", "AppA: one", -60, 0)
        self.eventually(lambda: self.card_x("notifications", "AppA: one") == x, "the card to snap back")

    def test_short_stacked_swipe_returns_in_place(self):
        for summary in ("s0", "s1", "s2"):
            self.notify(summary, app="Stack")
        self.open("notifications")
        self.click("notifications", "Expand")
        self.eventually(lambda: "Stack: s1" in self.labels("notifications", kind="card"), "the expanded card")
        x = self.resting_card_x("notifications", "Stack: s1")
        self.ui("drag", "notifications", "Stack: s1", 60, 0)
        self.eventually(lambda: self.card_x("notifications", "Stack: s1") == x, "the card to snap back")

    def test_swipe_dismisses_toast(self):
        self.notify("one", app="AppA")
        self.eventually(lambda: "AppA: one" in self.labels("toasts", kind="card"), "the toast")
        self.ui("drag", "toasts", "AppA: one", 200, 0)
        self.eventually(lambda: self.ipc("notifications", "list") == [], "the notification to be dismissed")
        self.eventually(lambda: "AppA: one" not in self.labels("toasts", kind="card"), "the toast to leave")

    def test_swipe_closes_the_gap_in_the_panel(self):
        # Short enough to be seen leaving, and long enough to be gone by itself.
        for distance in (130, 290):
            with self.subTest(distance):
                for app in ("AppA", "AppB"):
                    self.notify("one", app=app)
                self.open("notifications")
                y = self.elements("notifications", label="AppB: one")[0]["y"]
                self.ui("drag", "notifications", "AppB: one", distance, 0)
                self.eventually(lambda: [e["y"] for e in self.elements("notifications", label="AppA: one")] == [y], "the gap to close")
                self.assertEqual(self.labels("notifications", kind="card"), ["AppA: one"])
                self.ipc("panels", "closeAll")
                self.ipc("notifications", "clear")

    def test_close_button_dismisses_toast(self):
        self.notify("two", app="AppA")
        self.eventually(lambda: "AppA: two" in self.labels("toasts", kind="card"), "the toast")
        self.click("toasts", "Dismiss two")
        self.eventually(lambda: self.ipc("notifications", "list") == [], "the notification to be dismissed")
        self.eventually(lambda: "AppA: two" not in self.labels("toasts", kind="card"), "the toast to leave")

    def test_action_pill_invokes_action(self):
        signals = self.bus_signals()
        self.notify("act", app="AppB", body="body", actions=(("ok", "Okay"),))
        self.eventually(lambda: "AppB: act" in self.labels("toasts", kind="card"), "the toast")
        self.click("toasts", "Okay")
        self.eventually(lambda: "ActionInvoked" in signals() and "'ok'" in signals(), "the action signal")

    def test_inline_reply_sends_on_return(self):
        signals = self.bus_signals()
        self.notify("rep", app="AppB", body="body", actions=REPLY)
        self.eventually(lambda: "Reply" in self.labels("toasts", kind="button"), "the Reply pill")
        self.click("toasts", "Reply")
        self.eventually(lambda: any(e["focused"] for e in self.elements("toasts", kind="input")),
                        "the reply field to take the keyboard")
        self.assertTrue(self.info("toasts")["replying"])
        self.type("hola", "toasts")
        self.eventually(lambda: any(e["text"] == "hola" for e in self.elements("toasts", kind="input")),
                        "the typed text")
        self.key("Return", "toasts")
        self.eventually(lambda: "NotificationReplied" in signals() and "'hola'" in signals(), "the reply signal")
        self.eventually(lambda: not self.visible("toasts") or not (self.info("toasts") or {}).get("replying"),
                        "the reply field to close")

    def test_ipc_list_shows_notification(self):
        notice_id = self.notify("hello", app="AppB", body="world", actions=(("ok", "Okay"),) + REPLY)
        listed = self.ipc("notifications", "list")
        self.assertEqual(len(listed), 1)
        entry = listed[0]
        self.assertEqual(entry["id"], notice_id)
        self.assertEqual(entry["app"], "AppB")
        self.assertEqual(entry["summary"], "hello")
        self.assertEqual(entry["body"], "world")
        self.assertTrue(entry["toast"])
        self.assertTrue(entry["history"])
        self.assertTrue(entry["canReply"])
        self.assertEqual([(a["id"], a["text"]) for a in entry["actions"]], [("ok", "Okay")])

    def test_ipc_invoke_runs_action(self):
        signals = self.bus_signals()
        notice_id = self.notify("act", app="AppB", actions=(("zz", "Zed"),))
        self.assertTrue(self.ipc("notifications", "invoke", notice_id, "zz")["ok"])
        self.eventually(lambda: "ActionInvoked" in signals() and "'zz'" in signals(), "the action signal")

    def test_ipc_invoke_rejects_unknown_action(self):
        notice_id = self.notify("act", app="AppB", actions=(("zz", "Zed"),))
        self.assertFalse(self.ipc("notifications", "invoke", notice_id, "nope")["ok"])
        self.assertIn(notice_id, [n["id"] for n in self.ipc("notifications", "list")])

    def test_ipc_reply_sends_reply(self):
        signals = self.bus_signals()
        notice_id = self.notify("rep", app="AppB", actions=REPLY)
        self.assertTrue(self.ipc("notifications", "reply", notice_id, "chau")["ok"])
        self.eventually(lambda: "NotificationReplied" in signals() and "'chau'" in signals(), "the reply signal")

    def test_ipc_dismiss_removes_notification(self):
        notice_id = self.notify("one", app="AppA")
        self.assertTrue(self.ipc("notifications", "dismiss", notice_id)["ok"])
        self.eventually(lambda: self.ipc("notifications", "list") == [], "the notification to be dismissed")
        self.eventually(lambda: not self.visible("toasts"), "the toast window to close")

    def test_panel_keys_select_groups(self):
        for summary in ("s0", "s1", "s2"):
            self.notify(summary, app="Stack")
        self.notify("last", app="Other")
        self.open("notifications")
        self.key("Up", "notifications")
        self.eventually(lambda: (self.info("notifications")["current"] or "").startswith("other:"),
                        "Other to be selected")
        self.assertTrue(self.info("notifications")["keyboardActive"])
        self.key("Down", "notifications")
        self.eventually(lambda: (self.info("notifications")["current"] or "").startswith("stack:"),
                        "Stack to be selected")

    def test_space_expands_selected_stack(self):
        for summary in ("s0", "s1", "s2"):
            self.notify(summary, app="Stack")
        self.open("notifications")
        self.eventually(lambda: "Stack: s0" not in self.labels("notifications", kind="card"),
                        "the collapsed stack")
        self.key("Up", "notifications")
        self.eventually(lambda: self.info("notifications")["keyboardActive"], "the highlight")
        self.key("Space", "notifications")
        self.eventually(lambda: all(f"Stack: {s}" in self.labels("notifications", kind="card")
                                    for s in ("s0", "s1", "s2")), "the stack to expand")
        self.key("Space", "notifications")
        self.eventually(lambda: "Stack: s0" not in self.labels("notifications", kind="card"),
                        "the stack to collapse")

    def test_more_link_expands_stack(self):
        for summary in ("s0", "s1", "s2"):
            self.notify(summary, app="Stack")
        self.open("notifications")
        self.eventually(lambda: "+2 more" in self.labels("notifications"), "+2 more")
        self.click("notifications", "+2 more")
        self.eventually(lambda: "Stack: s0" in self.labels("notifications", kind="card"), "the stack to expand")

    def test_expand_and_collapse_buttons_toggle_stack(self):
        for summary in ("s0", "s1", "s2"):
            self.notify(summary, app="Stack")
        self.open("notifications")
        self.eventually(lambda: "Expand" in self.labels("notifications"), "the Expand button")
        self.click("notifications", "Expand")
        self.eventually(lambda: "Stack: s0" in self.labels("notifications", kind="card"), "the stack to expand")
        self.click("notifications", "Collapse")
        self.eventually(lambda: "Stack: s0" not in self.labels("notifications", kind="card"),
                        "the stack to collapse")

    def test_delete_dismisses_newest_of_selected_group(self):
        for summary in ("s0", "s1", "s2"):
            self.notify(summary, app="Stack")
        self.notify("last", app="Other")
        self.open("notifications")
        self.key("Up", "notifications")
        self.eventually(lambda: (self.info("notifications")["current"] or "").startswith("other:"),
                        "Other to be selected")
        self.key("Down", "notifications")
        self.eventually(lambda: (self.info("notifications")["current"] or "").startswith("stack:"),
                        "Stack to be selected")
        self.key("Delete", "notifications")
        self.eventually(lambda: "s2" not in [n["summary"] for n in self.ipc("notifications", "list")],
                        "the newest Stack notification to be dismissed")
        self.assertEqual(self.ipc("notifications", "count"), 3)
        self.assertIn("Stack: s1", self.labels("notifications", kind="card"))
        self.assertNotIn("Stack: s2", self.labels("notifications", kind="card"))

    def test_clear_all_dismisses_everything(self):
        for summary in ("s0", "s1", "s2"):
            self.notify(summary, app="Stack")
        self.notify("last", app="Other")
        self.open("notifications")
        self.click("notifications", "Clear all")
        self.eventually(lambda: self.ipc("notifications", "count") == 0, "all notifications to clear")
        self.assertEqual(self.ipc("notifications", "list"), [])
        self.eventually(lambda: self.elements("notifications", kind="card") == [], "the panel to empty")

    def test_closing_one_of_two_replies_keeps_replying(self):
        self.notify("n1", app="AppB", actions=REPLY)
        self.notify("n2", app="AppB", actions=REPLY)
        self.eventually(lambda: len(self.elements("toasts", kind="button", label="Reply")) == 2,
                        "the two Reply pills")
        first = self.elements("toasts", kind="button", label="Reply")[0]["id"]
        self.click("toasts", first)
        self.eventually(lambda: len(self.elements("toasts", kind="input")) == 1, "the first reply field")
        second = next(e["id"] for e in self.elements("toasts", kind="button", label="Reply") if e["id"] != first)
        self.click("toasts", second)
        self.eventually(lambda: len(self.elements("toasts", kind="input")) == 2, "the second reply field")
        self.key("Escape", "toasts")
        self.eventually(lambda: len(self.elements("toasts", kind="input")) == 1, "one reply field to close")
        self.assertTrue(self.info("toasts")["replying"])

    def test_opening_a_panel_closes_open_reply(self):
        self.notify("n1", app="AppB", actions=REPLY)
        self.eventually(lambda: "Reply" in self.labels("toasts", kind="button"), "the Reply pill")
        self.click("toasts", "Reply")
        self.eventually(lambda: self.info("toasts")["replying"], "the reply field")
        self.open("run")
        self.eventually(lambda: self.elements("toasts", kind="input") == [] and not self.info("toasts")["replying"],
                        "the reply to close")

    def test_closed_reply_can_be_reopened_and_typed(self):
        self.notify("n1", app="AppB", actions=REPLY)
        self.eventually(lambda: "Reply" in self.labels("toasts", kind="button"), "the Reply pill")
        self.click("toasts", "Reply")
        self.eventually(lambda: self.info("toasts")["replying"], "the reply field")
        self.open("run")
        self.eventually(lambda: not self.info("toasts")["replying"], "the reply to close")
        self.ipc("panels", "closeAll")
        self.eventually(lambda: not any(w["name"] == "run" and w["visible"] for w in self.ipc("ui", "windows")),
                        "the panel to close")
        self.click("toasts", "Reply")
        self.eventually(lambda: self.info("toasts")["replying"], "the reply to reopen")
        self.type("x", "toasts")
        self.eventually(lambda: any(e["text"] == "x" for e in self.elements("toasts", kind="input")),
                        "the typed text")

    def test_clearing_notifications_drops_open_reply(self):
        self.notify("n1", app="AppB", actions=REPLY)
        self.eventually(lambda: "Reply" in self.labels("toasts", kind="button"), "the Reply pill")
        self.click("toasts", "Reply")
        self.eventually(lambda: self.info("toasts")["replying"], "the reply field")
        self.ipc("notifications", "clear")
        self.eventually(lambda: self.ipc("notifications", "list") == [], "the notification to clear")
        self.eventually(lambda: not (self.ipc("ui", "tree", "toasts").get("info") or {}).get("replying"),
                        "replying to clear")
