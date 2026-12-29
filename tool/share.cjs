'use strict';

// Chạy từ thư mục có pubspec.yaml. Truyền hai Forwarded Address của VS Code theo thứ tự web, API.
// Ví dụ: node tool/share.cjs https://TEN-8000.asse.devtunnels.ms https://TEN-8787.asse.devtunnels.ms
// Dùng bộ cấu hình và máy chủ sẵn có của dự án BeeHome.
const {spawn, spawnSync} = require('node:child_process');
const {existsSync, readFileSync} = require('node:fs');
const {createServer} = require('node:net');
const {createInterface} = require('node:readline');
const path = require('node:path');
const {setTimeout: delay} = require('node:timers/promises');

const root = path.resolve(__dirname, '..');
const apiUrl = 'http://127.0.0.1:8787';
const webUrl = 'http://127.0.0.1:8000';
const windows = process.platform === 'win32';
const children = new Set();
let stopping = false;

function stop(code) {
  if (stopping) return;
  stopping = true;
  process.exitCode = code;
  for (const child of children) {
    if (!child.pid || child.exitCode !== null || child.signalCode) continue;
    if (windows) {
      // flutter.bat sinh thêm tiến trình Dart. Chỉ dừng cây của lần chạy này.
      const closed = spawnSync('taskkill.exe', ['/pid', String(child.pid), '/t', '/f'], {stdio: 'ignore', windowsHide: true});
      if (closed.error) child.kill();
    } else {
      child.kill('SIGTERM');
    }
  }
}

function start(label, command, args, options, isWeb = false) {
  const child = spawn(command, args, {cwd: root, ...options});
  children.add(child);
  child.once('error', e => {
    children.delete(child);
    if (!stopping) console.error('Không mở được ' + label + '. ' + e.message);
    stop(1);
  });
  child.once('exit', (code, signal) => {
    children.delete(child);
    if (stopping) return;
    if (isWeb && (code === 0 || signal === 'SIGINT')) {
      stop(0);
    } else {
      console.error(label + ' đã dừng. Xem thông báo phía trên.');
      stop(code || 1);
    }
  });
  return child;
}

async function checkPort(port) {
  const probe = createServer();
  await new Promise((resolve, reject) => {
    probe.once('error', e => reject(new Error(e.code === 'EADDRINUSE'
      ? 'Cổng ' + port + ' đang được dùng. Nếu BeeHome đang chạy, nhấn q hoặc Ctrl+C trong Terminal của phiên cũ rồi chạy lại.'
      : 'Không mở được cổng ' + port + ' (' + e.code + ').')));
    probe.listen(port, '127.0.0.1', () => probe.close(resolve));
  });
}

async function waitFor(url, matches) {
  while (!stopping) {
    try {
      const res = await fetch(url, {signal: AbortSignal.timeout(1500), redirect: 'error'});
      const body = await res.text();
      if (res.ok && matches(body, res)) return !stopping;
    } catch { /* Tiến trình vẫn đang khởi động. */ }
    if (!stopping) await delay(350);
  }
  return false;
}

function sharedOrigin(value, port) {
  const message = 'Dán nguyên Forwarded Address HTTPS ở dòng ' + port + ' của tab Ports.';
  let url;
  try {
    url = new URL(value);
  } catch {
    throw new Error(message);
  }
  // Chỉ chuyển phần origin đã kiểm tra cho cmd.exe và cho cấu hình CORS.
  if (url.protocol !== 'https:' || !/^[a-z0-9.-]+$/i.test(url.hostname) ||
      url.username || url.password || url.pathname !== '/' || url.search || url.hash) {
    throw new Error(message);
  }
  const portInHost = url.hostname.endsWith('.devtunnels.ms')
    ? url.hostname.match(/-(\d+)\./)
    : null;
  if (portInHost && Number(portInHost[1]) !== port) throw new Error(message);
  return url.origin;
}

async function main() {
  const inputs = process.argv.slice(2);
  if (inputs.length !== 2) {
    throw new Error('Cách chạy: node tool/share.cjs <link HTTPS cổng 8000> <link HTTPS cổng 8787>');
  }
  const publicWeb = sharedOrigin(inputs[0], 8000);
  const publicApi = sharedOrigin(inputs[1], 8787);
  if (publicWeb === publicApi) throw new Error('Hãy sao chép địa chỉ của cả hai dòng 8000 và 8787 trong tab Ports.');
  const allowedOrigins = [publicWeb, webUrl, 'http://localhost:8000'].join(',');

  const config = path.join(root, 'firebase.local.json');
  const server = path.join(root, 'functions', 'operations', 'server.cjs');
  if (!existsSync(path.join(root, 'pubspec.yaml')) || !existsSync(server)) {
    throw new Error('Kiểm tra tool/share.cjs trong thư mục tool và cấu trúc gốc của BeeHome.');
  }
  if (!existsSync(config)) throw new Error('Thiếu firebase.local.json trong thư mục dự án BeeHome.');
  let project;
  try {
    project = JSON.parse(readFileSync(config, 'utf8').replace(/^\uFEFF/, '')).FIREBASE_PROJECT_ID;
  } catch {
    throw new Error('Chưa đọc được firebase.local.json. Kiểm tra lại định dạng JSON của tệp.');
  }
  if (typeof project !== 'string' || !project.trim()) throw new Error('firebase.local.json thiếu FIREBASE_PROJECT_ID.');
  const candidates = process.env.BEE_BANK_FILE
    ? [path.resolve(root, process.env.BEE_BANK_FILE)]
    : [path.resolve(root, '..', 'BeeHome_SauGiuaKy', 'banks.local.json'), path.join(root, 'banks.local.json')];
  const banks = candidates.find(file => existsSync(file));
  if (!banks) throw new Error('Chưa tìm thấy banks.local.json. Giữ tệp trong BeeHome_SauGiuaKy cạnh thư mục dự án hoặc đặt BEE_BANK_FILE theo đường dẫn của nhóm.');

  await checkPort(8787);
  await checkPort(8000);
  if (stopping) return;
  console.log('Đang mở máy chủ BeeHome (' + project + ')…');
  start('Máy chủ BeeHome', process.execPath, [server, '--project=' + project, '--banks=' + banks], {
    stdio: ['ignore', 'inherit', 'inherit'],
    env: {...process.env, PORT: '8787', BEE_BIND: '127.0.0.1', BEE_WEB_ORIGINS: allowedOrigins},
  });
  const ready = await waitFor(apiUrl + '/health', body => {
    const health = JSON.parse(body);
    return health.project === project && health.ready === true;
  });
  if (!ready) return;

  console.log('API đã sẵn sàng. Đang biên dịch Flutter Web ở chế độ release…');
  const args = ['run', '--machine', '--release', '-d', 'web-server', '--web-hostname=127.0.0.1', '--web-port=8000',
    '--dart-define-from-file=firebase.local.json', '--dart-define=BEE_API_BASE=' + publicApi];
  const command = windows ? (process.env.ComSpec || 'cmd.exe') : 'flutter';
  const commandArgs = windows ? ['/d', '/c', 'flutter', ...args] : args;
  const flutter = start('Flutter Web', command, commandArgs, {stdio: ['pipe', 'pipe', 'inherit']}, true);
  const lines = createInterface({input: flutter.stdout, crlfDelay: Infinity});
  lines.on('line', line => {
    let events;
    try {
      events = JSON.parse(line);
    } catch {
      if (line.trim()) console.log(line);
      return;
    }
    if (!Array.isArray(events)) return;
    for (const event of events) {
      const params = event.params || {};
      if (event.event === 'app.log' && params.log) console.log(params.log);
      if (event.event === 'daemon.logMessage' && params.level === 'error') console.error(params.message);
      // Flutter có thể phục vụ index.html trước khi biên dịch xong main.dart.js.
      if (event.event === 'app.started') {
        console.log('\nBeeHome đã sẵn sàng trên máy tại ' + webUrl);
        console.log('Link giao diện để chia sẻ: ' + publicWeb);
        console.log('Link kiểm tra API: ' + publicApi + '/health');
        console.log('Giữ Terminal và VS Code đang mở. Nhấn Ctrl+C để dừng.');
      }
    }
  });
}

process.on('SIGINT', () => stop(0));
process.on('SIGTERM', () => stop(0));
main().catch(e => { console.error(e.message); stop(1); });
