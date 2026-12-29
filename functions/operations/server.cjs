'use strict';
const http = require('node:http');
const fs = require('node:fs');
const {initializeApp} = require('firebase-admin/app');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore} = require('firebase-admin/firestore');
const {createService} = require('./service.cjs');
const {requireThat: check} = require('./domain.cjs');
const arg = name => process.argv.find(s => s.startsWith('--' + name + '='))?.slice(name.length + 3);
const projectId = arg('project') || process.env.GOOGLE_CLOUD_PROJECT;
if (!projectId)
  throw new Error('Truyền --project=ID_FIREBASE khi chạy.');
const bankFile = arg('banks') || process.env.BEE_BANK_FILE;
const banks = bankFile ? JSON.parse(fs.readFileSync(bankFile, 'utf8')) : [];
for (const b of banks)
  check(typeof b.holder === 'string' && /^\d{5,30}$/.test(b.number) && /^\d{6}$/.test(b.bin) && b.route.includes(b.bin) && b.route.includes(b.number), 'Kiểm tra tệp tài khoản ngân hàng.');
initializeApp({ projectId });
const db = getFirestore();
const service = createService(db, banks);
const port = Number(process.env.PORT || 8787);
const origins = new Set((process.env.BEE_WEB_ORIGINS || 'http://127.0.0.1:8000,http://localhost:8000').split(',').map(x => x.trim()));
const server = http.createServer(async (req, res) => {
  const origin = req.headers.origin;
  res.setHeader('Cache-Control', 'no-store');
  res.setHeader('Vary', 'Origin');
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  try {
    check(!origin || origins.has(origin), 'Địa chỉ web chưa được cấu hình cho máy chủ.', 403);
    if (origin)
      res.setHeader('Access-Control-Allow-Origin', origin);
    res.setHeader('Access-Control-Allow-Headers', 'Authorization, Content-Type');
    res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
    if (req.method === 'OPTIONS') {
      res.writeHead(204);
      return res.end();
    }
    if (req.method === 'GET' && req.url === '/health')
      return res.end(JSON.stringify({
        project: projectId,
        ready: true
      }));
    check(req.method === 'POST' && /^\/api\/[a-zA-Z]+$/.test(req.url ?? ''), 'Đường dẫn không hợp lệ.', 404);
    const bearer = /^Bearer (.+)$/.exec(req.headers.authorization ?? '');
    check(bearer, 'Cần đăng nhập BeeHome.', 401);
    let token;
    try {
      token = await getAuth().verifyIdToken(bearer[1]);
    } catch {
      check(false, 'Phiên đăng nhập không hợp lệ.', 401);
    }
    const chunks = [];
    let n = 0;
    for await (const part of req) {
      n += part.length;
      check(n < 1100000, 'Yêu cầu quá lớn.', 413);
      chunks.push(part);
    }
    let input;
    try {
      input = JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}');
    } catch {
      check(false, 'JSON không hợp lệ.', 400);
    }
    check(input && typeof input === 'object' && !Array.isArray(input), 'Dữ liệu không hợp lệ.', 400);
    const result = await service.call(token, req.url.slice(5), input);
    res.end(JSON.stringify(result));
  } catch (e) {
    const status = e.status ?? 500;
    if (status === 500)
      console.error('BeeHome API', req.url, e.code ?? e.name);
    res.writeHead(status);
    res.end(JSON.stringify({ error: status === 500 ? 'Máy chủ chưa xử lý được. Kiểm tra kết nối Firestore và quyền của máy chủ.' : e.message }));
  }
});
const pollMs = 30000;
let restored = false;
async function checkOrders() {
  let next;
  try {
    if (!restored) {
      await service.restoreExpiries();
      restored = true;
    }
  } catch (e) {
    console.error('BeeHome restoreExpiries', e.code ?? e.name);
  }
  try {
    next = await service.sweep(pollMs);
  } catch (e) {
    console.error('BeeHome sweep', e.code ?? e.name);
  }
  const wait = next == null ? pollMs : Math.max(1, Math.min(pollMs, next - Date.now()));
  setTimeout(checkOrders, wait).unref();
}

async function sendNotices() {
  try {
    await service.dispatch();
  } catch (e) {
    console.error('BeeHome dispatch', e.code ?? e.name);
  }
  setTimeout(sendNotices, pollMs).unref();
}
async function start() {
  try {
    await db.collection('services').limit(1).get();
  } catch (e) {
    console.error('Chưa đọc được Firestore của ' + projectId + '. Kiểm tra Internet, project và quyền. Trên máy phát triển có thể đăng nhập bằng gcloud auth application-default login. Mã: ' + (e.code ?? e.name));
    process.exitCode = 1;
    return;
  }
  server.listen(port, process.env.BEE_BIND || '127.0.0.1', () => {
    console.log('BeeHome \xB7 ' + projectId + ' \xB7 port ' + server.address().port + ' \xB7 ' + banks.length + ' tài khoản nhận.');
    void checkOrders();
    void sendNotices();
  });
}
start();
