'use strict';
const {
  HOUR, requireThat: check, validDay, whole, optionAllowed, millis,
  busyOrder, publicPoint, distance
} = require('./domain.cjs');

// The initial date is in Vietnam. Advance calendar months from the original
// date so that a short February does not move March's appointment.
function seriesDates(input) {
  const {date, cadence = 'once', visits = 1} = input;
  check(validDay(date), 'Ngày làm không hợp lệ.', 400);
  whole(visits, 1, 4, 'Mỗi lần đặt từ 1 đến 4 buổi.');
  check(visits === 1 ? cadence === 'once' : ['weekly', 'monthly'].includes(cadence),
    'Chu kỳ đặt lịch không hợp lệ.', 400);
  const [year, month, day] = date.split('-').map(Number);
  const dates = [];
  for (let i = 0; i < visits; ++i) {
    const last = new Date(Date.UTC(year, month + i, 0)).getUTCDate();
    const stamp = cadence === 'monthly'
      ? Date.UTC(year, month - 1 + i, Math.min(day, last))
      : Date.UTC(year, month - 1, day + 7 * i);
    dates.push(new Date(stamp).toISOString().slice(0, 10));
  }
  return dates;
}

function startAt(day, time) {
  return Date.parse(day + 'T' + time + ':00+07:00');
}

function overlaps(orders, day, time, hours) {
  const begin = startAt(day, time);
  return orders.some(order => {
    if (!busyOrder(order)) return false;
    const other = millis(order.scheduledAt) || startAt(order.date, order.time);
    const length = Number(order.duration);
    if (!Number.isFinite(other) || !(length > 0)) return true;
    return begin < other + length * HOUR && other < begin + hours * HOUR;
  });
}

function eligible(profile, app, orders, criteria, dates) {
  // Older clients marked a future reservation as the active job on acceptance.
  const reserved = profile?.presence === 'assigned' &&
    orders.some(o => o.id === profile.activeOrder && o.status === 'accepted');
  const availability = reserved ? {...profile, presence: 'free'} : profile;
  return dates.every(day =>
    optionAllowed(availability, app, criteria.service, day, criteria.time, criteria.hours, criteria.point) &&
    !overlaps(orders, day, criteria.time, criteria.hours));
}

function ratingSummary(w, extra = {}) {
  const old = w?.reviewCount ?? 0;
  const count = old + (extra.count ?? 0);
  const sum = (w?.ratingSum ?? (w?.rating ?? 0) * old) + (extra.sum ?? 0);
  return {rating: count ? sum / count : 0, ratingCount: count};
}

// Experience is based on completed BeeHome jobs, not free-form CV claims.
function matchScore(form, criteria, orders, ratings) {
  const km = distance(criteria.point, publicPoint(form.point));
  const done = orders.filter(o => o.status === 'completed');
  const same = done.filter(o => o.serviceId === criteria.service).length;
  const closed = done.length + orders.filter(o => o.status === 'cancelled').length;
  const parts = {
    distance: 30 * Math.max(0, 1 - km / form.radius),
    rating: 25 * (ratings.ratingCount ? Math.min(5, ratings.rating) / 5 : 0.7),
    skill: 15 + Math.min(5, same),
    completion: 15 * (closed ? done.length / closed : 0.7),
    experience: 10 * Math.min(1, done.length / 20)
  };
  return {
    score: Math.round(Object.values(parts).reduce((a, b) => a + b, 0)),
    sameService: same,
    completed: done.length,
    completion: closed ? Math.round(100 * done.length / closed) : null,
    ...ratings
  };
}

function scopeOf(service) {
  const list = Array.isArray(service.includes) ? service.includes :
    (typeof service.includes === 'string' ? service.includes.split('|') : []);
  const scope = [...new Set(list.filter(x => typeof x === 'string').map(x => x.trim()).filter(Boolean))];
  return scope.length ? scope : [service.name];
}

module.exports = {seriesDates, startAt, overlaps, eligible, ratingSummary, matchScore, scopeOf};

