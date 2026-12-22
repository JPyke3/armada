import { reportViewLock, setCompanionLocked } from "../backend";

const RESUME_LOCK_GRACE_MS = 5000;
const VIEW_HEARTBEAT_MS = 750;

// Steam exposes wake-lock settings that Decky's store type omits.
type SecurityStore = Window["securitystore"] & {
  m_Settings?: { bLockOnWake?: boolean; strPIN?: string };
};

// Steam's lock screen never reaches gamescope; mirror it so the bottom screen locks too.
export function registerLockWatcher(onUnlocked: () => void): () => void {
  let sent: boolean | undefined;
  let busy = false;
  let lockPending = false;
  let resumedAt: number | undefined;
  let timer: number | undefined;
  let stopped = false;
  let ready = false;
  let viewLocked: boolean | undefined;
  let lastReport = 0;
  const report = (locked: boolean, observedAt: number) => {
    if (locked === viewLocked && observedAt - lastReport < VIEW_HEARTBEAT_MS) return;
    viewLocked = locked;
    lastReport = observedAt;
    void reportViewLock(locked, observedAt)
      .then(() => { if (!locked && !viewLocked && !stopped) onUnlocked(); })
      .catch(() => {});
  };
  const tick = () => {
    if (stopped) return;
    const observedAt = Date.now();
    const store: SecurityStore | undefined = window.securitystore;
    const active = store?.IsLockScreenActive?.();
    const suspending = window.SuspendResumeStore?.suspending;
    if (!store || typeof active !== "boolean") {
      report(true, observedAt);
      return;
    }
    // Lock before sleeping: on wake the bottom screen lights before Steam shows its lock screen.
    if (suspending && store.m_Settings?.bLockOnWake && store.m_Settings?.strPIN) {
      lockPending = true;
      resumedAt = undefined;
    }
    if (active) lockPending = false;
    if (lockPending && !suspending) {
      resumedAt ??= observedAt;
      if (observedAt - resumedAt > RESUME_LOCK_GRACE_MS) lockPending = false;
    }
    const locked = active || lockPending;
    report(locked || suspending !== false || !ready || busy || sent !== false, observedAt);
    if (busy || locked === sent) return;
    busy = true;
    sent = undefined;
    setCompanionLocked(locked)
      .then((result) => { if (result === locked) sent = locked; })
      .catch(() => {})
      .finally(() => {
        busy = false;
        if (sent === false) tick();
      });
  };
  // gamescope keeps the bottom screen locked until the first report; an early
  // "unlocked" would beat the lock screen Steam shows on start.
  const app: Window["App"] & { WaitForServicesInitialized?: () => Promise<unknown> } = window.App;
  const initialized = app?.WaitForServicesInitialized?.();
  Promise.resolve(initialized)
    .then(() => { ready = initialized != null; })
    .catch(() => {})
    .then(() => {
      if (!stopped) timer = window.setInterval(tick, 250);
    });
  return () => {
    stopped = true;
    window.clearInterval(timer);
    void reportViewLock(true, Date.now()).catch(() => {});
  };
}
