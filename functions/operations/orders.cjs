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
  optionAllowed,
  millis,
  busyOrder,
  hash,
  orderCode,
  reasons,
  vietQR
} = require('./domain.cjs');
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
    const minutes = clock(v.time);
    return atomic(a, async tx => {
      const idem = ref('order_requests', hash(a.uid + '|' + nonce)), existing = (await tx.get(idem)).data();
      if (existing)
        return { id: existing.order };
      const n = now(), start = Date.parse(v.date + 'T' + v.time + ':00+07:00');
      check(start > n && start <= n + 32 * 24 * HOUR && minutes >= 420 && minutes < 1200, 'Chọn lịch tương lai từ 07:00 đến 19:59, trong 31 ngày.');
      const [sr, ar] = await Promise.all([
        tx.get(ref('services', sid)),
        tx.get(ref('addresses', aid))
      ]);
      const svc = sr.data(), ad = ar.data();
      check(svc?.active && ad?.userId === a.uid, 'Dịch vụ hoặc địa chỉ không còn hợp lệ.');
      const hours = whole(svc.unit === 'giờ' ? v.hours : svc.duration, 1, 8, 'Thời lượng từ 1 đến 8 giờ.');
      const total = whole(svc.price * (svc.unit === 'giờ' ? hours : 1), 1, 9999999999, 'Đơn giá chưa hợp lệ.');
      const loc = [
          ad.detail,
          ad.area
        ].filter(Boolean).join(', '), coords = point(ad.point);
      const confirmedPoint = point(v.confirmedPoint);
      check(coords?.lat === confirmedPoint?.lat && coords?.lng === confirmedPoint?.lng, 'Ghim địa chỉ đã thay đổi. Chọn lại vị trí trước khi đặt.');
      check((String(ad.detail ?? '').trim().length >= 5 || coords) && loc && v.confirmedAddress === loc && v.total === total, 'Giá hoặc địa chỉ đã thay đổi. Kiểm tra lại trước khi đặt.');
      if (target) {
        const [p, app, user] = await Promise.all([
          tx.get(ref('worker_profiles', target)),
          tx.get(ref('worker_applications', target)),
          tx.get(ref('users', target))
        ]);
        check(user.data()?.status === 'active' && coords && optionAllowed(p.data(), app.data(), sid, v.date, v.time, hours, coords), 'Người đã chọn hiện không trống, ngoài phạm vi hoặc không làm trong ca này.');
      }
      const day = dayString(n), countRef = ref('order_sequences', day), seq = ((await tx.get(countRef)).data()?.last ?? 0) + 1;
      const id = orderCode(n, seq), expiresAtMs = n + HOUR;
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
        area: ad.area,
        contactName: ad.contact,
        contactPhone: ad.phone,
        entryNote: ad.note ?? '',
        date: v.date,
        time: v.time,
        duration: hours,
        total,
        scheduledAt: Timestamp.fromMillis(start),
        createdAt: new Date(n).toISOString(),
        expiresAtMs,
        timeline: { pending: n },
        status: 'pending',
        paymentMethod: v.method,
        paymentStatus: 'unpaid',
        bank: bank ?? null
      };
      tx.create(ref('orders', id), o);
      tx.create(idem, { order: id });
      tx.set(countRef, { last: seq });
      tx.set(ref('offer_expiries', id), { deadline: expiresAtMs });
      tx.set(target ? invites(target, id) : ref('job_offers', id), publicOffer(o));
      notify(tx, a.uid, 'Đặt lịch thành công', 'Đơn ' + id + ' đang chờ nhận.', id + '-placed', id);
      if (target)
        notify(tx, target, 'Bạn có lời mời nhận việc', 'Xem thời gian và khu vực trước khi phản hồi.', id + '-invite', id);
      return { id };
    });
  }
  async function expire(id) {
    await db.runTransaction(async tx => {
      const r = ref('orders', id), o = (await tx.get(r)).data();
      if (!o || o.status !== 'pending') {
        tx.delete(ref('offer_expiries', id));
        return;
      }
      if (!o.expiresAtMs || o.expiresAtMs > now())
        return;
      dropOffer(tx, id, o);
      tx.update(r, {
        status: 'cancelled',
        cancelReason: 'expired',
        preferred: null,
        'timeline.cancelled': now()
      });
      notify(tx, o.customerId, 'Đơn đã tự hủy', 'Không có người nhận trong một giờ kể từ khi đặt.', id + '-expired', id);
      if (o.preferred)
        notify(tx, o.preferred, 'Lời mời đã hết hạn', 'Đơn ' + id + ' đã đóng.', id + '-expired-invite', id);
    });
  }
  async function sweep() {
    const q = await db.collection('offer_expiries').where('deadline', '<=', now()).orderBy('deadline').limit(100).get();
    for (const d of q.docs)
      await expire(d.id);
    return q.size;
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
          awaitingPayment: 'Đã làm xong, chờ thanh toán',
          completed: 'Đã thanh toán và hoàn thành',
          cancelled: 'Đã hủy đơn'
        };
        for (const uid of new Set([
            o.customerId,
            wid ?? (op === 'accept' ? a.uid : null)
          ].filter(Boolean)))
          notify(tx, uid, names[s], 'Đơn ' + id, id + '-' + s, id);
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
        const newer = o.inAppVersion === 2;
        check(o.status === 'pending' && (!o.preferred || o.preferred === a.uid) && (!newer || n < o.expiresAtMs), 'Đơn đã có người nhận hoặc đã hết hạn.');
        const [p, app, assigned] = await Promise.all([
          tx.get(ref('worker_profiles', a.uid)),
          tx.get(ref('worker_applications', a.uid)),
          tx.get(db.collection('orders').where('workerId', '==', a.uid))
        ]);
        const start = millis(o.scheduledAt) || Date.parse(o.date + 'T' + o.time + ':00+07:00');
        check(start > n && optionAllowed(p.data(), app.data(), o.serviceId, o.date, o.time, o.duration, o.point) && !p.data()?.activeOrder && !assigned.docs.some(d => busyOrder(d.data())), 'Bạn chưa trống lịch, ngoài phạm vi làm việc hoặc đơn đã qua giờ.');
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
        tx.update(p.ref, {
          presence: 'assigned',
          activeOrder: id
        });
      } else if ([
          'enroute',
          'arrived',
          'working',
          'finish'
        ].includes(op)) {
        role(a, 'worker');
        const from = {
          enroute: 'accepted',
          arrived: 'enroute',
          working: 'arrived',
          finish: 'working'
        };
        check(mine && o.status === from[op], 'Không thể bỏ qua bước hoặc thao tác trên đơn người khác.');
        const p = ref('worker_profiles', a.uid);
        if (op === 'finish') {
          if (v.proof)
            tx.set(ref('order_proofs', id), {
              ...workers.imageData(v.proof),
              at: n,
              workerId: a.uid,
              customerId: o.customerId
            });
          update('awaitingPayment', {
            workEnd: n,
            hasProof: !!v.proof
          });
          tx.update(p, {
            activeOrder: null,
            presence: 'free'
          });
        } else {
          update(op, op === 'working' ? { workStart: n } : {});
          tx.update(p, { presence: op === 'working' ? 'working' : 'assigned' });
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
    const d = (await ref('order_proofs', id).get()).data();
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
    sweep,
    proof,
    paymentQR
  };
}
module.exports = { createOrders };
