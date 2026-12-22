// Issues typed data requests and verifies the signatures that come back.
//
//   POST /requests            (Bearer token)  { label, typedData, signer? } -> { id, url }
//   GET  /requests/:id                        -> { label, typedData, status }
//   POST /requests/:id        (from the app)  { address, signature } -> { valid: true, address }
//   GET  /requests/:id/result (Bearer token)  -> { status, address?, signature? }
import { randomBytes, timingSafeEqual, createHash } from 'node:crypto';
import http from 'node:http';
import { getAddress, hashTypedData, isAddress, verifyTypedData } from 'viem';

const MAX_BODY = 64 * 1024;
const KEEP_MS = 24 * 60 * 60_000;
const same = (a, b) => timingSafeEqual(createHash('sha256').update(a).digest(), createHash('sha256').update(b).digest());

class HttpError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}

async function readJSON(req) {
  let size = 0;
  const chunks = [];
  for await (const chunk of req) {
    if ((size += chunk.length) > MAX_BODY) throw new HttpError(413, 'Too large.');
    chunks.push(chunk);
  }
  try {
    const body = JSON.parse(Buffer.concat(chunks).toString('utf8'));
    if (body && typeof body === 'object') return body;
  } catch { /* fall through */ }
  throw new HttpError(400, 'Expected a JSON object.');
}

export function createApp({ token, publicURL, ttlMs = 15 * 60_000, now = Date.now }) {
  if (!token || token.length < 16) throw new Error('REQUEST_TOKEN must be at least 16 characters.');
  // In memory on purpose: swap this Map for your database.
  const requests = new Map();

  const authorise = (req) => {
    if (!same(req.headers.authorization ?? '', `Bearer ${token}`)) throw new HttpError(401, 'Not authorised.');
  };
  const find = (id) => {
    const found = requests.get(id);
    if (!found) throw new HttpError(404, 'No such request.');
    if (found.status === 'pending' && now() > found.expiresAt) found.status = 'expired';
    return found;
  };

  // Finished requests stay readable for a day, then go, so memory can't grow forever.
  const sweep = () => {
    for (const [id, r] of requests) if (now() > r.expiresAt + KEEP_MS) requests.delete(id);
  };

  async function route(req) {
    if (!URL.canParse(req.url, 'http://localhost')) throw new HttpError(400, 'Bad address.');
    const [, root, id, leaf, ...rest] = new URL(req.url, 'http://localhost').pathname.split('/');
    if (root !== 'requests' || rest.length) throw new HttpError(404, 'Not found.');

    if (!id && req.method === 'POST') {
      authorise(req);
      const { label = '', typedData, signer = null } = await readJSON(req);
      if (!typedData || typeof typedData !== 'object') throw new HttpError(400, 'typedData is required.');
      try {
        hashTypedData(typedData);
      } catch {
        // Better to tell the developer now than the person holding the card later.
        throw new HttpError(400, "typedData isn't valid EIP-712.");
      }
      if (signer !== null && !isAddress(signer)) throw new HttpError(400, 'signer must be an address.');
      sweep();
      const newId = randomBytes(16).toString('hex');
      requests.set(newId, {
        label: String(label).slice(0, 80), typedData, signer: signer && getAddress(signer),
        status: 'pending', expiresAt: now() + ttlMs,
      });
      return [201, { id: newId, url: `${publicURL}/requests/${newId}` }];
    }
    if (id && !leaf && req.method === 'GET') {
      const { label, typedData, status } = find(id);
      return [200, { label, typedData, status }];
    }
    if (id && leaf === 'result' && req.method === 'GET') {
      authorise(req);
      const { status, address, signature } = find(id);
      return [200, { status, address, signature }];
    }
    if (id && !leaf && req.method === 'POST') {
      const { address, signature } = await readJSON(req);
      const request = find(id);
      if (request.status !== 'pending') throw new HttpError(409, `This request is already ${request.status}.`);
      if (!isAddress(address ?? '') || typeof signature !== 'string' || !/^0x[0-9a-f]{130}$/i.test(signature)) {
        throw new HttpError(400, 'address and signature are required.');
      }
      if (request.signer && request.signer !== getAddress(address)) {
        throw new HttpError(403, 'This request is for another wallet.');
      }
      // Always verify against the data we issued, never against anything the client sends back.
      const valid = await verifyTypedData({ address, signature, ...request.typedData }).catch(() => false);
      if (!valid) throw new HttpError(422, "The signature doesn't match this request.");
      // Verification awaited, so check again before accepting: each request is used once.
      if (request.status !== 'pending') throw new HttpError(409, `This request is already ${request.status}.`);
      Object.assign(request, { status: 'approved', address: getAddress(address), signature });
      return [200, { valid: true, address: request.address }];
    }
    throw new HttpError(405, 'Not allowed.');
  }

  const server = http.createServer(async (req, res) => {
    let status = 500;
    let body = { error: 'Something went wrong.' };
    try {
      [status, body] = await route(req);
    } catch (err) {
      if (err instanceof HttpError) [status, body] = [err.status, { error: err.message }];
      else console.error(err);
    }
    res.writeHead(status, { 'content-type': 'application/json', 'cache-control': 'no-store' });
    res.end(JSON.stringify(body));
  });
  server.requestTimeout = 15_000;
  return server;
}
