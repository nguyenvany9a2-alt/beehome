'use strict';
const {createWorkers} = require('./workers.cjs');
const {createOrders} = require('./orders.cjs');
const {createManagement} = require('./management.cjs');
const {createCoupons} = require('./coupons.cjs');
const {createSupport} = require('./support.cjs');
const {
  requireThat: check,
  key,
  whole,
  str,
  hash
} = require('./domain.cjs');
function createService(db, banks = [], now = Date.now) {
  function role(a, expected) {
    check(a.role === expected, 'Vai trò tài khoản không được thực hiện thao tác này.', 403);
  }
  function actor(token, profile) {
    check(profile?.status === 'active', 'Tài khoản chưa hoạt động.', 403);
    const r = token.role === 'admin' ? 'admin' : profile.role;
    check([
      'customer',
      'worker',
      'admin'
    ].includes(r) && (r !== 'admin' || token.role === 'admin'), 'Quyền tài khoản không hợp lệ.', 403);
    return {
      uid: token.uid,
      role: r,
      name: profile.name ?? '',
      token
    };
  }
  async function atomic(a, fn) {
    return db.runTransaction(async tx => {
      const user = (await tx.get(db.doc('users/' + a.uid))).data();
      check(actor(a.token, user).role === a.role, 'Quyền đã thay đổi.', 403);
      return fn(tx);
    });
  }
  function notify(tx, uid, title, body, source, orderId) {
    tx.set(db.collection('notifications').doc(hash(source + '|' + uid)), {
      userId: uid,
      title,
      body,
      read: false,
      createdAt: new Date(now()).toISOString(),
      ...orderId ? { orderId } : {}
    });
  }
  const ctx = {
    db,
    banks,
    now,
    role,
    atomic,
    notify
  };
  const w = createWorkers(ctx), o = createOrders(ctx, w), m = createManagement(ctx);
  const handlers = {
    ...createCoupons(ctx),
    ...createSupport(ctx, w),
    application: w.application,
    saveApplication: w.save,
    uploadEvidence: w.upload,
    readEvidence: w.readFile,
    decide: w.decide,
    presence: w.presence,
    directory: w.directory,
    workerDetails: w.workerDetails,
    book: o.create,
    orderAction: o.action,
    proof: o.proof,
    paymentQR: o.paymentQR,
    bonus: m.bonus,
    announce: m.announce,
    stats: m.stats,
    banks: async () => ({
      items: banks.map(b => ({
        id: b.id,
        bank: b.bank,
        holder: b.holder,
        last: b.number.slice(-4)
      }))
    }),
    applicationList: async a => {
      role(a, 'admin');
      const all = await db.collection('worker_applications').get();
      return {
        items: all.docs.map(d => ({
          id: d.id,
          name: d.data().form?.name ?? '',
          stage: d.data().stage,
          updated: d.data().updated ?? 0
        })).filter(w => w.stage !== 'draft').sort((x, y) => y.updated - x.updated)
      };
    },
    review: async (a, v) => {
      role(a, 'customer');
      const id = key(v.id), stars = whole(v.stars, 1, 5, 'Điểm từ 1 đến 5.'), comment = str(v.comment, 1000);
      return atomic(a, async tx => {
        const order = (await tx.get(db.doc('orders/' + id))).data();
        check(order?.customerId === a.uid && order.status === 'completed' && order.workerId, 'Chỉ đánh giá đơn đã hoàn thành của mình.');
        const r = db.doc('reviews/' + id);
        check(!(await tx.get(r)).exists, 'Đơn đã được đánh giá.');
        const total = db.doc('rating_totals/' + order.workerId), t = (await tx.get(total)).data() ?? {};
        const createdAt = new Date(now()).toISOString();
        tx.create(r, {
          orderId: id,
          customerId: a.uid,
          workerId: order.workerId,
          stars,
          comment,
          createdAt
        });
        tx.set(total, {
          count: (t.count ?? 0) + 1,
          sum: (t.sum ?? 0) + stars,
          lastOrder: id
        });
        if (v.publish === true)
          tx.set(db.doc('public_reviews/' + id), {
            workerId: order.workerId,
            stars,
            comment: comment.replace(/[\w.+-]+@[\w.-]+\.[a-z]{2,}/gi, '[\u2026]').replace(/(?:\+84|0)(?:[\s.-]?\d){8,10}/g, '[\u2026]'),
            createdAt
          });
        return { ok: true };
      });
    }
  };
  async function call(token, name, data = {}) {
    const h = Object.hasOwn(handlers, name) && handlers[name];
    check(h, 'Không tìm thấy chức năng.', 404);
    const profile = (await db.doc('users/' + key(token.uid)).get()).data();
    return h(actor(token, profile), data);
  }
  return {
    call,
    restoreExpiries: o.restoreExpiries,
    sweep: o.sweep,
    dispatch: m.dispatch
  };
}
module.exports = { createService };
