/* Browser Service Worker for the ORIGINAL Godot Web export.
 * Only static Cloudflare Pages assets are used. No Pages Functions or R2.
 * The manifest is built with the original client on GitHub Actions.
 */
'use strict';

// Cache Storage is distinct from Godot save data (IndexedDB/localStorage).
// Cache immutable chunks plus the checksum-verified static shell of one build.
// Never cache a runtime profile or API response, or delete save databases.
const PARTS_CACHE = 'svv-game-chunks-v1';
const META_CACHE = 'svv-game-offline-metadata-v2';
const SHELL_PREFIX = 'svv-game-shell-v2-';
const MAX_SHELL_BYTES = 25 * 1024 * 1024;
const REQUIRED_SHELL = ['index.html', 'game.html', 'index.js', 'game-entry-guard.js', 'fullscreen-toggle.js'];
const MIN_FREE_AFTER_CHUNK = 64 * 1024 * 1024;
let cachePromise = null;
let cacheWritesDisabled = false;

const assetsURL = new URL('asset-map.json', self.registration.scope);
const readyURL = new URL('__svv_offline_ready__', self.registration.scope);

function safeShellName(name) {
  return typeof name === 'string' && (/^(?:index|game)\.html$/.test(name) ||
    /^(?:game-entry-guard|fullscreen-toggle)\.js$/.test(name) || name === 'ragnarok-loading.jpg' ||
    /^index(?:\.[A-Za-z0-9_-]+)*\.(?:js|png|ico|svg|webmanifest)$/.test(name));
}

function validateManifest(manifest) {
  if (!manifest || manifest.schema !== 1 || !/^[A-Za-z0-9_.-]{1,80}$/.test(manifest.version) ||
      !manifest.large_assets || typeof manifest.large_assets !== 'object' || Array.isArray(manifest.large_assets) ||
      !Object.keys(manifest.large_assets).length) throw new Error('Invalid game asset map');
  for (const [name, asset] of Object.entries(manifest.large_assets)) {
    if (!/^[A-Za-z0-9_.-]+$/.test(name) || name.includes('..') || !asset ||
        !Number.isSafeInteger(asset.size) || asset.size <= 0 || !Array.isArray(asset.parts) ||
        !asset.parts.length || asset.parts.length > 4096 || asset.parts.some(part =>
          !part || !Number.isSafeInteger(part.size) || part.size <= 0 || part.size > MAX_SHELL_BYTES ||
          typeof part.path !== 'string' ||
          !/^parts\/[a-f0-9]{7,64}\/[A-Za-z0-9_.-]+\/\d{4,}\.bin$/.test(part.path) ||
          part.path.split('/')[2] !== name) ||
        asset.parts.reduce((sum, part) => sum + part.size, 0) !== asset.size) {
      throw new Error('Invalid split game asset');
    }
  }
  // Legacy maps remain usable online, but cannot claim a coherent offline shell.
  if (manifest.static_assets !== undefined) {
    if (!Array.isArray(manifest.static_assets) || manifest.static_assets.length > 512) throw new Error('Invalid static asset map');
    const names = new Set();
    for (const entry of manifest.static_assets) {
      if (!entry || typeof entry.name !== 'string' || !/^[A-Za-z0-9_.-]+$/.test(entry.name) ||
          names.has(entry.name) || !Number.isSafeInteger(entry.size) || entry.size < 0 || entry.size > MAX_SHELL_BYTES ||
          !/^[a-f0-9]{64}$/.test(entry.sha256)) throw new Error('Invalid static game asset');
      names.add(entry.name);
    }
  }
  return manifest;
}

async function openCache(name) {
  try { return self.caches ? await self.caches.open(name) : null; }
  catch (_) { return null; }
}

async function readManifest(cache, key) {
  if (!cache) return null;
  try {
    const response = await cache.match(key);
    return response && response.ok ? validateManifest(await response.json()) : null;
  } catch (_) { return null; }
}

const manifestPromise = (async () => {
  try {
    const response = await fetch(assetsURL.href, { cache: 'no-store' });
    if (!response.ok) throw new Error('Missing game asset map');
    return validateManifest(await response.json());
  } catch (error) {
    const cache = await openCache(META_CACHE);
    // Prefer the most recent build whose shell AND every binary chunk finished.
    // A partial online update must not evict a fully downloaded offline build.
    const saved = await readManifest(cache, readyURL.href) || await readManifest(cache, assetsURL.href);
    if (saved) return saved;
    throw error;
  }
})();
manifestPromise.catch(() => {}); // An unavailable first install is handled by install/fetch.

function shellEntries(manifest) {
  const entries = (manifest.static_assets || []).filter(entry => safeShellName(entry.name));
  return REQUIRED_SHELL.every(name => entries.some(entry => entry.name === name)) ? entries : [];
}

async function putManifest(key, manifest) {
  const cache = await openCache(META_CACHE);
  if (!cache) return false;
  try { await cache.put(key, Response.json(manifest)); return true; }
  catch (_) { return false; } // Quota/privacy failure never blocks online play.
}

function cleanShellResponse(body, response, size) {
  // Pages canonicalizes /game.html -> /game (and /index.html -> /).
  // Navigation requests have redirect mode "manual": a fetched/cached
  // Response with redirected=true is rejected by Chromium as ERR_FAILED.
  // Return verified bytes as a fresh synthetic response with no redirect URL.
  const headers = new Headers(response.headers);
  headers.delete('content-encoding'); // fetch() already decoded these bytes.
  headers.set('content-length', String(size));
  return new Response(body, { status: 200, headers });
}

async function shellResponse(request, entry, manifest, allowFallback = true) {
  const url = new URL(entry.name, self.registration.scope).href;
  const cache = await openCache(SHELL_PREFIX + manifest.version);
  try {
    // Use an ordinary fetch rather than inheriting navigation's manual
    // redirect mode; only the manifest's same-origin shell URL is fetched.
    const response = await fetch(url, { cache: 'no-store', redirect: 'follow', credentials: 'same-origin' });
    if (!response.ok || response.status !== 200) throw new Error('Missing game shell');
    const bytes = await response.clone().arrayBuffer();
    if (bytes.byteLength !== entry.size) throw new Error('Game shell version mismatch');
    const digest = await crypto.subtle.digest('SHA-256', bytes);
    const signature = Array.from(new Uint8Array(digest), x => x.toString(16).padStart(2, '0')).join('');
    if (signature !== entry.sha256) throw new Error('Game shell checksum mismatch');
    const clean = cleanShellResponse(bytes, response, entry.size);
    if (cache) {
      try { await cache.put(url, clean.clone()); }
      catch (_) { /* Online response is still valid when local storage is full. */ }
    }
    return clean;
  } catch (error) {
    if (allowFallback && cache) {
      try {
        const saved = await cache.match(url);
        if (saved && saved.ok) return cleanShellResponse(saved.body, saved, entry.size);
      }
      catch (_) { /* Report unavailable shell below. */ }
    }
    throw error;
  }
}

async function primeShell(manifest) {
  const entries = shellEntries(manifest);
  if (!entries.length) return false;
  try {
    for (const entry of entries) await shellResponse(new URL(entry.name, self.registration.scope).href, entry, manifest);
    const cache = await openCache(SHELL_PREFIX + manifest.version);
    if (!cache) return false;
    for (const entry of entries) if (!await cache.match(new URL(entry.name, self.registration.scope).href)) return false;
    return await putManifest(assetsURL.href, manifest);
  } catch (_) { return false; }
}

async function markOfflineReady() {
  try {
    const manifest = await manifestPromise;
    const entries = shellEntries(manifest);
    const shell = entries.length && await openCache(SHELL_PREFIX + manifest.version);
    const parts = await openPartsCache();
    if (!shell || !parts) return;
    for (const entry of entries) if (!await shell.match(new URL(entry.name, self.registration.scope).href)) return;
    for (const asset of Object.values(manifest.large_assets)) {
      for (const part of asset.parts) if (!await parts.match(new URL(part.path, self.registration.scope).href)) return;
    }
    await putManifest(readyURL.href, manifest);
  } catch (_) { /* Offline readiness is best effort, never a startup blocker. */ }
}

function openPartsCache() {
  if (!self.caches) return Promise.resolve(null); // WebView/test fallback.
  if (!cachePromise) {
    cachePromise = self.caches.open(PARTS_CACHE).catch(() => null);
  }
  return cachePromise;
}

async function allowWritingChunk(size) {
  if (cacheWritesDisabled) return false;
  try {
    const storage = self.navigator && self.navigator.storage;
    if (!storage || typeof storage.estimate !== 'function') return true;
    const estimate = await storage.estimate();
    if (Number.isFinite(estimate.quota) && Number.isFinite(estimate.usage) &&
        estimate.quota - estimate.usage < size + MIN_FREE_AFTER_CHUNK) {
      cacheWritesDisabled = true;
      return false;
    }
  } catch (_) {
    // Private browsers may not expose storage estimates. Cache API catches
    // quota errors independently and never blocks normal online play.
  }
  return true;
}

async function getPartResponse(url, part, signal, writeCache) {
  const cache = await openPartsCache();
  if (cache) {
    try {
      const hit = await cache.match(url.href);
      if (hit && hit.ok) {
        const length = hit.headers.get('content-length');
        if (!length || Number(length) === part.size) {
          return { response: hit, cacheWrite: null };
        }
        await cache.delete(url.href); // Reject a clearly mismatched old part.
      }
    } catch (_) { /* A failed local read is not a failed game load. */ }
  }
  const response = await fetch(url.href, { cache: 'default', signal });
  let cacheWrite = null;
  if (writeCache && cache && response.ok && response.status === 200 &&
      await allowWritingChunk(part.size)) {
    // Write the clone while the original Response is streamed to Godot.
    // At most one 16 MiB part is in flight; never buffer the full 700+ MiB PCK.
    cacheWrite = cache.put(url.href, response.clone()).catch(() => {
      cacheWritesDisabled = true; // Quota/privacy failure: continue online.
    });
  }
  return { response, cacheWrite };
}

self.addEventListener('install', event => {
  event.waitUntil((async () => {
    const manifest = await manifestPromise;
    await primeShell(manifest);
    await markOfflineReady();
    await self.skipWaiting();
  })());
});
self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    await self.clients.claim();
    // Keep previous complete shells/chunks while a new download is partial.
    // Cache Storage may be evicted by the browser; never purge player saves.
  })());
});

function parseRange(header, size) {
  if (!header) return { start: 0, end: size - 1, status: 200 };
  const match = /^bytes=(\d+)-(\d*)$/.exec(header.trim());
  if (!match) return null;
  const start = Number(match[1]);
  const end = match[2] ? Number(match[2]) : size - 1;
  if (!Number.isSafeInteger(start) || !Number.isSafeInteger(end)
      || start < 0 || start >= size || end < start) return null;
  return { start, end: Math.min(end, size - 1), status: 206 };
}

function createPartStream(asset, start, end, writeCache = true) {
  const parts = asset.parts;
  let partIndex = 0;
  let partStart = 0;
  let partReader = null;
  let currentPart = null;
  let bytesRead = 0;
  let delivered = 0;
  let abortController = null;
  let cacheWrite = null;
  let cancelled = false;
  const expected = end - start + 1;

  async function pump(controller) {
      try {
        if (cancelled) return;
        if (delivered >= expected) {
          controller.close();
          return;
        }
        if (!partReader) {
          while (partIndex < parts.length && partStart + parts[partIndex].size <= start) {
            partStart += parts[partIndex].size;
            partIndex++;
          }
          if (partIndex >= parts.length) throw new Error('Incomplete split game asset');
          currentPart = parts[partIndex];
          bytesRead = 0;
          abortController = new AbortController();
          const pathURL = new URL(currentPart.path, self.registration.scope);
          // Content-addressed chunk URLs are immutable. Let the browser's
          // HTTP cache reuse downloads on reload where storage permits.
          const part = await getPartResponse(
            pathURL, currentPart, abortController.signal, writeCache
          );
          const response = part.response;
          cacheWrite = part.cacheWrite;
          if (!response.ok || !response.body) {
            throw new Error('Missing game chunk: ' + currentPart.path + ' (' + response.status + ')');
          }
          partReader = response.body.getReader();
        }
        const result = await partReader.read();
        if (result.done) {
          if (bytesRead !== currentPart.size) {
            throw new Error('Truncated game chunk: ' + currentPart.path);
          }
          if (cacheWrite) await cacheWrite;
          cacheWrite = null;
          partReader.releaseLock();
          partReader = null;
          abortController = null;
          partStart += currentPart.size;
          partIndex++;
          return pump(controller);
        }
        const data = result.value;
        if (!(data instanceof Uint8Array)) throw new Error('Invalid game chunk bytes');
        const chunkStart = partStart + bytesRead;
        bytesRead += data.byteLength;
        if (bytesRead > currentPart.size) throw new Error('Oversized game chunk');
        const chunkEnd = chunkStart + data.byteLength - 1;
        const sliceStart = Math.max(start, chunkStart);
        const sliceEnd = Math.min(end, chunkEnd);
        if (sliceStart <= sliceEnd) {
          const cropped = data.subarray(sliceStart - chunkStart, sliceEnd - chunkStart + 1);
          delivered += cropped.byteLength;
          if (delivered >= expected) {
            // A Content-Length consumer may cancel immediately after receiving
            // the final byte. Finish the clone's cache write and readiness
            // bookkeeping BEFORE exposing that byte, rather than after enqueue.
            if (cacheWrite) await cacheWrite;
            cacheWrite = null;
            if (cancelled) return;
            if (partReader) partReader.cancel().catch(() => {});
            if (abortController) abortController.abort();
            partReader = null;
            abortController = null;
            if (writeCache) await markOfflineReady();
            if (cancelled) return;
            controller.enqueue(cropped);
            controller.close();
          } else {
            controller.enqueue(cropped);
          }
        }
      } catch (error) {
        if (partReader) partReader.cancel().catch(() => {});
        if (abortController) abortController.abort();
        if (!cancelled) controller.error(error);
      }
  }
  return new ReadableStream({
    pull: pump,
    cancel() {
      cancelled = true;
      if (partReader) partReader.cancel().catch(() => {});
      if (abortController) abortController.abort();
    }
  });
}

self.addEventListener('fetch', event => {
  if (event.request.method !== 'GET') return;
  const url = new URL(event.request.url);
  const base = new URL(self.registration.scope);
  if (url.origin !== base.origin || !url.pathname.startsWith(base.pathname)) return;
  let filename = url.pathname.slice(base.pathname.length) || 'index.html';
  if (filename === 'game') filename = 'game.html';
  if (filename === 'index') filename = 'index.html';
  if (!/^[A-Za-z0-9_.-]+$/.test(filename)) return;

  event.respondWith((async () => {
    const manifest = await manifestPromise;
    if (filename === 'asset-map.json') return Response.json(manifest);
    const assets = manifest.large_assets;
    const asset = assets[filename];
    if (!asset) {
      const entry = shellEntries(manifest).find(item => item.name === filename);
      if (entry) return shellResponse(event.request, entry, manifest);
      return fetch(event.request);
    }
    const size = Number(asset.size);
    if (!Number.isSafeInteger(size) || size <= 0 || !Array.isArray(asset.parts)
        || asset.parts.some(p => !Number.isSafeInteger(p.size) || p.size <= 0)
        || asset.parts.reduce((n, p) => n + p.size, 0) !== size) {
      return new Response('Invalid game asset manifest', { status: 502 });
    }
    const range = parseRange(event.request.headers.get('Range'), size);
    if (!range) {
      return new Response(null, {
        status: 416,
        headers: { 'Content-Range': 'bytes */' + size, 'Accept-Ranges': 'bytes' }
      });
    }
    const headers = new Headers({
      'Content-Type': asset.type || 'application/octet-stream',
      'Content-Length': String(range.end - range.start + 1),
      'Cache-Control': 'no-store',
      'Accept-Ranges': 'bytes'
    });
    if (range.status === 206) {
      headers.set('Content-Range', 'bytes ' + range.start + '-' + range.end + '/' + size);
    }
    // Range requests may cancel early; only persist complete asset downloads.
    const fullAsset = range.start === 0 && range.end === size - 1;
    return new Response(createPartStream(asset, range.start, range.end, fullAsset), {
      status: range.status, headers
    });
  })().catch(() => new Response('Game is not available offline yet. Complete one online download, then retry.', {
    status: 503, headers: { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'no-store' }
  })));
});
