const { getDefaultConfig } = require('expo/metro-config');
const { isIPv4 } = require('node:net');
const { createDevApiProxy } = require('./scripts/dev-api-proxy.cjs');
const { renderGoLaunchPage } = require('./scripts/serve-go-link.cjs');

const config = getDefaultConfig(__dirname);
// Keep native QA and exports within the memory available on a developer laptop.
config.maxWorkers = 2;
const proxy = process.env.BLUESTEPS_DEV_API_PROXY === '1' ? createDevApiProxy() : null;
const lan = process.env.REACT_NATIVE_PACKAGER_HOSTNAME;
const goPage = isIPv4(lan) ? renderGoLaunchPage(`exp://${lan}:8081`) : null;
config.server.enhanceMiddleware = (metro) => (request, response, next) => {
  const [pathname, query] = request.url.split('?', 2);
  if (goPage && request.method === 'GET' && pathname === '/__bluesteps_go') {
    response.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' });
    return response.end(goPage);
  }
  if (request.method === 'GET' && request.headers.accept?.includes('multipart/mixed')) {
    if (pathname.endsWith('.bundle') && new URLSearchParams(query).get('platform') === 'android') {
      // Android's multipart bundle download can lose bytes for large bundles on Windows.
      request.headers.accept = 'application/javascript';
    }
  }
  if (proxy) return proxy(request, response, () => metro(request, response, next));
  return metro(request, response, next);
};
module.exports = config;
