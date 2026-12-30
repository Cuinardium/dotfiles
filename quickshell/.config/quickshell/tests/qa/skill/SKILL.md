---
name: quickshell-qa
description: Test and look at the Quickshell desktop shell (bar, panels, menus, notifications) in a throwaway copy of the desktop. Screenshots, animation contact sheets and motion checks. Use after changing anything under quickshell/, when asked whether the shell looks or moves right, or to track down visual glitches, flicker or animation wonkiness.
---

# Quickshell QA

The tool is `quickshell/.config/quickshell/tests/qa/qa` in the dotfiles. Read the
`README.md` next to it first: commands, how to read a recording, limits.

After changing the shell:

1. `./qa test` for the files your change touches, all of them before finishing.
2. `./qa up`, then `shot` the states you changed: empty, full, long text, hover,
   disabled. **Open the pictures** and check clipping, alignment, spacing, contrast.
3. `record` every movement you touched, both ways (open and close, expand and
   collapse). Read the problems, then open the contact sheet anyway.
4. If something looks off, capture it from the version before your change as well:
   it may not be yours. Report those, don't fix them unasked.
5. `./qa down` your own instance.

Never use plain `qs ipc call` or `--live` without the user's say: both act on the
desktop they are using.
