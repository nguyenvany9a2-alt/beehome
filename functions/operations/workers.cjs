'use strict';
const {
  evidenceKinds,
  requireThat: check,
  str,
  key,
  whole,
  cleanApplication,
  validateSubmission,
  publicPoint,
  point,
  clock,
  dayString,
  millis
} = require('./domain.cjs');

const {seriesDates, eligible, ratingSummary, matchScore} = require('./planning.cjs');
function createWorkers(ctx) {
  const {db, now, role, atomic, notify} = ctx;
  const ref = (col, id) => db.collection(col).doc(id);
  const fileRef = (uid, kind) => ref('worker_applications', uid).collection('files').doc(kind);
  function kindOf(k) {
    check(evidenceKinds.includes(k), 'Loại giấy tờ không hợp lệ.', 400);
    return k;
  }
  function imageData(s) {
    check(typeof s === 'string' && s.length <= 955736 && /^[A-Za-z0-9+/]+={0,2}$/.test(s), 'Ảnh phải nhỏ hơn 700 KiB.', 400);
    const bytes = Buffer.from(s, 'base64');
    const jpeg = bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255;
    const png = bytes.subarray(0, 8).toString('hex') === '89504e470d0a1a0a';
    const webp = bytes.subarray(0, 4).toString() === 'RIFF' && bytes.subarray(8, 12).toString() === 'WEBP';
    check(bytes.length >= 32 && bytes.length <= 700 * 1024 && (jpeg || png || webp), 'Chọn ảnh JPG, PNG hoặc WebP dưới 700 KiB.', 400);
    return {
      bytes,
      type: jpeg ? 'image/jpeg' : png ? 'image/png' : 'image/webp'
    };
  }
  async function save(a, v) {
    role(a, 'worker');
    const form = cleanApplication(v.form);
    return atomic(a, async tx => {
      const r = ref('worker_applications', a.uid), old = (await tx.get(r)).data() ?? {};
      check([
        'draft',
        'changes',
        'approved'
      ].includes(old.stage ?? 'draft'), 'Hồ sơ đang chờ quản lý hoặc đang thương lượng.');
      const files = old.files ?? [];
      if (v.submit === true) {
        const services = await tx.get(db.collection('services').where('active', '==', true));
        validateSubmission(form, files, new Set(services.docs.map(d => d.id)), now());
      }
      const stage = v.submit === true ? 'submitted' : 'draft';
      tx.set(r, {
        form,
        files,
        stage,
        owner: a.uid,
        updated: now(),
        reason: '',
        offer: null
      }, { merge: true });
      tx.set(ref('worker_profiles', a.uid), {
        name: form.name || a.name,
        approval: v.submit === true ? 'pending' : 'draft',
        presence: 'resting',
        version: 2,
        area: form.area,
        skills: '',
        bio: '',
        experience: '',
        publicPoint: null,
        reason: ''
      }, { merge: true });
      return { stage };
    });
  }
  async function upload(a, v) {
    role(a, 'worker');
    const kind = kindOf(v.kind), file = imageData(v.data);
    return atomic(a, async tx => {
      const r = ref('worker_applications', a.uid), app = (await tx.get(r)).data() ?? {};
      check([
        'draft',
        'changes'
      ].includes(app.stage ?? 'draft'), 'Lưu bản nháp mới trước khi đổi minh chứng.');
      tx.set(fileRef(a.uid, kind), {
        ...file,
        updated: now()
      });
      tx.set(r, {
        owner: a.uid,
        stage: app.stage ?? 'draft',
        files: [...new Set([
            ...app.files ?? [],
            kind
          ])],
        updated: now()
      }, { merge: true });
      return { ok: true };
    });
  }
  async function readFile(a, v) {
    const uid = key(v.uid);
    check(uid === a.uid || a.role === 'admin', 'Không có quyền xem minh chứng.', 403);
    const f = (await fileRef(uid, kindOf(v.kind)).get()).data();
    check(f, 'Không tìm thấy ảnh.', 404);
    return { data: f.bytes.toString('base64') };
  }
  async function application(a, v) {
    const uid = key(v.uid ?? a.uid);
    check(uid === a.uid && a.role === 'worker' || a.role === 'admin', 'Không có quyền.', 403);
    const doc = (await ref('worker_applications', uid).get()).data() ?? {
      stage: 'draft',
      files: []
    };
    const offers = await ref('worker_applications', uid).collection('negotiations').orderBy('at', 'desc').limit(30).get();
    return {
      ...doc,
      history: offers.docs.map(d => d.data())
    };
  }
  async function decide(a, v) {
    const uid = key(v.uid), action = v.decision;
    check([
      'offer',
      'return',
      'counter',
      'agree'
    ].includes(action), 'Thao tác không hợp lệ.', 400);
    if ([
        'offer',
        'return'
      ].includes(action))
      role(a, 'admin');
    else {
      role(a, 'worker');
      check(uid === a.uid, 'Không có quyền.', 403);
    }
    const note = str(v.note, 1000);
    if (action === 'return' || action === 'counter')
      check(note.length >= 3, 'Cần nhập lý do hoặc đề xuất.');
    const amount = [
      'offer',
      'counter'
    ].includes(action) ? whole(v.amount, 1, 999999999, 'Điền số lương tháng theo đồng.') : null;
    return atomic(a, async tx => {
      const r = ref('worker_applications', uid), app = (await tx.get(r)).data();
      check(app && ([
        'offer',
        'return'
      ].includes(action) ? [
        'submitted',
        'countered'
      ].includes(app.stage) : app.stage === 'offered'), 'Trạng thái hồ sơ đã thay đổi.');
      const w = ref('worker_profiles', uid), publicDoc = (await tx.get(w)).data() ?? {};
      const stage = {
        offer: 'offered',
        return: 'changes',
        counter: 'countered',
        agree: 'approved'
      }[action];
      if (action === 'agree')
        check(app.offer?.amount > 0 && v.offerId === app.offer.id, 'Mức lương đã thay đổi. Tải lại hồ sơ.');
      const event = r.collection('negotiations').doc();
      const patch = {
        stage,
        reason: note,
        updated: now()
      };
      if (action === 'offer')
        patch.offer = {
          id: event.id,
          amount,
          note,
          at: now()
        };
      if (action === 'agree') {
        const p = app.form, user = (await tx.get(ref('users', uid))).data();
        check(user?.status === 'active', 'Tài khoản đã bị khóa.');
        const catalog = await tx.get(db.collection('services').where('active', '==', true));
        const names = catalog.docs.filter(s => p.allSkills || p.skills.includes(s.id)).map(s => s.data().name);
        // Firestore transactions must finish reads before queuing writes.
        tx.set(w, {
          name: p.name,
          skills: names.join(', '),
          skillIds: p.skills,
          allSkills: p.allSkills,
          bio: p.bio,
          experience: p.experience,
          area: p.area,
          avatarUrl: user.avatarUrl ?? '',
          publicPoint: publicPoint(p.point),
          approval: 'approved',
          version: 2,
          presence: publicDoc.activeOrder ? 'assigned' : 'resting',
          reason: '',
          approvedAt: now()
        }, { merge: true });
        patch.salary = app.offer.amount;
        patch.agreedAt = now();
      } else if (action === 'return')
        tx.set(w, {
          approval: 'rejected',
          reason: note,
          presence: 'resting'
        }, { merge: true });
      tx.set(event, {
        action,
        note,
        amount: amount ?? app.offer?.amount ?? null,
        by: a.uid,
        at: now()
      });
      tx.set(r, patch, { merge: true });
      if (a.role === 'admin')
        notify(tx, uid, 'Hồ sơ nghề nghiệp', action === 'offer' ? 'Có đề nghị lương tháng mới. Mở hồ sơ để phản hồi.' : note, event.id);
      return { stage };
    });
  }
  async function presence(a, v) {
    role(a, 'worker');
    check([
      'free',
      'busy',
      'resting'
    ].includes(v.value), 'Trạng thái không hợp lệ.', 400);
    return atomic(a, async tx => {
      const r = ref('worker_profiles', a.uid), w = (await tx.get(r)).data();
      const app = (await tx.get(ref('worker_applications', a.uid))).data();
      check(app?.stage === 'approved' && !w?.activeOrder, 'Cần thống nhất lương và hoàn thành việc đang thực hiện.');
      tx.update(r, { presence: v.value });
      return { ok: true };
    });
  }
  async function directory(a, v) {
    let dates;
    if (v.service) {
      key(v.service);
      clock(v.time);
      whole(v.hours, 1, 8, 'Thời lượng không hợp lệ.');
      check(point(v.point), 'Cần ghim địa chỉ để tính khoảng cách.');
      dates = seriesDates(v);
    }
    const workers = await db.collection('worker_profiles').where('approval', '==', 'approved').get();
    const items = await Promise.all(workers.docs.map(async d => {
      const w = d.data(), person = (await ref('users', d.id).get()).data();
      if (person?.status !== 'active' || person.role !== 'worker')
        return null;
      const row = {
        id: d.id,
        name: w.name ?? '',
        area: w.area ?? '',
        skills: w.skills ?? '',
        bio: w.bio ?? '',
        experience: w.experience ?? '',
        avatarUrl: person.avatarUrl ?? '',
        point: w.publicPoint ?? null,
        presence: w.version === 2 ? w.presence : 'resting'
      };
      const totals = (await ref('rating_totals', d.id).get()).data();
      Object.assign(row, ratingSummary(w, totals));
      if (v.service) {
        if (!row.point) return null;
        const [app, assigned] = await Promise.all([
          ref('worker_applications', d.id).get(),
          db.collection('orders').where('workerId', '==', d.id).get()
        ]);
        const p = app.data();
        const jobs = assigned.docs.map(doc => ({...doc.data(), id: doc.id}));
        if (!p?.form?.point || !eligible(w, p, jobs, v, dates)) return null;
        Object.assign(row, matchScore(p.form, v, jobs, ratingSummary(w, totals)), {presence: 'free'});
      }
      return row;
    }));
    const result = items.filter(Boolean);
    if (v.service) {
      result.sort((a, b) => b.score - a.score || b.ratingCount - a.ratingCount || a.id.localeCompare(b.id));
      result.slice(0, 3).forEach((row, i) => { row.rank = i + 1; });
    }
    return { items: result };
  }
  async function workerDetails(a, v) {
    const uid = key(v.uid ?? a.uid);
    const privileged = v.publicOnly !== true && (a.role === 'admin' || uid === a.uid);
    const w = (await ref('worker_profiles', uid).get()).data();
    const person = (await ref('users', uid).get()).data();
    check(privileged || w?.approval === 'approved' && person?.status === 'active', 'Hồ sơ chưa được công bố.', 403);
    const [orders, reviews, totals] = await Promise.all([
      db.collection('orders').where('workerId', '==', uid).get(),
      db.collection(privileged ? 'reviews' : 'public_reviews').where('workerId', '==', uid).get(),
      ref('rating_totals', uid).get()
    ]);
    const list = orders.docs.map(d => ({
      id: d.id,
      ...d.data()
    }));
    const done = list.filter(o => o.status === 'completed'), time = list.filter(o => o.workStart && o.workEnd);
    const services = {};
    for (const o of done)
      services[o.serviceName] = (services[o.serviceName] ?? 0) + 1;
    const data = {
      jobs: list.length,
      completed: done.length,
      hours: time.reduce((t, o) => t + (o.workEnd - o.workStart) / 3600000, 0),
      missingTimes: done.filter(o => !o.workStart || !o.workEnd).length,
      services,
      ...ratingSummary(w, totals.data()),
      reviews: reviews.docs.map(d => ({
        stars: d.data().stars,
        comment: d.data().comment ?? '',
        date: dayString(millis(d.data().createdAt) || now())
      }))
    };
    if (privileged) {
      const [app, bonuses, payments] = await Promise.all([
        ref('worker_applications', uid).get(),
        db.collection('worker_bonuses').where('workerId', '==', uid).get(),
        db.collection('payments').where('workerId', '==', uid).get()
      ]);
      const cash = payments.docs.map(d => d.data()).filter(p => p.method === 'cod');
      data.cashOwed = cash.filter(p => p.settlement === 'owed').reduce((s, p) => s + p.amount, 0);
      data.cashSubmitted = cash.filter(p => p.settlement === 'submitted').reduce((s, p) => s + p.amount, 0);
      data.salary = app.data()?.salary ?? null;
      data.bonuses = bonuses.docs.map(d => d.data()).sort((a, b) => b.at - a.at);
      data.history = list.map(o => ({
        id: o.id,
        name: o.serviceName,
        date: o.date,
        status: o.status
      }));
    }
    return data;
  }
  return {
    save,
    upload,
    readFile,
    application,
    decide,
    presence,
    directory,
    workerDetails,
    imageData
  };
}
module.exports = { createWorkers };
