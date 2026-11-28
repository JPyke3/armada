#!/usr/bin/python3
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import time

import gi

gi.require_version("Atspi", "2.0")
from gi.repository import Atspi


PROOF = Path("/tmp/armada-proof")
TOOLS = "/usr/bin/armada-tools"
DISPLAY = ":91"
SIZE = "1280x720"


def wait_for(description, condition):
    deadline = time.monotonic() + 15
    while time.monotonic() < deadline:
        if value := condition():
            return value
        time.sleep(0.1)
    raise RuntimeError(f"Timed out waiting for {description}")


def walk(node):
    yield node
    for index in range(node.get_child_count()):
        child = node.get_child_at_index(index)
        if child is not None:
            yield from walk(child)


def find(node, role, name):
    return next((item for item in walk(node)
                 if item.get_role() == role and item.get_name() == name), None)


def activate(button):
    print(f"Activate button: {button.get_name()}")
    action = button.get_action_iface()
    assert action is not None and action.do_action(0), "AT-SPI button activation failed"


def screenshot(filename):
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-f", "x11grab",
                    "-video_size", SIZE, "-i", DISPLAY, "-frames:v", "1", str(PROOF / filename)],
                   check=True, timeout=10)


def doctor():
    assert os.uname().machine == "aarch64", "Expected native AArch64 execution"
    assert os.geteuid() != 0, "Armada Tools must run as the desktop user"
    for program in ("Xvfb", "ffmpeg"):
        assert shutil.which(program), f"Verification image needs {program}"
    print(f"Doctor: aarch64, uid={os.geteuid()}, home={Path.home()}")
    print(f"$ {TOOLS} steam status")
    output = subprocess.check_output([TOOLS, "steam", "status"], text=True, timeout=10)
    print(output, end="")
    version = re.search(r"^  Client Version: ([1-9][0-9]*)$", output, re.MULTILINE)
    assert version, "Verification image needs the pre-staged ARM64 Steam client"
    return version[1]


def steam_files(home):
    steam = home / ".local/share/Steam"
    manifests = sorted((steam / "package").glob("steam_client_*linuxarm64.manifest"))
    assert manifests, "No ARM64 client manifest to check"
    fixtures = [steam / directory / "armada-verify.txt"
                for directory in ("steamapps", "userdata", "config/htmlcache")]
    for path in fixtures:
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("x") as stream:
            stream.write(f"Disposable Steam fixture in {path.parent.relative_to(steam)}\n")
    return manifests + fixtures


def snapshot(home, files, filename):
    state = {str(path.relative_to(home)): hashlib.sha256(path.read_bytes()).hexdigest() for path in files}
    for relative in (".local/state/armada/steam-repair.log", ".local/share/.armada-steam-repair"):
        state[relative] = os.path.lexists(home / relative)
    (PROOF / filename).write_text(json.dumps(state, indent=2) + "\n")
    return state


def drive(version):
    home = Path.home()
    files = steam_files(home)
    before = snapshot(home, files, "before.json")
    assert not any(value is True for value in before.values()), "Steam repair state already exists"
    assert Atspi.init() == 0, "Could not connect to the accessibility bus"
    Atspi.set_timeout(2000, 5000)
    desktop = Atspi.get_desktop(0)
    print(f"$ {TOOLS}")
    with subprocess.Popen([TOOLS]) as app:
        try:
            window = wait_for("Armada Tools window", lambda: find(desktop, Atspi.Role.FRAME, "Armada Tools"))
            wait_for(f"Steam client version {version}", lambda: find(window, Atspi.Role.LABEL, version))
            repair = wait_for("Repair button", lambda: find(window, Atspi.Role.PUSH_BUTTON, "Repair"))
            screenshot("01-tools.png")
            activate(repair)

            def confirmation():
                return find(window, Atspi.Role.ALERT, "Repair Steam?")

            alert = wait_for("Repair Steam? confirmation", confirmation)
            cancel = wait_for("Cancel in Repair Steam?", lambda: find(alert, Atspi.Role.PUSH_BUTTON, "Cancel"))
            print('Observed alert: Repair Steam?')
            screenshot("02-repair-confirmation.png")
            activate(cancel)
            wait_for("confirmation to close", lambda: confirmation() is None)
            assert find(window, Atspi.Role.LABEL, version) is not None, "Steam client version disappeared"
            screenshot("03-repair-cancelled.png")
            after = snapshot(home, files, "after.json")
            assert before == after, f"Steam state changed after Cancel:\nbefore={before}\nafter={after}"
            print("PASS: Cancel returned to Armada Tools. Steam file hashes match and no repair started.")
        finally:
            app.terminate()
            app.wait(timeout=5)


if __name__ == "__main__":
    PROOF.mkdir(mode=0o700)
    version = doctor()
    os.environ.update(GDK_BACKEND="x11", GSK_RENDERER="cairo", GTK_A11Y="atspi")
    with subprocess.Popen(["Xvfb", DISPLAY, "-screen", "0", SIZE + "x24", "-nolisten", "tcp"]) as display:
        try:
            wait_for("private X display", Path("/tmp/.X11-unix/X91").is_socket)
            drive(version)
        finally:
            display.terminate()
            display.wait(timeout=5)
