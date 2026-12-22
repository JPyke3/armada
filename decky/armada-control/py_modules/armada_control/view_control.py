import asyncio
import fcntl
import json
import logging
import math
import os
import pwd
import re
import socket
import stat
import struct
import subprocess
import tempfile
import time
from pathlib import Path

from .proc import clean_env

SOCKET = Path("/run/armada/view-control.sock")
MAX_FRAME = 1024 * 1024
MAX_CLIENTS = 8
LOCK_LEASE_SECONDS = 2
PEERCRED = struct.Struct("iII")
LOG = logging.getLogger(__name__)


class Rejected(Exception):
    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


def boot_time():
    return time.clock_gettime(time.CLOCK_BOOTTIME)


def wall_millis():
    return time.time_ns() // 1_000_000


def runtime_account():
    if os.geteuid() != 0:
        raise PermissionError("Armada View Control requires the root Decky backend")
    session_user = os.environ.get("ARMADA_SESSION_USER", "armada")
    if os.environ.get("DECKY_USER", session_user) != session_user:
        raise PermissionError("Decky user does not match the Armada session user")
    account = pwd.getpwnam(session_user)
    if account.pw_uid == 0:
        raise PermissionError("Armada session user must not be root")

    SOCKET.parent.mkdir(mode=0o755, exist_ok=True)
    parent = SOCKET.parent.lstat()
    if not stat.S_ISDIR(parent.st_mode) or parent.st_uid != 0 or parent.st_mode & 0o022:
        raise PermissionError("Armada runtime directory is not root controlled")
    return account


def active_game_session(uid):
    def loginctl(*args):
        return subprocess.check_output(
            ["/usr/bin/loginctl", "--no-pager", *args],
            text=True, stderr=subprocess.DEVNULL, timeout=1, env=clean_env(),
        ).strip()

    try:
        session = loginctl("show-seat", "seat0", "--property=ActiveSession", "--value")
        if not re.fullmatch(r"[a-zA-Z0-9_-]{1,64}", session):
            return None
        properties = dict(
            line.split("=", 1)
            for line in loginctl(
                "show-session", "-p", "User", "-p", "Active", "-p", "Remote", "-p", "Type",
                "-p", "Desktop", "-p", "LockedHint", "-p", "Seat", "--", session,
            ).splitlines()
        )
    except (OSError, subprocess.SubprocessError, ValueError):
        return None
    if (properties.get("User") == str(uid) and properties.get("Active") == "yes"
            and properties.get("Remote") == "no" and properties.get("Type") == "wayland"
            and properties.get("Seat") == "seat0" and properties.get("LockedHint") == "no"
            and properties.get("Desktop") in {"gamescope", "gamescope-wayland", "gamescope-session-steam"}):
        return session
    return None


def reject_nonfinite(_):
    raise ValueError("non-finite number")


def finite_float(value):
    result = float(value)
    if not math.isfinite(result):
        reject_nonfinite(value)
    return result


def plain_ini_text(value):
    return isinstance(value, str) and value.isprintable()


def power_payload(profile):
    for key, value in profile.items():
        if key in ("label", "cpu_governor", "cpu_underclock", "fan_curve"):
            if not plain_ini_text(value):
                return False
        elif key in ("cpu_max", "gpu_max", "gpu_min"):
            if not plain_ini_text(value) or not math.isfinite(float(value)):
                return False
        elif key in ("gpu_max_mhz", "gpu_min_mhz") or re.fullmatch(r"cpu_max_policy[0-9]+", key):
            if value is not None and type(value) is not int:
                return False
        else:
            return False
    return bool(profile)


def fan_curves_payload(curves):
    return all(plain_ini_text(name) and isinstance(curve, dict)
               and plain_ini_text(curve.get("label", "")) and plain_ini_text(curve.get("curve"))
               for name, curve in curves.items())


class ViewControl:
    def __init__(self):
        self.server = None
        self._binding_lock = None
        self._routes = {}
        self._client_count = 0
        self._operation = asyncio.Lock()
        self._mirror = asyncio.Lock()
        self._display_unlocked = False
        self._permit = None
        self._expiry = None
        self._last_report = 0
        self._revocations = 0
        self._uid = None
        self._gid = None

    async def start(self, routes):
        if os.environ.get("ARMADA_VIEW_CONTROL") != "1" or self.server is not None:
            return
        account = runtime_account()
        self._focus = SOCKET.with_name("view-focus")
        fd = os.open(SOCKET.with_suffix(".lock"), os.O_CREAT | os.O_WRONLY | os.O_NOFOLLOW, 0o600)
        bound = False
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self._focus.unlink(missing_ok=True)
            try:
                existing = SOCKET.lstat()
            except FileNotFoundError:
                pass
            else:
                if not stat.S_ISSOCK(existing.st_mode) or existing.st_uid != 0:
                    raise PermissionError("unexpected file at Armada View Control socket")
                SOCKET.unlink()
            listener = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            try:
                listener.bind(str(SOCKET))
                bound = True
                os.chown(SOCKET, 0, account.pw_gid)
                os.chmod(SOCKET, 0o660)
                self._uid = account.pw_uid
                self._gid = account.pw_gid
                self._routes = routes
                self._last_report = wall_millis()
                self.server = await asyncio.start_unix_server(
                    self._serve, sock=listener, limit=MAX_FRAME, backlog=MAX_CLIENTS,
                )
            except BaseException:
                listener.close()
                raise
        except BaseException:
            try:
                if bound:
                    SOCKET.unlink(missing_ok=True)
            finally:
                os.close(fd)
            raise
        self._binding_lock = fd

    async def close(self):
        self._display_unlocked = False
        self._revoke()
        if self.server is not None:
            self.server.close()
            self.server = None
            try:
                SOCKET.unlink(missing_ok=True)
            finally:
                os.close(self._binding_lock)
                self._binding_lock = None

    def _revoke(self):
        if self._expiry is not None:
            self._expiry.cancel()
            self._expiry = None
        self._permit = None
        self._revocations += 1
        if self._binding_lock is not None:
            self._clear_focus()

    def _clear_focus(self):
        try:
            self._focus.unlink(missing_ok=True)
        except OSError:
            LOG.exception("Could not clear Armada View focus")

    def report_focus(self, appid, name, account):
        if self.server is None:
            return
        if appid is None or not self._unlocked():
            self._clear_focus()
            return
        if not isinstance(name, str) or any(type(i) is not int or not 0 <= i <= 0xffffffff for i in (appid, account)):
            self._clear_focus()
            raise ValueError("Invalid Steam focus")
        temp = None
        try:
            fd, temp = tempfile.mkstemp(dir=self._focus.parent, prefix=".view-focus.")
            with os.fdopen(fd, "w", encoding="utf-8") as output:
                json.dump({"appid": appid, "name": name if appid else "", "account": account},
                          output, separators=(",", ":"))
                os.fchown(fd, -1, self._gid)
                os.fchmod(fd, 0o640)
            if self._unlocked():
                os.replace(temp, self._focus)
                temp = None
            else:
                self._clear_focus()
        except OSError:
            self._clear_focus()
            raise
        finally:
            if temp is not None:
                Path(temp).unlink(missing_ok=True)

    async def mirror_lock(self, locked, apply):
        if locked is not False:
            self._display_unlocked = False
            self._revoke()
        async with self._mirror:
            self._display_unlocked = False
            self._revoke()
            result = await asyncio.to_thread(apply, locked)
            self._display_unlocked = locked is False and result is False
            return result

    async def report_lock(self, locked, observed_at):
        if self.server is None:
            return
        boot_now = boot_time()
        age = math.inf
        if type(observed_at) is int and 0 <= observed_at < 2**53:
            age = (wall_millis() - observed_at) / 1000
        valid_time = 0 <= age < LOCK_LEASE_SECONDS
        if locked is not False or not valid_time or not self._display_unlocked:
            self._revoke()
            if valid_time:
                self._last_report = max(self._last_report, observed_at)
            return
        if observed_at <= self._last_report:
            return
        self._last_report = observed_at
        generation = self._revocations
        session = await asyncio.to_thread(active_game_session, self._uid)
        if generation != self._revocations or observed_at != self._last_report:
            return
        expires = boot_now + LOCK_LEASE_SECONDS - age
        remaining = expires - boot_time()
        if not session or remaining <= 0:
            self._revoke()
            return
        if self._permit is not None and not self._unlocked(session):
            self._revoke()
        if self._expiry is not None:
            self._expiry.cancel()
        self._permit = (session, expires)
        self._expiry = asyncio.get_running_loop().call_later(remaining, self._revoke)

    def _unlocked(self, session=None):
        return (self._permit is not None and boot_time() < self._permit[1]
                and (session is None or session == self._permit[0]))

    async def _dispatch(self, request):
        if not isinstance(request, dict) or set(request) != {"method", "args"}:
            raise Rejected("invalid_request", "Expected a method and an argument list")
        method, args = request["method"], request["args"]
        if not isinstance(method, str) or not isinstance(args, list):
            raise Rejected("invalid_request", "Expected a method and an argument list")
        route = self._routes.get(method)
        if route is None:
            raise Rejected("unavailable", "Method is not available on Armada View")
        handler, types, *validators = route
        if (len(args) != len(types) or any(type(arg) is not expected for arg, expected in zip(args, types))
                or any(not validate(args[index]) for index, validate in validators)):
            raise Rejected("invalid_request", "Invalid arguments for Armada Control method")
        if not self._unlocked():
            raise Rejected("locked", "Armada Control needs an unlocked game session")
        generation = self._revocations
        try:
            await asyncio.wait_for(self._operation.acquire(), timeout=2)
        except TimeoutError:
            raise Rejected("busy", "Armada Control is handling another request") from None
        try:
            if generation != self._revocations or not self._unlocked():
                raise Rejected("locked", "Armada Control needs an unlocked game session")
            session = await asyncio.to_thread(active_game_session, self._uid)
            if generation != self._revocations:
                raise Rejected("locked", "Armada Control needs an unlocked game session")
            if session is None or not self._unlocked(session):
                self._revoke()
                raise Rejected("locked", "Armada Control needs an unlocked game session")
            result = await handler(*args)
            if generation != self._revocations or not self._unlocked(session):
                raise Rejected("locked", "Game session locked while Armada Control was running")
            return result
        finally:
            self._operation.release()

    async def _serve(self, reader, writer):
        if self._client_count >= MAX_CLIENTS:
            writer.close()
            return
        self._client_count += 1
        try:
            try:
                peer = writer.get_extra_info("socket")
                _, uid, _ = PEERCRED.unpack(peer.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, PEERCRED.size))
                if uid != self._uid:
                    raise Rejected("forbidden", "Armada Control is for the session user")
                try:
                    frame = await asyncio.wait_for(reader.readuntil(b"\n"), timeout=2)
                    if len(frame) > MAX_FRAME:
                        raise ValueError("too large")
                    request = json.loads(frame.decode("utf-8"), parse_constant=reject_nonfinite, parse_float=finite_float)
                except (ValueError, RecursionError, TimeoutError, asyncio.IncompleteReadError, asyncio.LimitOverrunError):
                    raise Rejected("invalid_request", "Invalid Armada Control request frame") from None
                result = await self._dispatch(request)
                response = json.dumps({"ok": True, "result": result}, allow_nan=False).encode("utf-8") + b"\n"
                if len(response) > MAX_FRAME:
                    raise Rejected("failed", "Armada Control response is too large")
            except Rejected as exc:
                response = error_frame(exc.code, str(exc))
            except (TypeError, ValueError, KeyError, OverflowError) as exc:
                response = error_frame("invalid_request", str(exc) or "Invalid Armada Control arguments")
            except RuntimeError as exc:
                response = error_frame("failed", str(exc) or "Armada Control operation failed")
            except Exception:
                LOG.exception("Armada View Control request failed")
                response = error_frame("failed", "Armada Control operation failed")
            writer.write(response)
            await asyncio.wait_for(writer.drain(), timeout=2)
        except (OSError, TimeoutError):
            pass
        finally:
            writer.close()
            self._client_count -= 1


def error_frame(code, message):
    return json.dumps({"ok": False, "code": code, "error": message[:512]}).encode("utf-8") + b"\n"
