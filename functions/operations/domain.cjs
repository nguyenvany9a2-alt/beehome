'use strict';
const {createHash} = require('node:crypto');
const HOUR = 3600000;
const evidenceKinds = [
  'portrait',
  'identity',
  'health',
  'resume',
  'identityBack',
  'certificate'
];
const reasons = [
  'distance',
  'endShift',
  'schedule',
  'skill',
  'personal',
  'other'
];
function requireThat(ok, message, status = 409) {
  if (!ok)
    throw Object.assign(new Error(message), { status });
}
function str(value, max = 500) {
  requireThat(value == null || typeof value === 'string', 'Trường văn bản không hợp lệ.', 400);
  const text = (value ?? '').trim();
  requireThat(text.length <= max, 'Nội dung vượt quá độ dài cho phép.', 400);
  return text;
}
function key(v) {
  requireThat(typeof v === 'string' && /^[\w-]{1,128}$/.test(v), 'Mã không hợp lệ.', 400);
  return v;
}
function unique(items, limit, convert) {
  requireThat(Array.isArray(items) && items.length <= limit, 'Danh sách không hợp lệ.', 400);
  return [...new Set(items.map(convert))];
}
function whole(n, min, max, label) {
  requireThat(Number.isSafeInteger(n) && n >= min && n <= max, label, 400);
  return n;
}
function point(p) {
  if (p == null)
    return null;
  requireThat(Number.isFinite(p.lat) && Number.isFinite(p.lng) && Math.abs(p.lat) <= 85 && Math.abs(p.lng) <= 180, 'Điểm bản đồ không hợp lệ.', 400);
  return {
    lat: p.lat,
    lng: p.lng
  };
}
function publicPoint(p) {
  return p && {
    lat: Math.round(p.lat * 100) / 100,
    lng: Math.round(p.lng * 100) / 100
  };
}
function distance(a, b) {
  const rad = Math.PI / 180;
  const h = Math.sin((b.lat - a.lat) * rad / 2) ** 2 + Math.cos(a.lat * rad) * Math.cos(b.lat * rad) * Math.sin((b.lng - a.lng) * rad / 2) ** 2;
  return 12742 * Math.asin(Math.sqrt(Math.min(1, h)));
}
function dayString(ms) {
  return new Date(ms + 7 * HOUR).toISOString().slice(0, 10);
}
function validDay(s) {
  if (typeof s !== 'string' || !/^\d{4}-\d\d-\d\d$/.test(s))
    return false;
  const t = Date.parse(s + 'T00:00:00Z');
  return Number.isFinite(t) && new Date(t).toISOString().slice(0, 10) === s;
}
function clock(s) {
  requireThat(typeof s === 'string' && /^(?:[01]\d|2[0-3]):[0-5]\d$/.test(s), 'Giờ không hợp lệ.', 400);
  return Number(s.slice(0, 2)) * 60 + Number(s.slice(3));
}
function cleanApplication(v) {
  const fields = {
    name: 120,
    phone: 20,
    birth: 10,
    address: 400,
    area: 120,
    experience: 1500,
    bio: 1500
  };
  const out = Object.fromEntries(Object.entries(fields).map(([k, n]) => [
    k,
    str(v[k], n)
  ]));
  out.point = point(v.point);
  out.allSkills = v.allSkills === true;
  out.skills = unique(v.skills ?? [], 100, key);
  out.days = unique(v.days ?? [], 7, n => whole(n, 1, 7, 'Ngày làm không hợp lệ.')).sort();
  out.daysOff = unique(v.daysOff ?? [], 120, d => {
    requireThat(validDay(d), 'Ngày nghỉ không hợp lệ.', 400);
    return d;
  }).sort();
  out.radius = whole(v.radius ?? 10, 1, 300, 'Bán kính từ 1 đến 300 km.');
  requireThat(Array.isArray(v.windows) && v.windows.length <= 4, 'Tối đa 4 ca trong một ngày.', 400);
  out.windows = v.windows.map(w => {
    const start = clock(w.start), end = clock(w.end);
    requireThat(end > start, 'Giờ kết thúc ca phải sau giờ bắt đầu.', 400);
    return {
      start: w.start,
      end: w.end
    };
  }).sort((a, b) => clock(a.start) - clock(b.start));
  out.windows.forEach((w, i) => requireThat(!i || clock(out.windows[i - 1].end) <= clock(w.start), 'Hai ca làm bị trùng.', 400));
  out.agreed = v.agreed === true;
  return out;
}
function validateSubmission(p, docs, serviceIds, now) {
  requireThat(p.name.length >= 2 && /^(?:0\d{9}|\+84\d{9})$/.test(p.phone) && validDay(p.birth) && p.birth < dayString(now) && p.birth >= '1900-01-01', 'Kiểm tra họ tên, điện thoại và ngày sinh.');
  requireThat(p.area && (p.address.length >= 5 || p.point), 'Bổ sung khu vực và địa chỉ chi tiết hoặc ghim trên bản đồ.');
  requireThat(p.experience && p.bio && (p.allSkills || p.skills.length && p.skills.every(k => serviceIds.has(k))), 'Điền kinh nghiệm, giới thiệu và chọn chuyên môn đang hoạt động.');
  requireThat(p.days.length && p.windows.length && p.agreed, 'Cần chốt ngày làm, ca làm và thỏa thuận.');
  for (const k of evidenceKinds.slice(0, 4))
    requireThat(docs.includes(k), 'Thiếu ảnh chân dung, giấy tùy thân, giấy sức khỏe hoặc sơ yếu lý lịch.');
}
function fits(p, date, time, hours) {
  if (!validDay(date) || !p || !p.days?.length || !p.windows?.length)
    return false;
  const weekday = new Date(date + 'T00:00:00Z').getUTCDay() || 7;
  const start = clock(time), end = start + hours * 60;
  return p.days.includes(weekday) && !p.daysOff.includes(date) && p.windows.some(w => clock(w.start) <= start && end <= clock(w.end));
}
function optionAllowed(profile, application, service, date, time, hours, location) {
  if (profile?.approval !== 'approved' || profile?.presence !== 'free' || application?.stage !== 'approved')
    return false;
  const p = application.form;
  return (p.allSkills || p.skills.includes(service)) && fits(p, date, time, hours) && (!location || !p.point || distance(location, publicPoint(p.point)) <= p.radius);
}
function millis(v) {
  if (!v)
    return 0;
  if (typeof v === 'number')
    return v;
  return v.toMillis?.() ?? (Date.parse(v) || 0);
}
function busyOrder(o) {
  return [
    'accepted',
    'enroute',
    'arrived',
    'working'
  ].includes(o.status);
}
function hash(v) {
  return createHash('sha256').update(v).digest('hex');
}
function orderCode(now, seq) {
  return 'BH-' + dayString(now).replaceAll('-', '') + '-' + String(seq).padStart(5, '0');
}
function tlv(tag, v) {
  const len = Buffer.byteLength(v);
  requireThat(len <= 99, 'Dữ liệu VietQR quá dài.');
  return tag + String(len).padStart(2, '0') + v;
}
function vietQR(bank, amount, code) {
  whole(amount, 1, 9999999999, 'Số tiền không hợp lệ.');
  const tag = tlv('00', '01') + tlv('01', '12') + tlv('38', bank.route) + tlv('53', '704') + tlv('54', String(amount)) + tlv('58', 'VN') + tlv('62', tlv('08', code)) + '6304';
  let crc = 65535;
  for (const b of Buffer.from(tag)) {
    crc ^= b << 8;
    for (let n = 0; n < 8; n++)
      crc = (crc & 32768 ? crc << 1 ^ 4129 : crc << 1) & 65535;
  }
  return tag + crc.toString(16).toUpperCase().padStart(4, '0');
}
module.exports = {
  HOUR,
  evidenceKinds,
  reasons,
  requireThat,
  str,
  key,
  unique,
  whole,
  point,
  publicPoint,
  distance,
  dayString,
  validDay,
  clock,
  cleanApplication,
  validateSubmission,
  fits,
  optionAllowed,
  millis,
  busyOrder,
  hash,
  orderCode,
  vietQR
};
