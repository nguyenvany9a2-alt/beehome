'use strict';
const {requireThat: check, str, whole, key, hash} = require('./domain.cjs');

function createSupport(ctx, workers) {
  const {db, atomic, now, notify, role} = ctx;

  function participant(a, order) {
    return (a.role === 'customer' && order.customerId === a.uid) ||
      (a.role === 'worker' && order.workerId === a.uid);
  }
  function orderAccess(a, v, handler) {
    const ref = db.collection('orders').doc(key(v.id));
    return atomic(a, async tx => {
      const order = (await tx.get(ref)).data();
      check(order && (participant(a, order) || a.role === 'admin'), 'Bạn không có quyền xem đơn này.', 403);
      return handler(tx, ref, order);
    });
  }

  async function messages(a, v) {
    return orderAccess(a, v, async (tx, ref, order) => {
      check(participant(a, order) && order.workerId, 'Cuộc trò chuyện chỉ dành cho hai bên của đơn đã nhận.', 403);
      let query = ref.collection('messages').orderBy('seq', 'desc');
      if (v.before != null) query = query.startAfter(whole(v.before, 1, Number.MAX_SAFE_INTEGER, 'Mốc tin nhắn không hợp lệ.'));
      const rows = await tx.get(query.limit(51));
      return {items: rows.docs.slice(0, 50).map(d => d.data()).reverse(), more: rows.size > 50};
    });
  }

  async function sendMessage(a, v) {
    const text = str(v.text, 1000);
    check(text, 'Nhập tin nhắn.');
    const id = hash(a.uid + '/' + key(v.requestKey));
    return orderAccess(a, v, async (tx, ref, order) => {
      check(participant(a, order) && order.workerId, 'Chỉ hai bên của đơn đã nhận được nhắn tin.', 403);
      const message = ref.collection('messages').doc(id);
      const prior = (await tx.get(message)).data();
      if (prior) {
        check(prior.text === text, 'Tin nhắn này đã được gửi.');
        return prior;
      }
      check(!['completed', 'cancelled'].includes(order.status), 'Cuộc trò chuyện đã đóng.');
      const seq = (order.chatSeq ?? 0) + 1;
      const row = {seq, text, from: a.uid, at: now()};
      tx.create(message, row);
      tx.update(ref, {chatSeq: seq, lastChatAt: row.at});
      const recipient = a.role === 'customer' ? order.workerId : order.customerId;
      notify(tx, recipient, 'Tin nhắn từ ' + a.name, 'Mở trò chuyện trong đơn ' + ref.id, 'chat-' + ref.id + '-' + seq, ref.id);
      return row;
    });
  }

  // Only the reporter and the manager can see the case or its attachment.
  function report(a, v) {
    const detail = str(v.detail, 1500);
    const topic = str(v.topic, 80);
    check(detail.length >= 5 && topic, 'Chọn lý do và mô tả cụ thể vấn đề.');
    const image = v.photo ? workers.imageData(v.photo) : null;
    return orderAccess(a, v, async (tx, ref, order) => {
      check(participant(a, order) && order.workerId, 'Chỉ người liên quan đến đơn đã nhận được gửi phản ánh.', 403);
      const ticket = ref.collection('reports').doc(a.role);
      const existing = (await tx.get(ticket)).data();
      const requestKey = key(v.requestKey);
      if (existing?.requestKey === requestKey) return {ok: true};
      check(!existing, 'Bạn đã gửi phản ánh cho đơn này.');
      tx.create(ticket, {
        requestKey, detail, topic, at: now(), from: a.uid, role: a.role,
        status: 'open', hasPhoto: !!image
      });
      if (image) tx.create(ticket.collection('files').doc('photo'), image);
      tx.update(ref, {['caseStates.' + a.role]: 'open'});
      notify(tx, a.uid, 'Đã tiếp nhận phản ánh', 'Đơn ' + ref.id, 'case-' + ref.id, ref.id);
      return {ok: true};
    });
  }

  function caseRef(a, ref, v) {
    const source = a.role === 'admin' ? v.source : a.role;
    check(['worker', 'customer'].includes(source), 'Chọn phản ánh cần xử lý.');
    return ref.collection('reports').doc(source);
  }
  function readReport(a, v) {
    return orderAccess(a, v, async (tx, ref) => {
      const ticket = caseRef(a, ref, v);
      const row = (await tx.get(ticket)).data();
      check(row && (a.role === 'admin' || row.from === a.uid), 'Không tìm thấy phản ánh.', 404);
      if (!v.photo) return row;
      const doc = (await tx.get(ticket.collection('files').doc('photo'))).data();
      check(doc, 'Chưa có ảnh đính kèm.', 404);
      return {data: doc.bytes.toString('base64')};
    });
  }
  function handleReport(a, v) {
    role(a, 'admin');
    return orderAccess(a, v, async (tx, ref) => {
      const ticket = caseRef(a, ref, v);
      const row = (await tx.get(ticket)).data();
      const next = {open: 'reviewing', reviewing: 'resolved'}[row?.status];
      check(next && v.status === next, 'Phản ánh đã thay đổi. Vui lòng mở lại.');
      const reply = str(v.reply, 1000);
      check(next !== 'resolved' || reply.length >= 3, 'Nhập hướng giải quyết.');
      tx.update(ticket, {status: next, reply, handledBy: a.uid, updatedAt: now()});
      tx.update(ref, {['caseStates.' + v.source]: next});
      notify(tx, row.from, next === 'resolved' ? 'Đã xử lý phản ánh' : 'Quản lý đang xem xét',
        'Đơn ' + ref.id, 'case-' + ref.id + '-' + next, ref.id);
      return {ok: true};
    });
  }
  return {messages, sendMessage, report, readReport, handleReport};
}
module.exports = {createSupport};

