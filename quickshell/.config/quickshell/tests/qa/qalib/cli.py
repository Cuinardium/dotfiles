import argparse
import json
import os
import signal
import subprocess
import sys

from . import capture
from . import instance as inst
from .instance import Instance, QaError


def chosen(args):
    """The running instance to use: the one named, else the only one."""
    found = [i for i in inst.alive() if not args.name or i.name == args.name]
    if len(found) != 1:
        raise QaError("no instance running (`qa up`)" if not found else "several running, pick one with --name: " + ", ".join(i.name for i in found))
    found[0].touch()
    return found[0]


def target(args):
    return capture.Live() if args.live else chosen(args)


def up(args):
    i = Instance.create(slow=args.slow, size=args.size, ttl=args.ttl * 60)
    print(i.name)
    print(f"gone after {args.ttl} min unused, or with `qa down {i.name}`; files in {i.dir}", file=sys.stderr)


def down(args):
    found = [i for i in inst.alive() if args.all or not args.name or i.name == args.name]
    if len(found) > 1 and not args.all:
        # Someone else may be using theirs.
        raise QaError("several running, name one or say --all: " + ", ".join(i.name for i in found))
    for i in found:
        i.destroy()
        print("removed", i.name)


def after_dashes(args):
    if not args.words:
        raise QaError("say what to run after --")


def ipc(args):
    after_dashes(args)
    i = chosen(args)
    sys.exit(subprocess.run(["qs", "ipc", "call", *args.words], env=i.env).returncode)


def run(args):
    after_dashes(args)
    i = Instance.create(slow=args.slow, size=args.size)
    try:
        code = subprocess.run(args.words, env={**i.env, "QA_NAME": i.name}).returncode
    finally:
        i.destroy()
    sys.exit(code)


def test(args):
    from . import case
    i = chosen(args) if args.here else Instance.create()
    try:
        passed = case.run(i, args.cases, inst.QA / "cases")
        errors = [l for l in i.shell_log() if "ReferenceError" in l or "TypeError" in l]
        for line in errors:
            print("shell:", line, file=sys.stderr)
    finally:
        if not args.here:
            i.destroy()
    sys.exit(0 if passed and not errors else 1)


def shot(args):
    print(capture.shot(target(args), args.window, args.element, args.out or "shot"))


def record(args):
    after_dashes(args)
    actions = [[]]
    for word in args.words:
        if word == ",":
            actions.append([])
        else:
            actions[-1].append(word)
    report = capture.record(target(args), args.window, actions, args.out or "record")
    if "moves" in report:
        print(f"moved for {report['duration']} ms, {len(report['moves'])} things")
    for p in report["problems"]:
        print(f"  {p['kind']} at {p['ms']} ms: {p['item']} {p['detail']}")
    if not report["problems"]:
        print("  nothing odd in the motion; look at the sheet for the rest")
    print(report.get("sheet", "nothing changed on screen"))


def diff(args):
    path, pixels = capture.diff(args.a, args.b, args.out or "diff")
    print(pixels, "pixels differ")
    print(path)


def size(text):
    width, height = text.split("x")
    return int(width), int(height)


def main():
    if sys.argv[1:2] == ["_watch"]:
        Instance(sys.argv[2]).watch(int(sys.argv[3]), int(sys.argv[4]))
        return
    parser = argparse.ArgumentParser(prog="qa", description="Tests and captures the shell in a throwaway copy of the desktop.")
    commands = parser.add_subparsers(required=True, metavar="command")

    def command(name, action, text, making=False, using=False):
        p = commands.add_parser(name, help=text, description=text)
        p.set_defaults(action=action)
        if making:
            p.add_argument("--slow", type=float, default=1, metavar="N", help="animations take N times longer")
            p.add_argument("--size", type=size, default=(1920, 1080), metavar="WxH", help="of the screen (1920x1080)")
        if using:
            p.add_argument("--name", default=os.environ.get("QA_NAME", ""), help="which instance, if several run")
        return p

    live = "the real desktop instead, as the user sees it: ask them first"
    p = command("up", up, "Makes an instance and leaves it running.", making=True)
    p.add_argument("--ttl", type=int, default=30, metavar="MIN", help="removed after this long unused (30)")
    p = command("down", down, "Removes the running instance, or the one named.")
    p.add_argument("name", nargs="?")
    p.add_argument("--all", action="store_true")
    p = command("ls", lambda a: [print(i.name, i.dir) for i in inst.alive()], "Lists the running instances.")
    p = command("ipc", ipc, "`qs ipc call` in the running instance: qa ipc -- panels open run", using=True)
    p = command("run", run, "Runs a command in a new instance, then removes it: qa run -- ./script", making=True)

    p = command("test", test, "Runs the tests in cases/ in a new instance.", using=True)
    p.add_argument("cases", nargs="*", help="file names in cases/, all by default")
    p.add_argument("--here", action="store_true", help="in the running instance, which keeps running")
    p = command("shot", shot, "Pictures the screen, a window or an element.", using=True)
    p.add_argument("window", nargs="?", default="")
    p.add_argument("element", nargs="?", default="")
    p.add_argument("--out", metavar="NAME", help="in out/, or a path")
    p.add_argument("--live", action="store_true", help=live)
    p = command("record", record, "Films a window while something happens to it: a contact sheet, and what moved oddly: qa record quick -- panels open quick , ui key quick Escape", using=True)
    p.add_argument("window")
    p.add_argument("--out", metavar="NAME", help="in out/, or a path")
    p.add_argument("--live", action="store_true", help=live + "; without the motion checks")
    p = command("diff", diff, "Paints what differs between two pictures.")
    p.add_argument("a")
    p.add_argument("b")
    p.add_argument("--out", metavar="NAME", help="in out/, or a path")

    # What goes after "--" isn't ours to read.
    line = sys.argv[1:]
    split = line.index("--") if "--" in line else len(line)
    args = parser.parse_args(line[:split])
    args.words = line[split + 1:]
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    try:
        args.action(args)
    except QaError as error:
        sys.exit(f"qa: {error}")
    except KeyboardInterrupt:
        sys.exit(130)
