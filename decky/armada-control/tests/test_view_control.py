import asyncio
import json
import os
import pwd
import stat
import subprocess
import tempfile
import threading
import unittest
from contextlib import asynccontextmanager
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from armada_control import view_control

SYSTEM = Path(__file__).resolve().parents[3] / "system_files"
with patch.dict(os.environ, ARMADA_GAME_TWEAKS_LIB=str(SYSTEM / "usr/lib/armada")):
    import main
    from armada_control import fan_curves, power


class SessionTests(unittest.TestCase):
    def test_only_an_active_unlocked_local_game_session_qualifies(self):
        properties = dict(User="1000", Active="yes", Remote="no", Type="wayland", Seat="seat0",
                          Desktop="gamescope-session-steam", LockedHint="no")
        for changes in ({}, {"User": "0"}, {"Active": "no"}, {"Remote": "yes"}, {"Type": "x11"},
                        {"Seat": "seat1"}, {"Desktop": "KDE"}, {"LockedHint": "yes"}, {"LockedHint": ""}):
            output = "\n".join(f"{k}={v}" for k, v in (properties | changes).items())
            with self.subTest(changes=changes), patch.object(subprocess, "check_output", side_effect=["c1", output]):
                self.assertEqual(view_control.active_game_session(1000), None if changes else "c1")
        with patch.object(subprocess, "check_output", side_effect=subprocess.TimeoutExpired("loginctl", 1)):
            self.assertIsNone(view_control.active_game_session(1000))

    def test_refuses_untrusted_account_or_runtime_directory(self):
        path = Path(self.enterContext(tempfile.TemporaryDirectory()))
        path.chmod(0o777)
        self.enterContext(patch.object(view_control, "SOCKET", path / "test.sock"))
        for euid, user, decky in ((1000, "armada", "armada"), (0, "armada", "other"),
                                  (0, "root", "root"), (0, "armada", "armada")):
            account = SimpleNamespace(pw_uid=0 if user == "root" else 1000)
            with (
                self.subTest(euid=euid, user=user, decky=decky),
                patch.object(os, "geteuid", return_value=euid),
                patch.dict(os.environ, ARMADA_SESSION_USER=user, DECKY_USER=decky),
                patch.object(pwd, "getpwnam", return_value=account),
                self.assertRaises(PermissionError),
            ):
                view_control.runtime_account()


class CompanionTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.directory = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.path = self.directory / "view-control.sock"
        self.focus = self.directory / "view-focus"
        self.plugin = main.Plugin()
        self.session = "gaming1"
        self.clock = 100_000
        self.boot = 100
        self.enterContext(patch.dict(os.environ, ARMADA_VIEW_CONTROL="1"))
        self.enterContext(patch.object(view_control, "SOCKET", self.path))
        self.enterContext(patch.object(view_control, "runtime_account", return_value=pwd.getpwuid(os.getuid())))
        self.enterContext(patch.object(view_control, "active_game_session", lambda _: self.session))
        self.enterContext(patch.object(view_control, "wall_millis", lambda: self.clock))
        self.enterContext(patch.object(view_control, "boot_time", lambda: self.boot))
        self.enterContext(patch.object(main, "set_companion_locked", side_effect=lambda locked: locked))
        self.enterContext(patch.object(main, "get_rgb", return_value=None))
        with patch.object(os, "chown") as chown:
            await self.plugin._main()
            chown.assert_called_once_with(self.path, 0, os.getgid())
        self.addAsyncCleanup(self.plugin._unload)
        self.clock += 100

    async def call(self, method, *args):
        reader, writer = await asyncio.open_unix_connection(self.path)
        try:
            writer.write(json.dumps({"method": method, "args": args}).encode() + b"\n")
            await writer.drain()
            return json.loads(await asyncio.wait_for(reader.readline(), timeout=2))
        finally:
            writer.close()
            await writer.wait_closed()

    async def unlock(self):
        await self.plugin.set_companion_locked(False)
        await self.plugin.report_view_lock(False, self.clock)

    async def test_disabled_plugin_leaves_runtime_files_alone_and_still_mirrors(self):
        await self.plugin._unload()
        self.focus.write_text("untouched")
        with patch.dict(os.environ, ARMADA_VIEW_CONTROL="0"):
            await self.plugin._main()
            await self.unlock()
            await self.plugin.report_view_focus(620)
            await self.plugin._unload()
        main.set_companion_locked.assert_called_once_with(False)
        self.assertFalse(self.path.exists())
        self.assertEqual(self.focus.read_text(), "untouched")

    async def test_another_listener_cannot_replace_the_active_socket_or_focus(self):
        await self.unlock()
        await self.plugin.report_view_focus(620)
        second = view_control.ViewControl()
        with self.assertRaises(BlockingIOError):
            await second.start({})
        await second.close()
        self.assertEqual(json.loads(self.focus.read_text())["appid"], 620)
        self.assertEqual(await self.call("get_rgb"), {"ok": True, "result": None})

    async def test_requires_a_confirmed_and_fresh_unlock(self):
        self.assertEqual((await self.call("get_rgb"))["code"], "locked")
        await self.plugin.report_view_lock(False, self.clock - 2)
        self.assertEqual((await self.call("get_rgb"))["code"], "locked")
        with patch.object(main, "set_companion_locked", return_value=True):
            await self.plugin.set_companion_locked(False)
        await self.plugin.report_view_lock(False, self.clock - 1)
        self.assertEqual((await self.call("get_rgb"))["code"], "locked")
        await self.unlock()
        self.assertEqual(await self.call("get_rgb"), {"ok": True, "result": None})
        self.boot += 2
        self.assertEqual((await self.call("get_rgb"))["code"], "locked")
        self.clock += 3000
        for observation in (self.clock - 2000, self.clock + 1, None, False):
            await self.plugin.report_view_lock(False, observation)
            self.assertEqual((await self.call("get_rgb"))["code"], "locked")

    async def test_denies_lock_and_session_changes(self):
        await self.unlock()
        await self.plugin.report_view_focus(620)
        self.session = "gaming2"
        self.assertEqual((await self.call("get_rgb"))["code"], "locked")
        self.assertFalse(self.focus.exists())
        self.session = "gaming1"
        self.clock += 750
        await self.plugin.report_view_lock(False, self.clock)
        self.assertEqual(await self.call("get_rgb"), {"ok": True, "result": None})
        self.clock += 100
        await self.plugin.report_view_lock(True, self.clock)
        await self.plugin.report_view_lock(False, self.clock - 1)
        self.assertEqual((await self.call("get_rgb"))["code"], "locked")

    async def test_only_the_session_user_and_allowlisted_arguments_can_write(self):
        self.assertEqual(stat.S_IMODE(self.path.stat().st_mode), 0o660)
        with patch.object(self.plugin._view, "_uid", os.getuid() + 1):
            self.assertEqual((await self.call("get_rgb"))["code"], "forbidden")
        await self.unlock()
        for method in ("set_companion_locked", "report_view_lock", "report_view_focus", "write_config",
                       "save_tweaks", "patch_tweaks", "save_power_config", "get_installed_games",
                       "restart_game_mode", "delete_game_prefix", "begin_calibration_session"):
            self.assertEqual((await self.call(method))["code"], "unavailable", method)
        with patch.object(main, "set_bottom_screen_brightness", return_value=37) as save:
            self.assertEqual((await self.call("set_bottom_screen_brightness", True))["code"], "invalid_request")
            self.assertEqual((await self.call("set_bottom_screen_brightness", 37))["result"], 37)
            save.assert_called_once_with(37)
        with patch.object(main, "set_bottom_screen_brightness_sync", return_value=False) as sync:
            self.assertEqual(await self.call("set_bottom_screen_brightness_sync", False), {"ok": True, "result": False})
            sync.assert_called_once_with(False)

    async def test_focus_is_atomic_group_readable_and_distinguishes_empty_from_unavailable(self):
        await self.plugin.report_view_focus(620)
        self.assertFalse(self.focus.exists())
        await self.unlock()
        with patch.object(view_control, "active_game_session", side_effect=AssertionError("unexpected loginctl")):
            await self.plugin.report_view_focus(4294967295, "Portal 2", 77)
            self.assertEqual(stat.S_IMODE(self.focus.stat().st_mode), 0o640)
            self.assertEqual(self.focus.stat().st_gid, self.path.stat().st_gid)
            with self.focus.open() as previous:
                await self.plugin.report_view_focus(0)
                self.assertEqual(previous.read(), '{"appid":4294967295,"name":"Portal 2","account":77}')
            self.assertEqual(self.focus.read_text(), '{"appid":0,"name":"","account":0}')
            await self.plugin.report_view_focus(None)
            self.assertFalse(self.focus.exists())

    async def test_lock_expiry_and_unload_clear_focus(self):
        await self.unlock()
        await self.plugin.report_view_focus(1)
        await self.plugin.report_view_lock(True, self.clock)
        self.assertFalse(self.focus.exists())
        await self.plugin.report_view_focus(2)
        self.assertFalse(self.focus.exists())
        self.clock += 750
        await self.unlock()
        await self.plugin.report_view_focus(3)
        self.boot += 3
        await self.plugin.report_view_focus(4)
        self.assertFalse(self.focus.exists())
        self.clock += 3000
        await self.unlock()
        await self.plugin.report_view_focus(5)
        self.assertTrue(self.focus.exists())
        await self.plugin._unload()
        self.assertFalse(self.focus.exists())
        self.assertFalse(self.path.exists())
        await self.plugin.report_view_focus(6)
        self.assertFalse(self.focus.exists())

    async def test_missing_heartbeat_clears_focus_without_a_new_request(self):
        await self.plugin.set_companion_locked(False)
        self.clock += 2000
        await self.plugin.report_view_lock(False, self.clock - 1900)
        await self.plugin.report_view_focus(620)
        self.assertTrue(self.focus.exists())
        await asyncio.sleep(0.15)
        self.assertFalse(self.focus.exists())
        self.assertEqual((await self.call("get_rgb"))["code"], "locked")

    async def test_bad_focus_or_failed_publication_does_not_retain_stale_data(self):
        await self.unlock()
        for account in (True, -1, 2**32, "../1"):
            with self.assertRaises(ValueError):
                await self.plugin.report_view_focus(1, "Game", account)
        for appid, name in ((-1, ""), (2**32, ""), (True, ""), (1.5, ""), ("620", ""), (1, 42)):
            await self.plugin.report_view_focus(1)
            with self.assertRaises(ValueError):
                await self.plugin.report_view_focus(appid, name)
            self.assertFalse(self.focus.exists())
        await self.plugin.report_view_focus(1)
        with patch.object(os, "replace", side_effect=OSError()), self.assertRaises(OSError):
            await self.plugin.report_view_focus(2)
        self.assertFalse(self.focus.exists())
        self.assertEqual(list(self.directory.glob(".view-focus.*")), [])

    async def test_malformed_frames_and_backend_failure(self):
        await self.unlock()
        for args in ([float("inf")], [float("nan")], [1, 2], ["12"]):
            self.assertEqual((await self.call("set_bottom_screen_brightness", *args))["code"], "invalid_request")
        with patch.object(main, "get_rgb", side_effect=RuntimeError("driver error")):
            self.assertEqual((await self.call("get_rgb"))["code"], "failed")

    @asynccontextmanager
    async def stalled(self, operation, module, name, result):
        started = asyncio.Event()
        finish = threading.Event()
        loop = asyncio.get_running_loop()

        def wait(*args):
            loop.call_soon_threadsafe(started.set)
            finish.wait(2)
            return result

        try:
            with patch.object(module, name, wait):
                pending = asyncio.create_task(operation)
                await asyncio.wait_for(started.wait(), 1)
            yield pending
        finally:
            finish.set()

    async def test_lock_during_session_check_cannot_renew_access(self):
        async with self.stalled(self.unlock(), view_control, "active_game_session", self.session) as pending:
            self.clock += 100
            await self.plugin.report_view_lock(True, self.clock)
        await pending
        self.assertEqual((await self.call("get_rgb"))["code"], "locked")

    async def test_relocking_while_checking_a_write_requires_a_new_request(self):
        await self.unlock()
        with patch.object(main, "set_bottom_screen_brightness", return_value=37) as save:
            call = self.call("set_bottom_screen_brightness", 37)
            async with self.stalled(call, view_control, "active_game_session", self.session) as pending:
                await self.plugin.report_view_lock(True, self.clock)
                self.clock += 750
                await self.plugin.report_view_lock(False, self.clock)
            self.assertEqual((await pending)["code"], "locked")
            save.assert_not_called()
            self.assertEqual((await self.call("set_bottom_screen_brightness", 37))["result"], 37)
            save.assert_called_once_with(37)

    async def test_lock_hides_the_result_of_an_admitted_operation(self):
        await self.unlock()
        async with self.stalled(self.call("get_rgb"), main, "get_rgb", {"enabled": True}) as pending:
            await self.plugin.set_companion_locked(True)
        self.assertEqual((await pending)["code"], "locked")

    async def test_r1_power_and_fan_updates_use_the_existing_config_and_curve_schemas(self):
        await self.unlock()
        factory = SYSTEM / "usr/share/armada/power-profiles.conf"
        config = self.directory / "power.conf"

        def write(action, name, text):
            self.assertEqual((action, name), ("write_config", "power"))
            config.write_text(text)

        for module in (power, fan_curves):
            self.enterContext(patch.multiple(module, FACTORY_POWER_CONFIG=factory, POWER_CONFIG=config, call=write))
        self.enterContext(patch.object(fan_curves, "get_current_temp", return_value=46))
        self.enterContext(patch.object(fan_curves, "STATE_FILE", self.directory / "powerd.state"))
        self.enterContext(patch.object(power, "device_env", return_value={}))
        self.enterContext(patch.object(power, "freq_limits", return_value={"cpuPolicies": [], "gpuHz": []}))
        self.enterContext(patch.object(main, "build_config", lambda: {
            "power": power.parse_power(), "chargingFanSupported": True, "bottomScreenBrightnessSync": False,
            "installedGames": [],
        }))
        before = (await self.call("get_config"))["result"]
        profiles = before["power"]["profiles"]
        profile = {**profiles["balanced"], "cpu_governor": "ondemand"}
        for invalid in ({"cpu_governor": "a\n[fan]"}, {"cpu_max": "nan"}, {"fan_curve": False},
                        {"cpu_max_policy0": False}, {"profiles": {}}):
            reply = await self.call("save_power_profile", "balanced", profile | invalid)
            self.assertEqual(reply["code"], "invalid_request")
        self.assertFalse(config.exists())
        updated = (await self.call("save_power_profile", "balanced", profile))["result"]
        self.assertEqual(updated["power"]["profiles"], profiles | {"balanced": profile})
        self.assertTrue(updated["chargingFanSupported"])
        self.assertFalse(updated["bottomScreenBrightnessSync"])
        curve = {"label": "Quiet", "curve": "75:255,75:80,50:51",
                 "ramp_up": 18, "ramp_down": 8, "smoothing": 0.7, "min_pwm": 51}
        self.assertEqual((await self.call("save_fan_curves", {"quiet": curve}, {}))["code"], "invalid_request")
        result = (await self.call("save_fan_curves", {"quiet": curve}, []))["result"]
        self.assertEqual(result["fanCurves"]["quiet"], curve)
        self.assertEqual(result["currentTemp"], 46)
        result = (await self.call("save_fan_curves", {}, ["quiet"]))["result"]
        self.assertEqual(result["fanCurves"], before["power"]["fan_curves"])
