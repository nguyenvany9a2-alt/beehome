'use strict';
const {Timestamp} = require('firebase-admin/firestore');
const {
  HOUR,
  requireThat: check,
  str,
  key,
  whole,
  unique,
  point,
  clock,
  dayString,
  validDay,
  hash,
  orderCode,
  reasons,
  vietQR
} = require('./domain.cjs');
const {couponCode, quote, servicePrice} = require('./coupons.cjs');
const {seriesDates, startAt, eligible, scopeOf} = require('./planning.cjs');
function createOrders(ctx, workers) {
  const {db, now, role, atomic, notify, banks} = ctx;
  const ref = (col, id) => db.collection(col).doc(id);
  const invites = (uid, id) => ref('worker_invitations', uid).collection('offers').doc(id);
  const publicOffer = o => ({
    serviceId: o.serviceId,
    serviceName: o.serviceName,
    date: o.date,
    time: o.time,
    duration: o.duration,
    total: o.total,
    area: o.area ?? '',
    status: 'pending',
    inAppVersion: 2,
    expiresAtMs: o.expiresAtMs,
    code: o.code
  });
  function dropOffer(tx, id, o) {
    tx.delete(ref('job_offers', id));
    tx.delete(ref('offer_expiries', id));
    if (o.preferred)
      tx.delete(invites(o.preferred, id));
  }
  async function create(a, v) {
    role(a, 'customer');
    const sid = key(v.service), aid = key(v.address), nonce = key(v.requestKey);
    check([
      'cod',
      'bank'
    ].includes(v.method), 'Chọn cách thanh toán.', 400);
    const bank = v.method === 'bank' ? banks.find(b => b.id === v.bank) : null;
    check(v.method !== 'bank' || bank, 'Chọn tài khoản nhận hợp lệ.', 400);
    const target = v.preferred ? key(v.preferred) : null;
    check(validDay(v.date), 'Ngày làm không hợp lệ.', 400);
    const dates = seriesDates(v);
    const code = v.couponCode == null ? null : couponCode(v.couponCode);
    const identity = [sid, aid, v.method, bank?.id, target, dates, v.time, v.total, v.hours, v.confirmedAddress, v.confirmedPoint?.lat, v.confirmedPoint?.lng];
    if (code) identity.push(code, v.discount, v.payable);
    const fingerprint = hash(JSON.stringify(identity));
    const minutes = clock(v.time);
    return atomic(a, async tx => {
      const idem = ref('order_requests', hash(a.uid + '|' + nonce)), existing = (await tx.get(idem)).data();
      if (existing) {
        check(!existing.fingerprint || fingerprint === existing.fingerprint, 'Yêu cầu này đã được ghi nhận. Hãy kiểm tra Đơn của tôi.');
        return { id: existing.order, ids: existing.orders ?? [existing.order] };
      }
      const n = now(), start = Date.parse(v.date + 'T' + v.time + ':00+07:00');
      check(start > n && start <= n + 32 * 24 * HOUR && minutes >= 420 && minutes < 1200, 'Chọn lịch tương lai từ 07:00 đến 19:59, trong 31 ngày.');
      const [sr, ar] = await Promise.all([
        tx.get(ref('services', sid)),
        tx.get(ref('addresses', aid))
      ]);
      const svc = sr.data(), ad = ar.data();
      check(svc?.active && ad?.userId === a.uid, 'Dịch vụ hoặc địa chỉ không còn hợp lệ.');
      const {hours, subtotal} = servicePrice(svc, v.hours);
      const pricing = code ? await quote(tx, db, code, subtotal, n) : {total: subtotal};
      if (code) {
        check(v.discount === pricing.discount && v.payable === pricing.total,
          'Giá sau giảm đã thay đổi. Vui lòng áp dụng lại mã.');
      } else {
        check(!v.discount && (v.payable == null || v.payable === subtotal),
          'Hãy áp dụng mã trước khi đặt dịch vụ.');
      }
      const scope = scopeOf(svc);
      if (v.scope != null)
        check(JSON.stringify(scope) === JSON.stringify(v.scope), 'Phạm vi dịch vụ đã thay đổi. Vui lòng chọn lại dịch vụ.');
      if (dates.length > 1) {
        check(JSON.stringify(v.dates) === JSON.stringify(dates) && v.seriesTotal === pricing.total * dates.length,
          'Kiểm tra ngày và tổng tiền cho các buổi trong lịch.');
      }
      const loc = [
          ad.detail,
          ad.area
        ].filter(Boolean).join(', '), coords = point(ad.point);
      const confirmedPoint = point(v.confirmedPoint);
      check(coords?.lat === confirmedPoint?.lat && coords?.lng === confirmedPoint?.lng, 'Ghim địa chỉ đã thay đổi. Chọn lại vị trí trước khi đặt.');
      check((String(ad.detail ?? '').trim().length >= 5 || coords) && loc && v.confirmedAddress === loc && v.total === subtotal, 'Giá hoặc địa chỉ đã thay đổi. Kiểm tra lại trước khi đặt.');
      if (target) {
        const [p, app, user, assigned] = await Promise.all([
          tx.get(ref('worker_profiles', target)),
          tx.get(ref('worker_applications', target)),
          tx.get(ref('users', target)),
          tx.get(db.collection('orders').where('workerId', '==', target))
        ]);
        const jobs = assigned.docs.map(d => ({...d.data(), id: d.id}));
        check(user.data()?.status === 'active' && user.data()?.role === 'worker' && coords &&
          app.data()?.form?.point && eligible(p.data(), app.data(), jobs, {service: sid, time: v.time, hours, point: coords}, dates),
          'Người đã chọn không còn trống tất cả các buổi, ngoài phạm vi hoặc không làm trong ca này.');
      }
      const countRef = ref('order_sequences', dayString(n));
      const seq = (await tx.get(countRef)).data()?.last ?? 0;
      const ids = dates.map((_, i) => orderCode(n, seq + i + 1));
      const expiresAtMs = n + HOUR;
      for (const [index, date] of dates.entries()) {
        const id = ids[index];
        const o = {
          code: id,
          inAppVersion: 2,
          serviceId: sid,
          serviceName: svc.name,
          customerId: a.uid,
          customerName: a.name,
          workerId: null,
          workerName: null,
          preferred: target,
          addressId: aid,
          addressSnapshot: loc,
          point: coords,
          area: ad.area ?? '',
          contactName: ad.contact,
          contactPhone: ad.phone,
          entryNote: ad.note ?? '',
          date,
          time: v.time,
          duration: hours,
          ...pricing,
          scheduledAt: Timestamp.fromMillis(startAt(date, v.time)),
          createdAt: new Date(n).toISOString(),
          expiresAtMs,
          timeline: {pending: n},
          status: 'pending',
          paymentMethod: v.method,
          paymentStatus: 'unpaid',
          bank: bank ?? null,
          tasks: scope.map(title => ({title, done: false})),
          qualityRevision: 0,
          ...(dates.length > 1 ? {
            series: {id: ids[0], cadence: v.cadence, index: index + 1, count: dates.length}
          } : {})
        };
        tx.create(ref('orders', id), o);
        tx.set(ref('offer_expiries', id), {deadline: expiresAtMs});
        tx.set(target ? invites(target, id) : ref('job_offers', id), publicOffer(o));
        notify(tx, a.uid, 'Đặt lịch thành công', 'Đơn ' + id + ' đang chờ nhận.', id + '-placed', id);
        if (target)
          notify(tx, target, 'Bạn có lời mời nhận việc', 'Xem thời gian và khu vực trước khi phản hồi.', id + '-invite', id);
      }
      tx.create(idem, {order: ids[0], orders: ids, fingerprint});
      tx.set(countRef, {last: seq + dates.length});
      return {id: ids[0], ids};
    });
  }
  function deadline(o) {
    if (Number.isSafeInteger(o.expiresAtMs)) return o.expiresAtMs;
    const created = o.timeline?.pending ?? o.createdAt;
    const ms = typeof created === 'number' ? created
      : typeof created === 'string' ? Date.parse(created) : created?.toMillis?.();
    return Number.isSafeInteger(ms) && ms > 0 ? ms + HOUR : null;
  }

  // Rà soát một lần khi khởi động. Kiểm tra lại trong giao dịch nếu đơn vừa được nhận.
  async function restoreExpiries() {
    const [pending, timers] = await Promise.all([
      db.collection('orders').where('status', '==', 'pending')
        .select('createdAt', 'timeline.pending', 'expiresAtMs', 'workerId').get(),
      db.collection('offer_expiries').get()
    ]);
    const indexed = new Map(timers.docs.map(d => [d.id, d.data().deadline]));
    for (const d of pending.docs) {
      const o = d.data(), due = deadline(o);
      if (o.workerId || !due || (o.expiresAtMs === due && indexed.get(d.id) === due)) continue;
      await db.runTransaction(async tx => {
        const current = (await tx.get(d.ref)).data();
        if (current?.status !== 'pending' || current.workerId) return;
        const expiresAtMs = deadline(current);
        if (!expiresAtMs) return;
        if (current.expiresAtMs !== expiresAtMs) tx.update(d.ref, {expiresAtMs});
        tx.set(ref('offer_expiries', d.id), {deadline: expiresAtMs});
      });
    }
  }

  async function expire(id) {
    await db.runTransaction(async tx => {
      const r = ref('orders', id), o = (await tx.get(r)).data();
      const timer = ref('offer_expiries', id);
      if (o?.status !== 'pending' || o.workerId) {
        tx.delete(timer);
        return;
      }
      const due = deadline(o);
      const n = now();
      if (!due || due > n) {
        if (due) tx.set(timer, {deadline: due});
        else tx.delete(timer);
        return;
      }
      dropOffer(tx, id, o);
      tx.update(r, {
        status: 'cancelled',
        cancelReason: 'expired',
        preferred: null,
        updatedAt: new Date(n).toISOString(),
        'timeline.cancelled': n
      });
      notify(tx, o.customerId, 'Đơn đã tự hủy', 'Đơn ' + id + ' chưa có người nhận sau 60 phút kể từ khi đặt.', id + '-expired', id);
      if (o.preferred)
        notify(tx, o.preferred, 'Lời mời đã hết hạn', 'Đơn ' + id + ' đã đóng.', id + '-expired-invite', id);
    });
  }

  // Đọc trước các hạn sắp tới để đặt lịch đúng mốc, kể cả khi không có trình duyệt mở.
  async function sweep(lookAheadMs = 0) {
    const q = await db.collection('offer_expiries').where('deadline', '<=', now() + lookAheadMs)
      .orderBy('deadline').limit(100).get();
    for (const d of q.docs) {
      if (d.data().deadline > now()) return d.data().deadline;
      await expire(d.id);
    }
    return q.size === 100 ? now() : null;
  }
  async function action(a, v) {
    const id = key(v.id), op = v.action;
    return atomic(a, async tx => {
      const r = ref('orders', id), o = (await tx.get(r)).data();
      check(o, 'Đơn không tồn tại.', 404);
      const n = now(), wid = o.workerId, mine = wid === a.uid, customer = o.customerId === a.uid;
      const update = (s, more = {}) => {
        tx.update(r, {
          status: s,
          ['timeline.' + s]: n,
          updatedAt: new Date(n).toISOString(),
          ...more
        });
        const names = {
          accepted: 'Đã nhận việc',
          enroute: 'Đang di chuyển',
          arrived: 'Đã đến nơi',
          working: 'Đang làm',
          checking: 'Chờ khách nghiệm thu',
          rework: 'Khách yêu cầu làm lại',
          awaitingPayment: 'Đã làm xong, chờ thanh toán',
          completed: 'Đã thanh toán và hoàn thành',
          cancelled: 'Đã hủy đơn'
        };
        for (const uid of new Set([
            o.customerId,
            wid ?? (op === 'accept' ? a.uid : null)
          ].filter(Boolean)))
          notify(tx, uid, names[s], 'Đơn ' + id, id + '-' + s + '-' + (o.qualityRevision ?? 0), id);
      };
      if (op === 'decline') {
        role(a, 'worker');
        check(o.preferred === a.uid && o.status === 'pending' && n < o.expiresAtMs, 'Lời mời không còn hiệu lực.');
        const why = unique(v.reasons ?? [], 6, k => {
          check(reasons.includes(k), 'Lý do không hợp lệ.');
          return k;
        });
        const note = str(v.note, 500);
        check(why.length && (!why.includes('other') || note.length >= 3), 'Chọn lý do, ghi rõ nếu chọn Khác.');
        tx.update(r, {
          preferred: null,
          decline: {
            reasons: why,
            note,
            at: n
          }
        });
        tx.delete(invites(a.uid, id));
        tx.set(ref('job_offers', id), publicOffer(o));
        notify(tx, o.customerId, 'Đơn đã mở cho người khác nhận', 'Người được mời đã từ chối. Hạn một giờ vẫn tính từ lúc đặt.', id + '-declined', id);
      } else if (op === 'cancel') {
        role(a, 'customer');
        check(customer && o.status === 'pending', 'Chỉ hủy được đơn của mình đang chờ nhận.');
        dropOffer(tx, id, o);
        update('cancelled', {
          cancelReason: 'customer',
          preferred: null
        });
      } else if (op === 'accept') {
        role(a, 'worker');
        const due = deadline(o);
        check(o.status === 'pending' && !wid && (!o.preferred || o.preferred === a.uid) &&
          (due == null ? o.inAppVersion !== 2 : n < due), 'Đơn đã có người nhận hoặc đã hết hạn.');
        const [p, app, assigned] = await Promise.all([
          tx.get(ref('worker_profiles', a.uid)),
          tx.get(ref('worker_applications', a.uid)),
          tx.get(db.collection('orders').where('workerId', '==', a.uid))
        ]);
        const jobs = assigned.docs.map(d => ({...d.data(), id: d.id}));
        const criteria = {service: o.serviceId, time: o.time, hours: o.duration, point: o.point};
        check(startAt(o.date, o.time) > n && eligible(p.data(), app.data(), jobs, criteria, [o.date]),
          'Bạn chưa trống lịch, ngoài phạm vi làm việc hoặc đơn đã qua giờ.');
        dropOffer(tx, id, o);
        update('accepted', {
          workerId: a.uid,
          workerName: app.data().form.name,
          preferred: null,
          inAppVersion: 2,
          code: o.code ?? id,
          paymentMethod: o.paymentMethod ?? 'cod',
          paymentStatus: o.paymentStatus ?? 'unpaid'
        });
        // Serialize reservations for this worker even when accepting two distinct jobs.
        tx.update(app.ref, {scheduleRevision: (app.data().scheduleRevision ?? 0) + 1});
      } else if (op === 'task') {
        role(a, 'worker');
        check(mine && ['working', 'rework'].includes(o.status) && Array.isArray(o.tasks),
          'Không thể cập nhật hạng mục này.');
        check(v.revision === o.qualityRevision, 'Danh sách đã thay đổi. Vui lòng kiểm tra lại.');
        if (o.status === 'rework') {
          const profile = (await tx.get(ref('worker_profiles', wid))).data();
          check(!profile?.activeOrder || profile.activeOrder === id, 'Hãy kết thúc công việc đang thực hiện trước khi làm lại.');
        }
        const i = whole(v.index, 0, o.tasks.length - 1, 'Hạng mục không hợp lệ.');
        check(typeof v.done === 'boolean' && (o.status !== 'rework' || o.tasks[i].redo),
          'Chỉ làm lại hạng mục khách đã chọn.');
        o.tasks[i].done = v.done;
        o.tasks[i].doneAt = v.done ? n : null;
        tx.update(r, {tasks: o.tasks, qualityRevision: o.qualityRevision + 1});
      } else if (op === 'beforeProof') {
        role(a, 'worker');
        check(mine && ['arrived', 'working'].includes(o.status) && !o.tasks?.some(t => t.done),
          'Chụp ảnh trước khi đánh dấu hạng mục đã xong.');
        tx.set(ref('order_proofs', id).collection('photos').doc('before'),
          {...workers.imageData(v.proof), at: n, workerId: wid});
        tx.update(r, {hasBefore: true});
      } else if (op === 'inspect') {
        role(a, 'customer');
        check(customer && o.status === 'checking' && v.revision === o.qualityRevision,
          'Đơn chưa chờ nghiệm thu hoặc hạng mục đã thay đổi.');
        const revision = o.qualityRevision + 1;
        if (v.accept === true) {
          check(o.tasks.every(t => t.done), 'Vẫn còn hạng mục cần thực hiện.');
          update('awaitingPayment', {approvedAt: n, qualityRevision: revision});
        } else {
          const note = str(v.note, 500);
          const i = whole(v.index, 0, o.tasks.length - 1, 'Hạng mục không hợp lệ.');
          check(note.length >= 3, 'Ghi rõ nội dung cần làm lại.');
          const tasks = o.tasks.map((t, pos) => ({...t, redo: pos === i, done: pos !== i}));
          tasks[i].doneAt = null;
          tx.create(r.collection('inspections').doc(String(revision)), {at: n, index: i, note});
          update('rework', {tasks, redoNote: note, qualityRevision: revision});
        }
      } else if (['enroute', 'arrived', 'working', 'finish'].includes(op)) {
        role(a, 'worker');
        const from = {enroute: 'accepted', arrived: 'enroute', working: 'arrived', finish: 'working'};
        const redoing = op === 'finish' && o.status === 'rework';
        check(mine && (o.status === from[op] || redoing), 'Không thể bỏ qua bước hoặc thao tác trên đơn người khác.');
        const p = ref('worker_profiles', a.uid);
        const profile = (await tx.get(p)).data();
        if (profile.activeOrder && profile.activeOrder !== id) {
          const active = (await tx.get(ref('orders', profile.activeOrder))).data();
          check(!['enroute', 'arrived', 'working'].includes(active?.status), 'Bạn đang thực hiện một đơn khác.');
        }
        if (op === 'finish') {
          if (o.tasks) {
            check(o.tasks.every(t => t.done) && v.revision === o.qualityRevision, 'Kiểm tra và hoàn tất các hạng mục trước khi gửi.');
          }
          if (v.proof) {
            tx.set(ref('order_proofs', id), {
              ...workers.imageData(v.proof), at: n, workerId: a.uid, customerId: o.customerId
            });
          }
          update(o.tasks ? 'checking' : 'awaitingPayment', {
            workEnd: o.workEnd ?? n,
            hasProof: !!v.proof || !!o.hasProof,
            ...(o.tasks ? {qualityRevision: o.qualityRevision + 1} : {})
          });
          if (!redoing) tx.update(p, {activeOrder: null, presence: 'free'});
        } else {
          update(op, op === 'working' ? {workStart: n} : {});
          tx.update(p, {activeOrder: id, presence: op === 'working' ? 'working' : 'assigned'});
        }
      } else if (op === 'payCash' || op === 'approveTransfer') {
        const cash = op === 'payCash';
        if (cash) {
          role(a, 'worker');
          check(mine && o.paymentMethod === 'cod', 'Sai người thu hoặc cách thanh toán.');
        } else {
          role(a, 'admin');
          check(o.paymentMethod === 'bank' && o.paymentStatus === 'reported', 'Chưa nhận được khai báo chuyển khoản.');
        }
        check(o.status === 'awaitingPayment', 'Công việc chưa đến bước thanh toán.');
        if (!cash) {
          const statement = str(v.reference, 100).toUpperCase();
          check(statement.length >= 3, 'Nhập mã giao dịch theo sao kê.');
          check(v.amount === o.total && v.bank === o.bank.id, 'Số tiền hoặc ngân hàng không khớp với đơn.');
          const operation = ref('bank_statement_entries', hash(o.bank.id + '|' + statement)), used = await tx.get(operation);
          check(!used.exists, 'Giao dịch này đã được dùng để xác nhận một đơn khác.');
          tx.create(operation, {
            orderId: id,
            verifiedBy: a.uid,
            statement,
            amount: o.total,
            at: n
          });
        }
        tx.create(ref('payments', id), {
          orderId: id,
          customerId: o.customerId,
          workerId: wid,
          method: o.paymentMethod,
          status: 'paid',
          amount: o.total,
          paidAt: Timestamp.fromMillis(n),
          settlement: cash ? 'owed' : 'bankVerified',
          verifiedBy: a.uid
        });
        update('completed', {
          paymentStatus: 'paid',
          settlement: cash ? 'owed' : 'bankVerified'
        });
      } else if (op === 'reportTransfer' || op === 'rejectTransfer') {
        check(o.status === 'awaitingPayment' && o.paymentMethod === 'bank', 'Đơn chưa chờ chuyển khoản.');
        if (op === 'reportTransfer') {
          role(a, 'customer');
          check(customer && o.paymentStatus === 'unpaid', 'Đơn không thể khai báo chuyển khoản.');
          tx.update(r, {
            paymentStatus: 'reported',
            reportedAt: n
          });
        } else {
          role(a, 'admin');
          const note = str(v.note);
          check(o.paymentStatus === 'reported' && note.length >= 3, 'Cần ghi lý do chưa khớp sao kê.');
          tx.update(r, {
            paymentStatus: 'unpaid',
            paymentNote: note
          });
          notify(tx, o.customerId, 'Cần kiểm tra chuyển khoản', note, id + '-bank-' + n, id);
        }
      } else if (op === 'remit' || op === 'receive' || op === 'returnCash') {
        const pr = ref('payments', id), pay = (await tx.get(pr)).data();
        check(o.status === 'completed' && pay?.method === 'cod', 'Không có tiền mặt để đối soát.');
        let next;
        if (op === 'remit') {
          role(a, 'worker');
          check(mine && pay.settlement === 'owed', 'Khoản thu chưa đến bước nộp.');
          next = 'submitted';
        } else {
          role(a, 'admin');
          check(pay.settlement === 'submitted', 'Người giúp việc chưa báo nộp.');
          next = op === 'receive' ? 'settled' : 'owed';
        }
        const note = str(v.note);
        if (op === 'returnCash')
          check(note.length >= 3, 'Nhập lý do trả lại.');
        tx.update(pr, {
          settlement: next,
          settledBy: a.uid,
          settledAt: n,
          settlementNote: note
        });
        tx.update(r, { settlement: next });
        notify(tx, wid, 'Đối soát tiền mặt', 'Đơn ' + id + (note ? ' \xB7 ' + note : ''), id + '-cash-' + next + '-' + n, id);
      } else
        check(false, 'Thao tác không hợp lệ.', 400);
      return { ok: true };
    });
  }
  async function proof(a, v) {
    const id = key(v.id), o = (await ref('orders', id).get()).data();
    check(o && (a.role === 'admin' || [
      o.customerId,
      o.workerId
    ].includes(a.uid)), 'Không có quyền xem ảnh.', 403);
    const after = ref('order_proofs', id);
    const file = v.side === 'before' ? after.collection('photos').doc('before') : after;
    const d = (await file.get()).data();
    check(d, 'Chưa có minh chứng.', 404);
    return { data: d.bytes.toString('base64') };
  }
  async function paymentQR(a, v) {
    const o = (await ref('orders', key(v.id)).get()).data();
    check(o && (o.customerId === a.uid || a.role === 'admin') && o.paymentMethod === 'bank' && o.bank, 'Không có quyền xem thanh toán.', 403);
    const QR = require('qrcode-terminal/vendor/QRCode');
    const code = new QR(-1, require('qrcode-terminal/vendor/QRCode/QRErrorCorrectLevel').M);
    const qr = vietQR(o.bank, o.total, o.code);
    code.addData(qr);
    code.make();
    const pattern = code.modules.map(row => row.map(value => value ? '1' : '0').join(''));
    return {
      qr,
      pattern,
      bank: o.bank.bank,
      holder: o.bank.holder,
      number: o.bank.number,
      amount: o.total,
      memo: o.code
    };
  }
  return {
    create,
    action,
    restoreExpiries,
    sweep,
    proof,
    paymentQR
  };
}
module.exports = { createOrders };
