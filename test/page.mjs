// page.mjs SITE OUT [QUERY]: plays the page in headless Chrome, on the cores.
// It looks, walks, breaks, places, saves, quits, comes back and is hidden, asks
// the saved world what happened, and prints the frames a second. Pictures go to
// OUT.
import { spawn } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { extname, join } from "node:path";

const [site, out, query = ""] = process.argv.slice(2);
const TYPES = { ".js": "text/javascript", ".html": "text/html", ".wasm": "application/wasm" };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const server = createServer((ask, answer) => {
  const name = new URL(ask.url, "http://x").pathname;
  try {
    const body = readFileSync(join(site, name === "/" ? "index.html" : name));
    answer.writeHead(200, { "content-type": TYPES[extname(name)] ?? "text/html",
      "cross-origin-opener-policy": "same-origin", "cross-origin-embedder-policy": "require-corp" });
    answer.end(body);
  } catch {
    answer.writeHead(404).end();
  }
}).listen(0, "127.0.0.1");
const port = 9300 + Math.floor(Math.random() * 600);
const profile = mkdtempSync(join(tmpdir(), "page-"));
const chrome = spawn("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", ["--headless=new", "--disable-gpu",
  "--user-data-dir=" + profile, "--remote-debugging-port=" + port,
  "about:blank"], { stdio: "ignore" });
let failed = 0;
try {
  let tabs;
  while (!tabs) {
    await sleep(200);
    tabs = await fetch(`http://127.0.0.1:${port}/json`).then((r) => r.json(), () => null);
  }
  const ws = new WebSocket(tabs.find((t) => t.type === "page").webSocketDebuggerUrl);
  await new Promise((r) => ws.onopen = r);
  let id = 0;
  const waits = new Map();
  ws.onmessage = ({ data }) => {
    const { id, result, error, method, params } = JSON.parse(data);
    waits.get(id)?.(result ?? error);
    if (method === "Runtime.exceptionThrown") {
      say(false, "no error on the page", params.exceptionDetails.exception?.description);
    }
  };
  const send = (method, params = {}) => new Promise((r) => {
    waits.set(++id, r);
    ws.send(JSON.stringify({ id, method, params }));
  });
  const run = async (expression) => (await send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true })).result?.value;
  const say = (ok, what, got) => {
    failed += !ok;
    console.log((ok ? "ok   " : "FAIL ") + what + (ok ? "" : ": " + got));
  };
  const key = async (key, code, vk, ms = 60) => {
    await send("Input.dispatchKeyEvent", { type: "keyDown", key, code, windowsVirtualKeyCode: vk });
    await sleep(ms);
    await send("Input.dispatchKeyEvent", { type: "keyUp", key, code, windowsVirtualKeyCode: vk });
    await sleep(250);
  };
  const mouse = (type, x, y, button = "none") => send("Input.dispatchMouseEvent", { type, x, y, button, clickCount: 1 });
  const click = async (x, y, button) => {
    await mouse("mousePressed", x, y, button);
    await sleep(80);
    await mouse("mouseReleased", x, y, button);
    await sleep(400);
  };
  // the world as saved now: where the player stands, what the bag counts, the columns edited
  const world = async () => {
    await run("localStorage.clear()");
    await key("p", "KeyP", 80);
    return read();
  };
  const read = async () => {
    const [head, ...cols] = (await run("localStorage.getItem('bendcraft-2.save')") ?? "").split("\n");
    const [, , , , x, , z, yaw, pitch, , , ...bag] = head.split(" ").map(Number);
    return { x, z, yaw, pitch, bag: bag.reduce((a, b) => a + b, 0), cols: cols.length };
  };
  const shot = async (name) => writeFileSync(out + name + ".png",
    Buffer.from((await send("Page.captureScreenshot")).data, "base64"));
  const play = async () => {
    const [x, y] = await run("(() => { const r = play.getBoundingClientRect(); return [r.x + 9, r.y + 9]; })()");
    await click(x, y, "left");
    for (let i = 0; i < 100 && !(await run("frames > 9")); i += 1) {
      await sleep(100);
    }
  };

  // the compiler leaves the drawing out where the host opens an Image
  say(readFileSync(join(site, "bendcraft.wasm.js"), "utf8").includes("gpu.draw("), "a frame's image stays on the GPU", "the host opens an Image");
  await send("Runtime.enable");
  await send("Page.enable");
  await send("Emulation.setDeviceMetricsOverride", { width: 1470, height: 924, screenWidth: 1470, screenHeight: 924, deviceScaleFactor: 1, mobile: false });
  await send("Page.addScriptToEvaluateOnNewDocument", { source: "var frames = 0, hid = 0; { const f = CanvasRenderingContext2D.prototype, c = f.clearRect;"
    + " f.clearRect = function(...a) { frames += 1; return c.apply(this, a); };"
    + " const s = Storage.prototype, t = s.setItem; s.setItem = function(...a) { hid += document.hidden; return t.apply(this, a); }; }" });
  await send("Page.navigate", { url: `http://127.0.0.1:${server.address().port}/${query}` });
  await sleep(800);
  await send("Page.bringToFront");
  await shot("menu");
  await play();
  await shot("start");
  say(await run("frames > 9"), "it draws", await run("say.textContent"));
  say(await run("document.pointerLockElement === game"), "it holds the mouse", "no lock");
  const w0 = await world();
  await mouse("mouseMoved", 600, 400);
  await mouse("mouseMoved", 700, 640);
  const w1 = await world();
  say(w1.yaw !== w0.yaw && w1.pitch !== w0.pitch, "the mouse looks", JSON.stringify([w0, w1]));
  await key("w", "KeyW", 87, 500);
  const w2 = await world();
  say(w2.x !== w1.x || w2.z !== w1.z, "W walks", JSON.stringify([w1, w2]));
  await click(700, 640, "left");
  const w3 = await world();
  say(w3.bag === 1 && w3.cols > 0, "a click breaks a block into the bag", JSON.stringify(w3));
  await shot("broken");
  // away from the player's own feet, where nothing can be placed
  await mouse("mouseMoved", 700, 450);
  await click(700, 450, "left");
  const w4 = await world();
  await click(700, 450, "right");
  const w5 = await world();
  say(w4.bag === 2 && w5.bag === 1, "a right click places one", JSON.stringify([w4, w5]));
  await run("void (frames = 0)");
  await sleep(5000);
  console.log("frames a second: " + await run("frames") / 5);
  await run("document.exitPointerLock()");
  await key("Escape", "Escape", 27);
  await sleep(500);
  say(await run("say.textContent === 'Your world is saved.' && !document.querySelector('main').hidden"), "Esc saves and quits", await run("say.textContent"));
  const left = await read();
  await run("void (frames = 0)");
  await play();
  const back = await world();
  say(back.x === left.x && back.z === left.z && back.cols === left.cols && back.yaw === left.yaw, "the world is there again", JSON.stringify([left, back]));
  await shot("back");
  // the page's own saves: the seconds until `made` is so, or null
  const saved = async (limit, made) => {
    for (const from = Date.now(); Date.now() < from + limit * 1000; await sleep(50)) {
      if (await run(made)) {
        return (Date.now() - from) / 1000;
      }
    }
    return null;
  };
  await run("localStorage.clear()");
  say(await saved(12, "localStorage.length > 0") !== null, "it saves by itself", "nothing in 12 s");
  const { windowId } = await send("Browser.getWindowForTarget");
  await run("document.exitFullscreen()");
  await send("Browser.setWindowBounds", { windowId, bounds: { windowState: "minimized" } });
  const after = await saved(5, "hid > 0");
  say(after !== null, "it saves when it is hidden, in " + after + " s", "nothing in 5 s");
} finally {
  const gone = new Promise((r) => chrome.on("exit", r));
  chrome.kill("SIGKILL");
  await gone;
  rmSync(profile, { recursive: true, force: true, maxRetries: 9 });
  server.close();
}
process.exit(failed);
