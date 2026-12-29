'use strict';
const {
  requireThat: check,
  str,
  key,
  whole,
  hash,
  dayString,
  millis
} = require('./domain.cjs');
function createManagement(ctx) {
  const {db, role, now, atomic} = ctx;
  const ref = (c, id) => db.collection(c).doc(id);
  async function bonus(a, v) {
    role(a, 'admin');
    const uid = key(v.uid), amount = whole(v.amount, 1, 999999999, 'Số thưởng không hợp lệ.'), period = str(v.period, 7), note = str(v.note);
    check(/^\d{4}-(0[1-9]|1[012])$/.test(period) && note.length >= 3, 'Chọn tháng và ghi rõ lý do thưởng.');
    const id = hash(a.uid + '|' + key(v.requestKey));
    return atomic(a, async tx => {
      const r = ref('worker_bonuses', id);
      if ((await tx.get(r)).exists)
        return { ok: true };
      const w = (await tx.get(ref('worker_applications', uid))).data();
      check(w?.salary > 0, 'Người giúp việc chưa có lương đã chốt.');
      tx.create(r, {
        workerId: uid,
        amount,
        period,
        note,
        admin: a.uid,
        at: now()
      });
      ctx.notify(tx, uid, 'Được ghi nhận thưởng', period + ' \xB7 ' + note, id);
      return { ok: true };
    });
  }
  async function announce(a, v) {
    role(a, 'admin');
    const audience = v.audience, title = str(v.title, 100), body = str(v.body, 1500);
    check([
      'all',
      'worker',
      'customer',
      'one'
    ].includes(audience) && title && body, 'Cần chọn người nhận, nhập tiêu đề và nội dung.');
    const id = hash(a.uid + '|' + key(v.requestKey)), uid = audience === 'one' ? key(v.uid) : null;
    return atomic(a, async tx => {
      const r = ref('admin_broadcasts', id);
      if ((await tx.get(r)).exists)
        return { id };
      if (uid)
        check((await tx.get(ref('users', uid))).data()?.status === 'active', 'Không tìm thấy tài khoản đang hoạt động.');
      tx.create(r, {
        title,
        body,
        audience,
        uid,
        author: a.uid,
        at: now(),
        progress: uid ? 'done' : 'queued',
        cursor: null,
        count: uid ? 1 : 0
      });
      if (uid)
        ctx.notify(tx, uid, title, body, id);
      return { id };
    });
  }
  async function dispatch() {
    const queued = await db.collection('admin_broadcasts').where('progress', '==', 'queued').limit(4).get();
    for (const b of queued.docs)
      await db.runTransaction(async tx => {
        const item = (await tx.get(b.ref)).data();
        if (item?.progress !== 'queued')
          return;
        let q = db.collection('users').orderBy('__name__').limit(100);
        if (item.cursor)
          q = q.startAfter(item.cursor);
        const users = await tx.get(q);
        let count = 0;
        for (const u of users.docs) {
          if (u.data().status !== 'active' || item.audience !== 'all' && u.data().role !== item.audience)
            continue;
          ctx.notify(tx, u.id, item.title, item.body, b.id);
          count++;
        }
        tx.update(b.ref, {
          count: item.count + count,
          cursor: users.docs.at(-1)?.id ?? item.cursor,
          progress: users.size === 100 ? 'queued' : 'done'
        });
      });
  }
  async function stats(a, v) {
    role(a, 'admin');
    const period = str(v.period, 7);
    check(!period || /^\d{4}-(0[1-9]|1[012])$/.test(period), 'Tháng không hợp lệ.');
    const inPeriod = value => !period || !!millis(value) && dayString(millis(value)).startsWith(period);
    const [oo, pp, uu, ww, rr, bb, ss] = await Promise.all([
      'orders',
      'payments',
      'users',
      'worker_applications',
      'reviews',
      'worker_bonuses',
      'services'
    ].map(c => db.collection(c).get()));
    const orders = oo.docs.map(d => d.data()), payments = pp.docs.map(d => d.data()).filter(p => inPeriod(p.paidAt));
    const statuses = {}, services = {}, reviewList = rr.docs.map(d => d.data()).filter(d => inPeriod(d.createdAt));
    for (const o of orders.filter(d => inPeriod(d.createdAt))) {
      statuses[o.status] = (statuses[o.status] ?? 0) + 1;
      services[o.serviceName] = (services[o.serviceName] ?? 0) + 1;
    }
    const amount = cond => payments.filter(cond).reduce((t, p) => t + (p.amount ?? 0), 0);
    const revenue = {};
    for (const p of payments) {
      const at = millis(p.paidAt);
      if (!at) continue;
      const label = dayString(at).slice(0, period ? 10 : 7);
      revenue[label] = (revenue[label] ?? 0) + (p.amount ?? 0);
    }
    const bonuses = bb.docs.map(d => d.data()).filter(b => !period || b.period === period);
    const apps = ww.docs.map(d => d.data());
    return {
      statuses,
      revenue,
      openCases: orders.filter(o => Object.values(o.caseStates ?? {}).some(s => s !== 'resolved')).length,
      awaitingChecks: orders.filter(o => o.status === 'checking').length,
      reworking: orders.filter(o => o.status === 'rework').length,
      services,
      customers: uu.docs.filter(d => d.data().role === 'customer').length,
      workers: uu.docs.filter(d => d.data().role === 'worker').length,
      activeServices: ss.docs.filter(d => d.data().active).length,
      pending: apps.filter(a => [
        'submitted',
        'countered'
      ].includes(a.stage)).length,
      salary: apps.filter(a => a.stage === 'approved').reduce((t, a) => t + (a.salary ?? 0), 0),
      bonus: bonuses.reduce((t, b) => t + b.amount, 0),
      cash: amount(p => p.method === 'cod'),
      bank: amount(p => p.method === 'bank'),
      outstanding: amount(p => [
        'owed',
        'submitted'
      ].includes(p.settlement)),
      deposited: amount(p => p.settlement === 'settled'),
      awaitingTransfer: orders.filter(o => o.paymentStatus === 'reported').length,
      hours: orders.filter(o => o.workStart && o.workEnd && inPeriod(o.workEnd)).reduce((t, o) => t + (o.workEnd - o.workStart) / 3600000, 0),
      reviews: reviewList.length,
      avg: reviewList.length ? reviewList.reduce((t, r) => t + r.stars, 0) / reviewList.length : 0
    };
  }
  return {
    bonus,
    announce,
    dispatch,
    stats
  };
}
module.exports = { createManagement };
