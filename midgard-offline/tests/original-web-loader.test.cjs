'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');

const worker = fs.readFileSync(
  path.resolve(__dirname, '../cloudflare/godot-split-sw.js'), 'utf8'
);

async function simulate(assetBytes, assetParts, extra = {}) {
  const handlers = {};
  const base = 'https://ragnarok.example/';
  const files = {};
  const cacheMemory = extra.cacheMemory || new Map();
  const cacheStores = extra.cacheStores || new Map([['svv-game-chunks-v1', cacheMemory]]);
  if (!cacheStores.has('svv-game-chunks-v1')) cacheStores.set('svv-game-chunks-v1', cacheMemory);
  const chunkTag = extra.chunkTag || 'abcdef0';
  const network = extra.network || { offline: false };
  assetParts.forEach((bytes, i) => {
    files[`parts/${chunkTag}/index.wasm/${String(i).padStart(4,'0')}.bin`] = bytes;
  });
  const manifest = {
    schema: 1, version: extra.version || 'abcdef0',
    large_assets: {
      'index.wasm': {
        name: 'index.wasm',
        size: assetBytes.length,
        type: 'application/wasm',
        parts: assetParts.map((part, i) => ({
          path: `parts/${chunkTag}/index.wasm/${String(i).padStart(4,'0')}.bin`,
          size: part.length
        }))
      }
    }
  };
  if (extra.staticFiles) {
    manifest.static_assets = Object.entries(extra.staticFiles).map(([name, value]) => {
      const bytes = Buffer.from(value);
      files[name] = bytes;
      return { name, size: bytes.length, sha256: createHash('sha256').update(bytes).digest('hex') };
    });
  }
  if (extra.mutateManifest) extra.mutateManifest(manifest);
  const fetches = [];
  const networkFetch = async (req, options = {}) => {
    const url = new URL(typeof req === 'string' ? req : req.href ?? req.url);
    fetches.push(url.pathname);
    if (network.offline) throw new TypeError('Network offline');
    const relative = url.pathname.slice(1) || 'index.html';
    if (relative === 'asset-map.json') return Response.json(manifest);
    if (Object.hasOwn(files, relative)) {
      const response = new Response(files[relative]);
      if (extra.prettyUrls && ['index.html', 'game.html'].includes(relative)) {
        if (req instanceof Request && req.redirect === 'manual' && options.redirect !== 'follow') {
          Object.defineProperties(response, { status: { value: 0 }, ok: { value: false }, type: { value: 'opaqueredirect' } });
        } else {
          Object.defineProperties(response, {
            redirected: { value: true },
            url: { value: base + (relative === 'game.html' ? 'game' : '') }
          });
          // Edge sends decoded bytes while retaining the HTTP encoding header.
          response.headers.set('content-encoding', 'br');
        }
      }
      return response;
    }
    return new Response('Not found', { status: 404 });
  };
  const self = {
    caches: extra.enableCache ? {
      async open(name) {
        if (!cacheStores.has(name)) cacheStores.set(name, new Map());
        const memory = cacheStores.get(name);
        return {
          async match(uri) {
            const value = memory.get(typeof uri === 'string' ? uri : uri.url);
            if (!value) return undefined;
            const response = new Response(value.bytes || value, value.options);
            if (value.redirected) Object.defineProperty(response, 'redirected', { value: true });
            return response;
          },
          async put(uri, response) {
            if (extra.failCachePut) throw new Error('Simulated cache quota exhaustion');
            const bytes = await response.arrayBuffer();
            if (name === 'svv-game-chunks-v1' && extra.chunkCacheDelayMs) {
              await new Promise(resolve => setTimeout(resolve, extra.chunkCacheDelayMs));
            }
            memory.set(typeof uri === 'string' ? uri : uri.url, {
              bytes: new Uint8Array(bytes), options: { status: response.status, headers: [...response.headers] },
              redirected: response.redirected
            });
          },
          async delete(uri) { return memory.delete(typeof uri === 'string' ? uri : uri.url); },
          async keys() { return [...memory.keys()].map(x => new Request(x)); }
        };
      }
    } : undefined,
    navigator: extra.storageEstimate ? { storage: { estimate: extra.storageEstimate } } : undefined,
    registration: { scope: base },
    addEventListener(type, cb) { handlers[type] = cb; },
    skipWaiting: async () => {},
    clients: { claim: async () => {} }
  };
  // Run with the actual Node Web Streams realm; vm cross-realm Response
  // streams can remain pending even though the worker byte logic is correct.
  new Function('self', 'fetch', worker)(self, networkFetch);
  async function request(resource, headers = {}, navigation = false) {
    let promise;
    const request = new Request(base + resource, { headers, redirect: navigation ? 'manual' : 'follow' });
    if (navigation) Object.defineProperty(request, 'mode', { value: 'navigate' });
    handlers.fetch({
      request,
      respondWith(value) { promise = value; }
    });
    if (!promise) return null;
    const value = await Promise.race([promise, new Promise((_, reject) => setTimeout(() => reject(new Error('Service Worker request promise never settled')), 2500))]);
    if (navigation && value.redirected) throw new TypeError('ERR_FAILED: redirected response for manual navigation');
    return value;
  }
  async function lifecycle(type) {
    let completion;
    handlers[type]({ waitUntil(value) { completion = value; } });
    await completion;
  }
  return { manifest, files, request, lifecycle, fetches, cacheMemory, cacheStores, network, ...extra };
}

test('original wasm bytes are streamed in the exact order from Pages parts', async () => {
  const expected = Uint8Array.from({ length: 101 }, (_, i) => i);
  const chunks = [expected.slice(0, 16), expected.slice(16, 44), expected.slice(44)];
  const app = await simulate(expected, chunks);
  const response = await app.request('index.wasm');
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('content-type'), 'application/wasm');
  assert.equal(Number(response.headers.get('content-length')), expected.length);
  const bytes = await Promise.race([response.arrayBuffer(), new Promise((_, reject) => setTimeout(() => reject(new Error('Service Worker response body never completed')), 2500))]);
  assert.deepEqual(Buffer.from(bytes), Buffer.from(expected));
  assert.equal(app.fetches.filter(x => x.includes('/parts/')).length, 3);
});

test('byte ranges do not silently corrupt resumed downloads', async () => {
  const expected = Uint8Array.from({ length: 50 }, (_, i) => 255 - i);
  const app = await simulate(expected, [expected.slice(0, 12), expected.slice(12, 30), expected.slice(30)]);
  const range = await app.request('index.wasm', { Range: 'bytes=17-38' });
  assert.equal(range.status, 206);
  assert.equal(range.headers.get('content-range'), 'bytes 17-38/50');
  assert.deepEqual(Buffer.from(await range.arrayBuffer()), Buffer.from(expected.slice(17, 39)));
  const invalid = await app.request('index.wasm', { Range: 'bytes=99-' });
  assert.equal(invalid.status, 416);
});

test('missing parts reject the stream instead of yielding a partial game', async () => {
  const expected = Uint8Array.from({ length: 30 }, (_, i) => i);
  const app = await simulate(expected, [expected.slice(0, 10), expected.slice(10)]);
  delete app.files['parts/abcdef0/index.wasm/0001.bin'];
  const response = await app.request('index.wasm');
  await assert.rejects(response.arrayBuffer());
});

test('ordinary Godot JS is not replaced by the split loader', async () => {
  const bytes = new Uint8Array([1]);
  const app = await simulate(bytes, [bytes]);
  const response = await app.request('index.js');
  assert.equal(response.status, 404);
  assert.equal(app.fetches.filter(x => x.includes('/parts/')).length, 0);
});


test('shared or refreshed game.html is redirected to the bootstrap', () => {
  const vm = require('node:vm');
  const guard = fs.readFileSync(path.resolve(__dirname, '../cloudflare/game-entry-guard.js'), 'utf8');
  const run = (hasHandoff, controlled) => {
    const redirects = [];
    const store = new Map(hasHandoff ? [['svv-web-handoff', 'abcdef0']] : []);
    const context = {
      URL, location: {
        href: 'https://ragnarok.example/game.html',
        replace(url) { redirects.push(url.href); }
      },
      navigator: { serviceWorker: { controller: controlled ? {} : null } },
      sessionStorage: {
        getItem(key) { return store.get(key) ?? null; },
        removeItem(key) { store.delete(key); }
      }
    };
    vm.runInNewContext(guard, context);
    return { redirects, remaining: store.size };
  };
  assert.equal(run(false, true).redirects[0], 'https://ragnarok.example/?entry=game');
  assert.equal(run(true, false).redirects[0], 'https://ragnarok.example/?entry=game');
  const launched = run(true, true);
  assert.deepEqual(launched.redirects, []);
  assert.equal(launched.remaining, 0, 'handoff must be consumed on first launch');
});

test('mobile fullscreen requests landscape and supports manual rotation fallback', async () => {
  const vm = require('node:vm');
  const code = fs.readFileSync(path.resolve(__dirname, '../cloudflare/fullscreen-toggle.js'), 'utf8');
  const created = [];
  const calls = [];
  function element() {
    return {
      style: {}, handlers: {},
      setAttribute() {},
      addEventListener(name, handler) { this.handlers[name] = handler; }
    };
  }
  const canvas = { inert: false, focus() { calls.push("canvas focus"); } };
  let coarse = true;
  const doc = {
    readyState: 'complete', fullscreenElement: null, handlers: {},
    getElementById(id) { return id === "canvas" ? canvas : null; },
    createElement() { const node = element(); created.push(node); return node; },
    addEventListener(name, handler) { this.handlers[name] = handler; },
    body: { appendChild() {} },
    documentElement: {
      async requestFullscreen() { doc.fullscreenElement = doc.documentElement; },
    },
    async exitFullscreen() { doc.fullscreenElement = null; },
  };
  const win = {
    innerWidth: 390, innerHeight: 830, handlers: {},
    navigator: { userAgent: 'Android Mobile', platform: 'Linux', maxTouchPoints: 5 },
    matchMedia() { return { matches: coarse }; },
    addEventListener(name, cb) { this.handlers[name] = cb; }
  };
  const orientation = {
    async lock(value) { calls.push(value); },
    unlock() { calls.push('unlock'); },
    addEventListener() {}
  };
  vm.runInNewContext(code, { document: doc, window: win, screen: { orientation }, console });
  const button = created.find(x => x.id === 'svv-fullscreen');
  const hint = created.find(x => x.id === 'svv-landscape-hint');
  assert.ok(button && hint);
  assert.match(button.innerHTML, /<svg/);
  assert.equal(button.style.right, '12px');
  assert.equal(hint.style.display, 'grid', 'the rotate gate is visible from first paint');
  assert.equal(canvas.inert, true, 'portrait blocks game canvas input');
  win._svvSetFullscreenMenu(false);
  assert.equal(button.style.display, 'block', 'character selection can enter fullscreen');
  const event = { preventDefault() {}, stopPropagation() {} };
  await button.handlers.click(event);
  assert.deepEqual(calls, ['landscape']);
  assert.equal(hint.style.display, 'grid', 'portrait remains visible until device rotates');
  win.innerWidth = 830; win.innerHeight = 390;
  win.handlers.resize();
  assert.equal(hint.style.display, 'none');
  assert.equal(canvas.inert, false);
  assert.equal(button.style.display, 'none', 'fullscreen play has no floating control');
  await button.handlers.click(event);
  assert.deepEqual(calls, ['landscape', 'canvas focus', 'unlock']);
  win.innerWidth = 390; win.innerHeight = 830;
  win.navigator = { userAgent: 'Windows NT', platform: 'Win32', maxTouchPoints: 5 };
  win.handlers.resize();
  assert.equal(hint.style.display, 'none', 'a touchscreen PC is not gated by window shape');
  assert.equal(canvas.inert, false);
});

test('bootstrap has bounded worker startup and a non-save-deleting recovery action', () => {
  const bootstrap = fs.readFileSync(path.resolve(__dirname, '../cloudflare/pages-bootstrap.html'), 'utf8');
  assert.match(bootstrap, /svv-web-handoff/);
  assert.match(bootstrap, /Làm mới trình tải/);
  assert.match(bootstrap, /registration\.unregister\(\)/);
  assert.match(bootstrap, /navigator\.serviceWorker\.controller/);
  assert.match(bootstrap, /timeout\(registration\.update\(\), 12000/);
});


test('first full game load saves immutable chunks and second load needs zero chunk downloads', async () => {
  const expected = Uint8Array.from({ length: 101 }, (_, i) => i);
  const chunks = [expected.slice(0, 16), expected.slice(16, 44), expected.slice(44)];
  const memory = new Map();
  const cold = await simulate(expected, chunks, { enableCache: true, cacheMemory: memory });
  const first = await cold.request('index.wasm');
  assert.deepEqual(Buffer.from(await first.arrayBuffer()), Buffer.from(expected));
  assert.equal(cold.fetches.filter(x => x.startsWith('/parts/')).length, 3);
  assert.equal(memory.size, 3, 'all successful chunks should be persisted after the first load');

  const warm = await simulate(expected, chunks, { enableCache: true, cacheMemory: memory });
  const second = await warm.request('index.wasm');
  assert.deepEqual(Buffer.from(await second.arrayBuffer()), Buffer.from(expected));
  assert.equal(warm.fetches.filter(x => x.startsWith('/parts/')).length, 0,
    'a refresh should read PCK/WASM parts locally, not fetch them again');

  const range = await warm.request('index.wasm', { Range: 'bytes=9-22' });
  assert.deepEqual(Buffer.from(await range.arrayBuffer()), Buffer.from(expected.slice(9, 23)));
  assert.equal(warm.fetches.filter(x => x.startsWith('/parts/')).length, 0);
});

test('cache write errors do not stop gameplay or corrupt normal network downloads', async () => {
  const expected = Uint8Array.from({ length: 33 }, (_, i) => i);
  const app = await simulate(expected, [expected.slice(0, 17), expected.slice(17)], {
    enableCache: true, failCachePut: true
  });
  const response = await app.request('index.wasm');
  assert.deepEqual(Buffer.from(await response.arrayBuffer()), Buffer.from(expected));
  assert.equal(app.cacheMemory.size, 0);
});

const completeShell = version => ({
  'index.html': `<html>bootstrap ${version}</html>`,
  'game.html': `<html>Godot ${version}</html>`,
  'index.js': `/* genuine Godot runtime ${version} */`,
  'game-entry-guard.js': `/* entry guard ${version} */`,
  'fullscreen-toggle.js': `/* fullscreen ${version} */`,
  'ragnarok-loading.jpg': `loading picture ${version}`,
});

test('quota reserve prevents incomplete cache from claiming readiness while streaming all online bytes', async () => {
  const bytes = Uint8Array.from({ length: 48 }, (_, i) => i);
  const reserve = 64 * 1024 * 1024;
  const stores = new Map();
  // Mock storage accounting deterministically: the first 16-byte chunk fits,
  // but the next would cross the 64 MiB save/storage reserve.
  const app = await simulate(bytes, [bytes.slice(0, 16), bytes.slice(16, 32), bytes.slice(32)], {
    enableCache: true, staticFiles: completeShell('quota-reserve'), cacheStores: stores,
    storageEstimate: async () => {
      const cachedParts = stores.get('svv-game-chunks-v1')?.size || 0;
      return { quota: reserve + 24, usage: cachedParts * 16 };
    }
  });
  await app.lifecycle('install');
  const result = await app.request('index.wasm');
  assert.equal(result.status, 200);
  assert.deepEqual(Buffer.from(await result.arrayBuffer()), Buffer.from(bytes));
  assert.equal(app.cacheMemory.size, 1, 'reserve must stop further chunk caching');
  const metadata = stores.get('svv-game-offline-metadata-v2');
  assert.equal(metadata.has('https://ragnarok.example/__svv_offline_ready__'), false,
    'partial cache must never claim offline readiness');

  // A fresh worker with sufficient capacity reuses the existing part and
  // completes the download; it does not delete caches or save data.
  const restored = await simulate(bytes, [bytes.slice(0, 16), bytes.slice(16, 32), bytes.slice(32)], {
    enableCache: true, staticFiles: completeShell('quota-reserve'), cacheStores: stores,
    storageEstimate: async () => ({ quota: reserve + 1024, usage: 16 })
  });
  await restored.lifecycle('install');
  assert.deepEqual(Buffer.from(await (await restored.request('index.wasm')).arrayBuffer()), Buffer.from(bytes));
  assert.equal(stores.get('svv-game-chunks-v1').size, 3);
  assert.equal(restored.fetches.filter(x => x.startsWith('/parts/')).length, 2);
  assert.equal(JSON.parse(Buffer.from(metadata.get('https://ragnarok.example/__svv_offline_ready__').bytes).toString()).version,
    restored.manifest.version);
  restored.network.offline = true;
  assert.deepEqual(Buffer.from(await (await restored.request('index.wasm')).arrayBuffer()), Buffer.from(bytes));
});

test('Pages pretty-URL redirects are safe for manual browser navigation with no warm cache', async () => {
  const bytes = Uint8Array.of(1, 2, 3);
  const shell = completeShell('pretty');
  const app = await simulate(bytes, [bytes], { staticFiles: shell, prettyUrls: true });
  for (const route of ['game.html', 'game', 'index.html', '']) {
    const response = await app.request(route, {}, true);
    assert.equal(response.status, 200, route);
    assert.equal(response.redirected, false, route);
    assert.equal(response.headers.has('content-encoding'), false, 'decoded bytes must not be labelled compressed');
    assert.equal(await response.text(), route.startsWith('game') ? shell['game.html'] : shell['index.html']);
  }
});

test('an old cached redirected game response is normalized on offline navigation without touching save storage', async () => {
  const bytes = Uint8Array.of(7, 8);
  const shell = completeShell('cached-pretty');
  const stores = new Map();
  const network = { offline: false };
  const app = await simulate(bytes, [bytes], { staticFiles: shell, prettyUrls: true, enableCache: true, cacheStores: stores, network });
  await app.lifecycle('install');
  const cache = stores.get('svv-game-shell-v2-' + app.manifest.version);
  const prior = cache.get('https://ragnarok.example/game.html');
  prior.redirected = true; // Cache API preserves redirect state from a prior worker.
  prior.options.headers.push(['content-encoding', 'br']);
  network.offline = true;
  for (const route of ['game.html', 'game']) {
    const response = await app.request(route, {}, true);
    assert.equal(response.status, 200);
    assert.equal(response.redirected, false);
    assert.equal(response.headers.has('content-encoding'), false);
    assert.equal(await response.text(), shell['game.html']);
  }
  assert.deepEqual([...stores.keys()].sort(), ['svv-game-chunks-v1', 'svv-game-offline-metadata-v2', 'svv-game-shell-v2-' + app.manifest.version].sort());
});

test('the complete cache marker exists before a Content-Length consumer can cancel after its final byte', async () => {
  const bytes = Uint8Array.from({ length: 64 }, (_, i) => i);
  const app = await simulate(bytes, [bytes.slice(0, 19), bytes.slice(19)], {
    enableCache: true, staticFiles: completeShell('ready'), chunkCacheDelayMs: 30
  });
  await app.lifecycle('install');
  const response = await app.request('index.wasm');
  const reader = response.body.getReader();
  let received = 0;
  while (received < bytes.length) {
    const value = await reader.read();
    assert.equal(value.done, false);
    received += value.value.byteLength;
  }
  assert.equal(received, bytes.length);
  const metadata = app.cacheStores.get('svv-game-offline-metadata-v2');
  const ready = metadata.get('https://ragnarok.example/__svv_offline_ready__');
  assert.ok(ready, 'complete cache marker must exist before last byte is exposed');
  assert.equal(JSON.parse(Buffer.from(ready.bytes).toString()).version, app.manifest.version);
  await reader.cancel();
  app.network.offline = true;
  assert.deepEqual(Buffer.from(await (await app.request('index.wasm')).arrayBuffer()), Buffer.from(bytes));
});

test('a restarted worker loads verified manifest, HTML, JS and all binary parts with network offline', async () => {
  const expected = Uint8Array.from({ length: 47 }, (_, i) => i);
  const chunks = [expected.slice(0, 18), expected.slice(18)];
  const stores = new Map();
  const shell = completeShell('first');
  const cold = await simulate(expected, chunks, { enableCache: true, cacheStores: stores, staticFiles: shell });
  await cold.lifecycle('install');
  await cold.lifecycle('activate');
  assert.deepEqual(Buffer.from(await (await cold.request('index.wasm')).arrayBuffer()), Buffer.from(expected));

  const restarted = await simulate(expected, chunks, {
    enableCache: true, cacheStores: stores, staticFiles: shell, network: { offline: true }
  });
  // No surviving global Promise from the first worker: it must load its saved manifest.
  await restarted.lifecycle('install');
  await restarted.lifecycle('activate');
  assert.equal((await (await restarted.request('asset-map.json')).json()).version, 'abcdef0');
  assert.equal(await (await restarted.request('')).text(), shell['index.html']);
  assert.equal(await (await restarted.request('game.html?from=refresh')).text(), shell['game.html']);
  assert.equal(await (await restarted.request('index.js')).text(), shell['index.js']);
  assert.deepEqual(Buffer.from(await (await restarted.request('index.wasm')).arrayBuffer()), Buffer.from(expected));
  assert.equal(restarted.fetches.filter(x => x.startsWith('/parts/')).length, 0);
});

test('a partial update keeps the last complete offline build coherent and leaves saves and other caches untouched', async () => {
  const oldBytes = new Uint8Array([1, 2, 3, 4]);
  const stores = new Map([['unrelated-cache', new Map([['https://ragnarok.example/keep', new Uint8Array([9])]])]]);
  const save = { indexedDB: 'player-save-untouched', localStorage: 'export-profile-untouched' };
  const before = structuredClone(save);
  const first = await simulate(oldBytes, [oldBytes], {
    enableCache: true, cacheStores: stores, staticFiles: completeShell('old')
  });
  await first.lifecycle('install');
  await (await first.request('index.wasm')).arrayBuffer();
  const updated = await simulate(new Uint8Array([8, 8, 8]), [new Uint8Array([8, 8, 8])], {
    enableCache: true, cacheStores: stores, staticFiles: completeShell('new'), version: 'abcdef1', chunkTag: 'abcdef1'
  });
  await updated.lifecycle('install');
  await updated.lifecycle('activate'); // Deliberately never download its new binary.

  const offline = await simulate(oldBytes, [oldBytes], {
    enableCache: true, cacheStores: stores, network: { offline: true }
  });
  assert.equal((await (await offline.request('asset-map.json')).json()).version, 'abcdef0');
  assert.equal(await (await offline.request('game.html')).text(), completeShell('old')['game.html']);
  assert.equal(await (await offline.request('index.js')).text(), completeShell('old')['index.js']);
  assert.deepEqual(Buffer.from(await (await offline.request('index.wasm')).arrayBuffer()), Buffer.from(oldBytes));
  assert.ok(stores.get('unrelated-cache').has('https://ragnarok.example/keep'));
  assert.deepEqual(save, before);
  assert.doesNotMatch(worker, /\b(?:indexedDB|localStorage)\s*[.\[]|deleteDatabase\s*\(|caches\.delete\(/);
});

test('static checksum mismatch falls back only to the same build and API responses are never cached', async () => {
  const bytes = new Uint8Array([5]);
  const shell = completeShell('verified');
  const app = await simulate(bytes, [bytes], { enableCache: true, staticFiles: shell });
  await app.lifecycle('install');
  app.files['index.js'] = Buffer.from('unrelated runtime from a newer or corrupt deployment');
  assert.equal(await (await app.request('index.js')).text(), shell['index.js']);
  await app.request('profile.json');
  await app.request('api/status');
  assert.equal([...app.cacheStores.values()].some(cache => [...cache.keys()].some(key => /profile\.json|api\/status/.test(key))), false);
});

test('manifest paths cannot fetch an external origin and an unavailable first offline install is explicit', async () => {
  const bytes = new Uint8Array([1]);
  const poisoned = await simulate(bytes, [bytes], {
    mutateManifest: manifest => { manifest.large_assets['index.wasm'].parts[0].path = 'https://other.example/part.bin'; }
  });
  assert.equal((await poisoned.request('index.wasm')).status, 503);
  assert.equal(poisoned.fetches.some(url => url.includes('other.example')), false);
  const firstOffline = await simulate(bytes, [bytes], { enableCache: true, network: { offline: true } });
  assert.equal((await firstOffline.request('game.html')).status, 503);
});

test('shell cache quota failure never blocks a verified online runtime or streaming gameplay', async () => {
  const bytes = new Uint8Array([3, 6, 9]);
  const shell = completeShell('online');
  const app = await simulate(bytes, [bytes], { enableCache: true, staticFiles: shell, failCachePut: true });
  await app.lifecycle('install');
  assert.equal(await (await app.request('index.js')).text(), shell['index.js']);
  assert.deepEqual(Buffer.from(await (await app.request('index.wasm')).arrayBuffer()), Buffer.from(bytes));
});
