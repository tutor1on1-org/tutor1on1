'use strict';

const fs = require('fs');
const http = require('http');
const path = require('path');
const zlib = require('zlib');

function readArgument(name) {
  const index = process.argv.indexOf(name);
  if (index < 0 || index + 1 >= process.argv.length) {
    throw new Error(`Missing required argument: ${name}`);
  }
  return process.argv[index + 1];
}

const root = path.resolve(readArgument('--root'));
const port = Number.parseInt(readArgument('--port'), 10);
if (!Number.isInteger(port) || port < 1 || port > 65535) {
  throw new Error(`Invalid port: ${port}`);
}

const contentTypes = new Map([
  ['.css', 'text/css; charset=utf-8'],
  ['.html', 'text/html; charset=utf-8'],
  ['.ico', 'image/x-icon'],
  ['.js', 'application/javascript; charset=utf-8'],
  ['.json', 'application/json; charset=utf-8'],
  ['.png', 'image/png'],
  ['.txt', 'text/plain; charset=utf-8'],
  ['.wasm', 'application/wasm'],
]);
const compressibleExtensions = new Set(['.css', '.js', '.json', '.wasm']);
const contentSecurityPolicy = [
  "default-src 'self'",
  "base-uri 'self'",
  "object-src 'none'",
  "frame-ancestors 'none'",
  "form-action 'self'",
  "script-src 'self' 'wasm-unsafe-eval'",
  "worker-src 'self' blob:",
  "connect-src 'self' https: wss:",
  "img-src 'self' data: blob:",
  "media-src 'self' data: blob:",
  "font-src 'self' data:",
  "style-src 'self' 'unsafe-inline'",
  "manifest-src 'self'",
].join('; ');

const server = http.createServer((request, response) => {
  if (request.method !== 'GET' && request.method !== 'HEAD') {
    response.writeHead(405, {Allow: 'GET, HEAD'});
    response.end();
    return;
  }

  let pathname;
  try {
    pathname = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
  } catch (_) {
    response.writeHead(400);
    response.end();
    return;
  }
  const relative = pathname.replace(/^\/+/, '') || 'index.html';
  const candidate = path.resolve(root, relative);
  const rootPrefix = root.endsWith(path.sep) ? root : `${root}${path.sep}`;
  if (candidate !== root && !candidate.startsWith(rootPrefix)) {
    response.writeHead(403);
    response.end();
    return;
  }

  let filePath = candidate;
  try {
    if (fs.statSync(filePath).isDirectory()) {
      filePath = path.join(filePath, 'index.html');
    }
  } catch (_) {
    response.writeHead(404);
    response.end();
    return;
  }

  let stat;
  try {
    stat = fs.statSync(filePath);
  } catch (_) {
    response.writeHead(404);
    response.end();
    return;
  }
  if (!stat.isFile()) {
    response.writeHead(404);
    response.end();
    return;
  }

  const extension = path.extname(filePath);
  const isVersionedAsset = pathname.split('/').includes('releases');
  const acceptsGzip = /(?:^|,)\s*gzip(?:\s*(?:;|,|$))/i.test(
    request.headers['accept-encoding'] || '',
  );
  const shouldCompress = acceptsGzip &&
    stat.size >= 1024 &&
    compressibleExtensions.has(extension);
  let body;
  if (shouldCompress) {
    body = zlib.gzipSync(fs.readFileSync(filePath), {level: 6});
  }
  const headers = {
    'Cache-Control': isVersionedAsset
      ? 'public, max-age=31536000, immutable'
      : 'no-cache, max-age=0, must-revalidate',
    'Content-Length': shouldCompress ? body.length : stat.size,
    'Content-Security-Policy': contentSecurityPolicy,
    'Content-Type': contentTypes.get(extension) ||
      'application/octet-stream',
    'Referrer-Policy': 'no-referrer',
    'X-Content-Type-Options': 'nosniff',
    'X-Frame-Options': 'DENY',
    'X-Permitted-Cross-Domain-Policies': 'none',
  };
  if (shouldCompress) {
    headers['Content-Encoding'] = 'gzip';
    headers.Vary = 'Accept-Encoding';
  }
  response.writeHead(200, headers);
  if (request.method === 'HEAD') {
    response.end();
    return;
  }
  if (shouldCompress) {
    response.end(body);
    return;
  }
  fs.createReadStream(filePath).pipe(response);
});

server.listen(port, '127.0.0.1', () => {
  process.stdout.write(`READY ${port}\n`);
});

for (const signal of ['SIGINT', 'SIGTERM']) {
  process.on(signal, () => server.close(() => process.exit(0)));
}
