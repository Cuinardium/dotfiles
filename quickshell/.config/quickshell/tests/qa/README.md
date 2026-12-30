# QA for the shell

`qa` makes a throwaway desktop, tries the shell in it and removes it: a nested
Hyprland on a hidden workspace with its own home, D-Bus and audio, running a
copy of the config as it is on disk. The commands the shell launches are fakes
that only note what they were asked, so nothing reaches the real desktop.

```sh
./qa test                 # everything in cases/, in a new instance (~7 s to start)
./qa test launcher        # one file
python3 -m unittest test_motion
```

To look around, keep one running. It goes away after 30 minutes unused.

```sh
./qa up                                     # --slow 5 for animations 5 times longer
./qa ipc -- panels open quick               # any `qs ipc call`, see docs/ipc.md
./qa shot quick                             # a window; add an element's label for just that
./qa record quick -- ui click quick "Output devices" left
./qa diff out/before.png out/after.png
./qa down
```

**Never test with plain `qs ipc call`: that is the user's own desktop.** The
copy is made at `up`: after editing the shell, make a new one. Several can run
at once; pick yours with `--name` or `QA_NAME`, and only remove your own.

## Reading a recording

`record` films a window while the actions after `--` run (`,` between several)
until nothing moves. It leaves in `out/`:

- **`.png`, a contact sheet**: the frames side by side, with their times. Frames
  that look like the one before are left out, so a gap in the times is a pause.
- **`.json`**: every item that moved, from where to where and when, and the
  `problems` that are also printed.
- **`.mkv`**: the video, lossless.

| Problem | Means | Not a bug when |
|---------|-------|----------------|
| `jump` | something moved 24 px or more in one frame, from still | a list swaps its contents |
| `flicker` | opacity went one way and straight back | |
| `cut off` | whole before and after, but outside its container meanwhile | |
| `flash` | one frame unlike its neighbours | |
| `slow frame` | two or more frames were missed | the machine was busy: record again |

An empty list doesn't mean it looks right. **Look at the sheet**: broken glyphs,
text cut short, wrong colors, uneven spacing and things that appear without a
transition only show there. For consistency, compare the `.json` of similar
movements: panels should take as long and move alike, and closing should mirror
opening. A glitch of one frame is easier to see with `--slow 5`; check at normal
speed too, since slowing down can hide it.

`--live` captures the real desktop instead, for what depends on the real
screens. It records whatever is on them: ask the user every time.

## Limits

- It needs a running Hyprland session to nest in, so it doesn't work in CI.
- There is no Bluetooth or network in there: their tiles are off. Polkit is a
  fake that opens the real password dialog: `./qa ipc -- fakePolkit request`,
  then `fakePolkit answer right` (or anything else, to be refused).
- Theme, clock, wallpapers, apps and audio devices are fixtures, the same every
  time (`qalib/fixtures.py`, `colors.json`). CPU and memory gauges are real.

## Adding to it

- **A test**: a file in `cases/` with a `ShellCase` (see `qalib/case.py`).
- **A command the shell runs**: link it to `_log` in `fakes/bin`, or answer for
  it in `_data`. One that isn't there runs for real, if it is in `/usr/bin`.
- `overlay/` goes over the copy of the shell: the stopped clock, and `trace`,
  which records movement. The real shell has neither.
