import assert from "node:assert/strict";
import test, { type TestContext } from "node:test";
import { registerViewFocus } from "../src/lib/viewFocus.ts";

const settle = () => new Promise(resolve => setImmediate(resolve));
const tile = (id: number | string) => ({ Parent: { NavKey: "appportrait_" + id } });
type Node = { NavKey?: unknown; Parent?: Node; Element?: { isConnected: boolean } };

function signal() {
  const listeners = new Set<() => void>();
  function listen(fn: () => void) {
    listeners.add(fn);
    return () => { listeners.delete(fn); };
  }
  return {
    listen,
    Register: (fn: () => void) => ({ Unregister: listen(fn) }),
    Subscribe: (fn: () => void) => ({ Unsubscribe: listen(fn) }),
    emit() { for (const fn of listeners) fn(); },
    size: () => listeners.size,
  };
}

function gamepad(node: Node | null, pathname = "/library/tab/AllGames") {
  const focus = signal(), tree = signal(), active = signal(), route = signal();
  const root = {
    id: "GamepadUI_Main_Root",
    BIsActiveFocus: () => true,
    GetLastFocusedNode: () => node,
  };
  const nav = {
    FocusChangedCallbacks: focus,
    NavTreeActivatedOrReactivatedCallbacks: tree,
    IsActive: { Value: true, Subscribe: active.Subscribe },
    m_LastActiveNavTree: root,
  };
  const history = { location: { pathname }, listen: route.listen };
  const main = {
    m_history: history,
    available: true,
    GetFocusNavContext: () => main.available ? nav : undefined,
  };
  return {
    main, nav, root,
    focus(next: Node | null) { node = next; focus.emit(); },
    navigate(path: string) { history.location.pathname = path; route.emit(); },
    activate(id: string) { nav.m_LastActiveNavTree = { ...root, id }; tree.emit(); },
    setActive(value: boolean) { nav.IsActive.Value = value; active.emit(); },
    listeners: () => focus.size() + tree.size() + active.size() + route.size(),
  };
}

function observe(t: TestContext, view: ReturnType<typeof gamepad>, send = async () => {}) {
  t.mock.timers.enable({ apis: ["setInterval"] });
  const store = { GamepadUIMainWindowInstance: view.main };
  const ui = { WindowStore: store, GetFocusedWindowInstance: (): unknown => store.GamepadUIMainWindowInstance };
  const appStore = { GetAppOverviewByAppID: (id: number) => ({ display_name: "Game " + id }) };
  const reports: [number | null, string][] = [];
  const stop = registerViewFocus({
    steam: { SteamUIStore: ui, appStore },
    report(id, name) {
      reports.push([id, name]);
      return send();
    },
  });
  t.after(stop);
  return { ui, store, appStore, reports, stop };
}

test("the initial highlight and the next tile on the same route reach View before opening details", async t => {
  const view = gamepad(tile(1));
  const { reports } = observe(t, view);
  await settle();
  view.focus({ Parent: tile(4294967295) });
  await settle();
  view.focus(tile(4294967295));
  assert.deepEqual(reports, [[1, "Game 1"], [4294967295, "Game 4294967295"]]);
});

test("custom artwork follows the active account without losing low SteamID bits", async t => {
  const view = gamepad(tile(1));
  const accounts: number[] = [];
  let id = "76561197960265805";
  const stop = registerViewFocus({
    steam: {
      App: { m_CurrentUser: { get strSteamID() { return id; } } },
      SteamUIStore: { WindowStore: { GamepadUIMainWindowInstance: view.main } },
    },
    async report(_appid, _name, account) { accounts.push(account); },
  });
  t.after(stop);
  await settle();
  id = "";
  view.focus(tile(2));
  assert.deepEqual(accounts, [77, 0]);
});

test("the Home carousel follows Steam's focused portrait as well", async t => {
  const view = gamepad(tile(5), "/library/home");
  const { reports } = observe(t, view);
  await settle();
  view.focus(tile(6));
  await settle();
  view.focus({ NavKey: "news" });
  assert.deepEqual(reports, [[5, "Game 5"], [6, "Game 6"], [0, ""]]);
});

test("scrolling during a slow report sends only the newest highlight when it finishes", async t => {
  const gate = Promise.withResolvers<void>();
  const view = gamepad(tile(10));
  const { reports } = observe(t, view, () => gate.promise);
  for (let id = 11; id <= 40; id++) view.focus(tile(id));
  assert.deepEqual(reports, [[10, "Game 10"]]);
  gate.resolve();
  await settle();
  assert.deepEqual(reports, [[10, "Game 10"], [40, "Game 40"]]);
});

test("filters, disconnected tiles, and leaving the Library clear selection", async t => {
  const view = gamepad(tile(5));
  const { reports } = observe(t, view);
  await settle();
  view.focus({ NavKey: "filter" });
  await settle();
  view.focus(tile(6));
  await settle();
  view.focus({ ...tile(6), Element: { isConnected: false } });
  await settle();
  view.focus(tile(7));
  await settle();
  view.navigate("/settings");
  assert.deepEqual(reports, [[5, "Game 5"], [0, ""], [6, "Game 6"], [0, ""], [7, "Game 7"], [0, ""]]);
});

test("details and collection routes follow history, and restored grid focus wins over a stale route", async t => {
  const view = gamepad({ NavKey: "play" }, "/library/app/8/tab/overview");
  const { reports } = observe(t, view);
  await settle();
  view.navigate("/library/collection/A%2FB/9");
  await settle();
  view.focus(tile(10));
  await settle();
  view.navigate("/library/collection/A%2FB");
  await settle();
  view.focus(null);
  assert.deepEqual(reports, [[8, "Game 8"], [9, "Game 9"], [10, "Game 10"], [0, ""]]);
});

test("an overlay, inactive context or other focused window hides even a details route", async t => {
  const view = gamepad(null, "/library/app/42");
  const { ui, reports } = observe(t, view);
  await settle();
  view.activate("QuickAccess-NA");
  await settle();
  view.activate(view.root.id);
  await settle();
  view.setActive(false);
  await settle();
  view.setActive(true);
  await settle();
  ui.GetFocusedWindowInstance = () => null;
  view.focus(tile(7));
  assert.deepEqual(reports, [[42, "Game 42"], [0, ""], [42, "Game 42"], [0, ""], [42, "Game 42"], [0, ""]]);
});

test("malformed tile IDs cannot revive a stale details ID", async t => {
  const view = gamepad(tile(1), "/library/app/7");
  const { reports } = observe(t, view);
  for (const id of ["0", "01", "-1", "2.5", "4e3", "12x", "4294967296"]) {
    await settle();
    view.focus(tile(id));
  }
  assert.deepEqual(reports, [[1, "Game 1"], [0, ""]]);
});

test("heartbeats detect API loss and reseed a replacement window without retaining old focus", async t => {
  const old = gamepad(tile(11));
  const { reports, store, appStore } = observe(t, old);
  await settle();
  t.mock.timers.tick(750);
  await settle();
  old.main.available = false;
  t.mock.timers.tick(750);
  await settle();
  const next = gamepad(tile(12));
  store.GamepadUIMainWindowInstance = next.main;
  t.mock.timers.tick(750);
  await settle();
  assert.equal(old.listeners(), 0);
  appStore.GetAppOverviewByAppID = () => { throw Error("still loading"); };
  next.focus(tile(13));
  assert.deepEqual(reports, [[11, "Game 11"], [11, "Game 11"], [null, ""], [12, "Game 12"], [13, ""]]);
});

test("a rejected report retries on the next heartbeat", async t => {
  const view = gamepad(tile(6));
  const { reports } = observe(t, view, async () => { throw Error("offline"); });
  await settle();
  t.mock.timers.tick(750);
  await settle();
  assert.deepEqual(reports, [[6, "Game 6"], [6, "Game 6"]]);
});

test("dismount removes listeners and drops pending changes and heartbeats", async t => {
  const gate = Promise.withResolvers<void>();
  const view = gamepad(tile(1));
  const { reports, stop } = observe(t, view, () => gate.promise);
  view.focus(tile(2));
  stop();
  gate.resolve();
  await settle();
  view.focus(tile(3));
  t.mock.timers.tick(3000);
  assert.equal(view.listeners(), 0);
  assert.deepEqual(reports, [[1, "Game 1"]]);
});
