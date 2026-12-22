import assert from "node:assert/strict";
import test from "node:test";
import { loadModule } from "./helpers/loadModule.ts";

const settle = () => new Promise(resolve => setImmediate(resolve));

test("refreshes the highlight on confirmed unlock and never after locking or dismounting", async t => {
  t.mock.timers.enable({ apis: ["Date", "setInterval"], now: 1000 });
  let locked = true;
  let reports = 0;
  let ready = Promise.withResolvers<void>();
  const window = {
    App: { WaitForServicesInitialized: async () => {} },
    SuspendResumeStore: { suspending: false },
    securitystore: { IsLockScreenActive: () => locked },
    setInterval, clearInterval,
  };
  const { registerLockWatcher } = loadModule("lib/lockWatcher.ts", {
    "../backend": {
      setCompanionLocked: async (value: boolean) => value,
      reportViewLock: async (value: boolean) => { if (!value) await ready.promise; },
    },
  }, { window, Date });
  const stop = registerLockWatcher(() => reports++);
  async function tick(ms = 250) {
    t.mock.timers.tick(ms);
    await settle();
  }
  await settle();
  await tick();
  locked = false;
  await tick();
  assert.equal(reports, 0);
  ready.resolve();
  await settle();
  assert.equal(reports, 1);
  await tick(750);
  assert.equal(reports, 2);

  ready = Promise.withResolvers<void>();
  await tick(750);
  locked = true;
  await tick();
  ready.resolve();
  await settle();
  assert.equal(reports, 2);

  ready = Promise.withResolvers<void>();
  locked = false;
  await tick();
  stop();
  ready.resolve();
  await tick(1500);
  assert.equal(reports, 2);
});
