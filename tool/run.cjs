'use strict';

// Từ thư mục có pubspec.yaml, chạy node tool/run.cjs.
const {spawn, spawnSync} = require('node:child_process');
const {existsSync, readFileSync} = require('node:fs');
const {createServer} = require('node:net');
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
}

async function checkPort(port) {
  const probe = createServer();
  await new Promise((resolve, reject) => {
    probe.once('error', e => reject(new Error(e.code === 'EADDRINUSE'
      ? 'Cổng ' + port + ' đang được dùng. Nếu BeeHome đang chạy, mở ' + webUrl + ' hoặc dừng phiên cũ trước khi chạy lại.'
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

async function main() {
  const config = path.join(root, 'firebase.local.json');
  const server = path.join(root, 'functions', 'operations', 'server.cjs');
  if (!existsSync(path.join(root, 'pubspec.yaml')) || !existsSync(server)) {
    throw new Error('Kiểm tra tool/run.cjs trong thư mục tool và cấu trúc gốc của BeeHome.');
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
    env: {...process.env, PORT: '8787', BEE_BIND: '127.0.0.1'},
  });
  const ready = await waitFor(apiUrl + '/health', body => {
    const health = JSON.parse(body);
    return health.project === project && health.ready === true;
  });
  if (!ready) return;

  console.log('Máy chủ đã sẵn sàng. Đang mở Flutter Web…');
    const publicApi = process.env.BEE_PUBLIC_API;
  const args = [
    'run', '-d', 'web-server',
    ...(publicApi ? ['--release'] : []),
    '--web-hostname=127.0.0.1', '--web-port=8000',
    '--dart-define-from-file=firebase.local.json',
    '--dart-define=BEE_API_BASE=' + (publicApi || apiUrl),
  ];
  if (windows) {
    start('Flutter Web', process.env.ComSpec || 'cmd.exe', ['/d', '/c', 'flutter', ...args], {stdio: 'inherit'}, true);
  } else {
    start('Flutter Web', 'flutter', args, {stdio: 'inherit'}, true);
  }
  if (!await waitFor(webUrl, (_body, res) => (res.headers.get('content-type') ?? '').includes('text/html'))) return;
  console.log('\nBeeHome đã sẵn sàng tại ' + webUrl + '. Nhấn q trong terminal để dừng cả hai.');
  if (windows) {
    const browser = spawn('explorer.exe', [webUrl], {stdio: 'ignore', windowsHide: true});
    browser.once('error', () => console.log('Mở BeeHome trong trình duyệt tại ' + webUrl));
    browser.unref();
  }
}

process.on('SIGINT', () => stop(0));
process.on('SIGTERM', () => stop(0));
main().catch(e => { console.error(e.message); stop(1); });
