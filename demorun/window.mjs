// The Chrome window of the recording: an ordinary window, 1980 points wide and 16:9, or as large as the screen allows.
import { chromium } from "playwright-core";

export async function openWindow({ headless, width, slowMo }) {
  const height = Math.round(width * 9 / 16);
  const browser = await chromium.launch({ channel: process.env.PW_CHANNEL || "chrome", headless, slowMo: headless ? 0 : slowMo, args: ["--use-angle=metal", "--enable-gpu", "--disable-popup-blocking", "--hide-scrollbars"] });
  const context = await browser.newContext({ ignoreHTTPSErrors: true, viewport: headless ? { width, height } : null });
  const windowOf = async (page) => { const cdp = await context.newCDPSession(page); return { cdp, ...await cdp.send("Browser.getWindowForTarget") }; };
  const place = async (page) => {
    if (headless) return; const { cdp, windowId } = await windowOf(page); const [w, h, x, y] = await page.evaluate(() => [screen.availWidth, screen.availHeight, screen.availLeft, screen.availTop]);
    const size = { width: Math.min(width, w), height: Math.min(height, h) }; await cdp.send("Browser.setWindowBounds", { windowId, bounds: { left: Math.round(x + (w - size.width) / 2), top: Math.round(y + (h - size.height) / 2), ...size } }); await page.waitForTimeout(500);
  };
  const describe = async () => { const all = []; for (const p of context.pages()) all.push(await windowOf(p)); return `${all.length} tabs in ${new Set(all.map((x) => x.windowId)).size} window, ${all[0].bounds.width} × ${all[0].bounds.height}`; };
  return { context, place, describe, close: () => browser.close() };
}
