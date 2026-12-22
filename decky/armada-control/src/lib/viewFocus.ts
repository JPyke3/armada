type AppId = number & { readonly __brand: "AppId" };
type Selection = AppId | 0 | null;
type Listener = () => void;
type Callbacks = { Register(listener: Listener): { Unregister: Listener } };

type NavNode = {
  NavKey?: unknown;
  Parent?: NavNode | null;
  Element?: { isConnected: boolean };
};

type NavContext = {
  FocusChangedCallbacks?: Callbacks;
  NavTreeActivatedOrReactivatedCallbacks?: Callbacks;
  IsActive?: { Value: boolean; Subscribe(listener: Listener): { Unsubscribe: Listener } };
  m_LastActiveNavTree?: {
    id: string;
    BIsActiveFocus(): boolean;
    GetLastFocusedNode(): NavNode | null | undefined;
  };
};

type Routes = { location?: { pathname?: string }; listen?(listener: Listener): Listener };
type Steam = {
  App?: { m_CurrentUser?: { strSteamID?: string } | null };
  SteamUIStore?: {
    WindowStore?: {
      GamepadUIMainWindowInstance?: {
        m_history?: Routes;
        GetFocusNavContext?(): NavContext | undefined;
      };
    };
    GetFocusedWindowInstance?(): unknown;
  };
  appStore?: { GetAppOverviewByAppID(appid: number): { display_name?: unknown } | null | undefined };
};

function isAppId(id: number): id is AppId {
  return Number.isInteger(id) && id > 0 && id <= 0xffffffff;
}

function librarySelection(path: string, context: NavContext): Selection {
  if (!/^\/library(?:\/(?:home|tab|collections?|app)(?:\/|$)|\/?$)/.test(path)) return 0;
  if (!("m_LastActiveNavTree" in context)) return null;
  const tree = context.m_LastActiveNavTree;
  if (!tree || !tree.BIsActiveFocus() || !tree.id.startsWith("GamepadUI_")) return 0;

  let node = tree.GetLastFocusedNode();
  if (node?.Element?.isConnected === false) return 0;
  let raw = /^\/library\/(?:app|collection\/[^/]+)\/([^/]+)/.exec(path)?.[1];
  const prefix = "appportrait_";
  for (; node; node = node.Parent) {
    const key = node.NavKey;
    if (typeof key === "string" && key.startsWith(prefix)) {
      raw = key.slice(prefix.length);
      break;
    }
  }
  const appid = Number(raw);
  return raw && /^[1-9]\d*$/.test(raw) && isAppId(appid) ? appid : 0;
}

export function registerViewFocus({ steam, report }: {
  steam: Steam;
  report: (appid: Selection, name: string, account: number) => Promise<void>;
}): () => void {
  let context: NavContext | undefined;
  let routes: Routes | undefined;
  const subscriptions: (Listener | undefined)[] = [];
  let sent: Selection | undefined;
  let busy = false;
  let pending = false;
  let stopped = false;

  function disconnect() {
    context = undefined;
    routes = undefined;
    for (const unsubscribe of subscriptions.splice(0)) {
      try { unsubscribe?.(); } catch {}
    }
  }

  function readSelection(): Selection {
    const ui = steam.SteamUIStore;
    const main = ui?.WindowStore?.GamepadUIMainWindowInstance;
    const nav = main?.GetFocusNavContext?.();
    const history = main?.m_history;
    if (nav !== context || history !== routes) {
      disconnect();
      subscriptions.push(nav?.FocusChangedCallbacks?.Register(refresh).Unregister);
      subscriptions.push(nav?.NavTreeActivatedOrReactivatedCallbacks?.Register(refresh).Unregister);
      subscriptions.push(nav?.IsActive?.Subscribe(refresh).Unsubscribe);
      subscriptions.push(history?.listen?.(refresh));
      context = nav;
      routes = history;
    }
    if (!main) return null;
    if (ui.GetFocusedWindowInstance && ui.GetFocusedWindowInstance() !== main) return 0;
    if (nav?.IsActive?.Value === false) return 0;
    const path = history?.location?.pathname;
    return nav && path ? librarySelection(path, nav) : null;
  }

  async function refresh() {
    if (stopped) return;
    if (busy) {
      pending = true;
      return;
    }
    busy = true;
    do {
      pending = false;
      let appid: Selection = null;
      try { appid = readSelection(); } catch { disconnect(); }
      if (appid === sent) break;
      sent = appid;
      let name = "";
      if (appid) {
        try {
          const title = steam.appStore?.GetAppOverviewByAppID(appid)?.display_name;
          if (typeof title === "string") name = title;
        } catch {}
      }
      let account = 0;
      try {
        const id = steam.App?.m_CurrentUser?.strSteamID;
        if (id && /^\d{17}$/.test(id)) account = Number(BigInt.asUintN(32, BigInt(id)));
      } catch {}
      try { await report(appid, name, account); } catch { sent = undefined; }
    } while (pending && !stopped);
    busy = false;
  }

  void refresh();
  const timer = setInterval(() => {
    sent = undefined;
    void refresh();
  }, 750);
  return () => {
    stopped = true;
    clearInterval(timer);
    disconnect();
  };
}
