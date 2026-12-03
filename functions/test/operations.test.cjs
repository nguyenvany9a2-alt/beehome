'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID, generateKeyPairSync} = require('node:crypto');
const {initializeApp, deleteApp, cert} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {createService} = require('../operations/service.cjs');
const {HOUR, dayString, publicPoint, fits, vietQR} = require('../operations/domain.cjs');
const local = /^(127\.0\.0\.1|localhost):\d+$/.test(process.env.FIRESTORE_EMULATOR_HOST ?? '');
const image = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=', 'base64').toString('base64');
test('Ca làm, giờ nghỉ và tọa độ khu vực', () => {
  const plan = {
    days: [
      1,
      2,
      3,
      4,
      5
    ],
    windows: [
      {
        start: '08:00',
        end: '12:00'
      },
      {
        start: '13:00',
        end: '17:00'
      }
    ],
    daysOff: ['2027-01-05']
  };
  assert.equal(fits(plan, '2027-01-04', '08:00', 4), true);
  assert.equal(fits(plan, '2027-01-04', '11:00', 2), false);
  assert.equal(fits(plan, '2027-01-05', '08:00', 1), false);
  assert.deepEqual(publicPoint({
    lat: 10.763456,
    lng: 106.691234
  }), {
    lat: 10.76,
    lng: 106.69
  });
});
test('Quy trình sau giữa kỳ trên Firestore Emulator', {
  skip: !local,
  timeout: 120000
}, async t => {
  const project = process.env.GCLOUD_PROJECT ?? 'demo-beehome-dec';
  assert.match(project, /^demo-/);
  const {privateKey} = generateKeyPairSync('rsa', {
    modulusLength: 2048,
    privateKeyEncoding: {
      type: 'pkcs8',
      format: 'pem'
    },
    publicKeyEncoding: {
      type: 'spki',
      format: 'pem'
    }
  });
  const credential = cert({
    projectId: project,
    clientEmail: 'qa@' + project + '.iam.gserviceaccount.com',
    privateKey
  });
  const app = initializeApp({
    projectId: project,
    credential
  }, randomUUID());
  const db = getFirestore(app), ns = randomUUID().slice(0, 8);
  let n = Date.parse('2027-01-04T07:00:00+07:00');
  const bank = {
    id: 'test',
    bank: 'Testing',
    holder: 'TEST',
    bin: '970000',
    number: '100000',
    route: '0010A0000007270120000697000001061000000208QRIBFTTA'
  };
  const srv = createService(db, [bank], () => n), u = label => ns + '-' + label;
  const call = (who, act, v) => srv.call({
    uid: u(who),
    role: who === 'admin' ? 'admin' : undefined
  }, act, v);
  const doc = async path => (await db.doc(path).get()).data();
  const service = u('svc'), address = u('addr');
  const point = {
    lat: 10.763451,
    lng: 106.690001
  };
  const base = {
    name: 'Người làm',
    phone: '0900000000',
    birth: '1998-01-04',
    address: '12 đường trong dữ liệu kiểm thử',
    area: 'Khu vực A',
    radius: 30,
    point,
    experience: 'Hai năm',
    bio: 'Vệ sinh nhà ở',
    allSkills: false,
    skills: [service],
    days: [
      1,
      2,
      3,
      4,
      5,
      6,
      7
    ],
    windows: [
      {
        start: '07:00',
        end: '12:00'
      },
      {
        start: '13:00',
        end: '19:00'
      }
    ],
    daysOff: [],
    agreed: true
  };
  const booking = (opts = {}) => ({
    requestKey: randomUUID(),
    service,
    address,
    date: '2027-01-05',
    time: '09:00',
    hours: 2,
    total: 200000,
    confirmedPoint: point,
    confirmedAddress: 'Số 22, Khu vực A',
    method: 'cod',
    ...opts
  });
  const action = (w, id, op, extra = {}) => call(w, 'orderAction', {
    id,
    action: op,
    ...extra
  });
  async function enroll(w) {
    await call(w, 'saveApplication', {
      form: base,
      submit: false
    });
    await assert.rejects(call(w, 'saveApplication', {
      form: base,
      submit: true
    }), /Thiếu/);
    for (const k of [
        'portrait',
        'identity',
        'health',
        'resume'
      ])
      await call(w, 'uploadEvidence', {
        kind: k,
        data: image
      });
    await call(w, 'saveApplication', {
      form: base,
      submit: true
    });
    await call('admin', 'decide', {
      uid: u(w),
      decision: 'offer',
      amount: 6000000,
      note: 'Lương tháng'
    });
    await call(w, 'decide', {
      uid: u(w),
      decision: 'counter',
      amount: 7000000,
      note: 'Đề nghị lại'
    });
    await call('admin', 'decide', {
      uid: u(w),
      decision: 'offer',
      amount: 6800000,
      note: 'Thống nhất'
    });
    const d = await call(w, 'application', { uid: u(w) });
    await call(w, 'decide', {
      uid: u(w),
      decision: 'agree',
      offerId: d.offer.id
    });
    await call(w, 'presence', { value: 'free' });
  }
  try {
    for (const [who, role] of [
        [
          'cust',
          'customer'
        ],
        [
          'other',
          'customer'
        ],
        [
          'one',
          'worker'
        ],
        [
          'two',
          'worker'
        ],
        [
          'old',
          'worker'
        ],
        [
          'admin',
          'admin'
        ]
      ]) {
      await db.doc('users/' + u(who)).set({
        role,
        name: who,
        status: 'active'
      });
    }
    await db.doc('services/' + service).set({
      name: 'Dọn nhà',
      active: true,
      price: 100000,
      duration: 2,
      unit: 'giờ'
    });
    await db.doc('addresses/' + address).set({
      userId: u('cust'),
      contact: 'Khách',
      phone: '0900000000',
      detail: 'Số 22',
      area: 'Khu vực A',
      point
    });
    await db.doc('worker_profiles/' + u('old')).set({ approval: 'approved' });
    let id, second;
    await t.test('Nộp đủ hồ sơ, thương lượng lương hai chiều, chọn giờ nghỉ', async () => {
      await enroll('one');
      await enroll('two');
      await assert.rejects(call('cust', 'readEvidence', {
        uid: u('one'),
        kind: 'health'
      }), /quyền/);
      assert.ok((await call('admin', 'readEvidence', {
        uid: u('one'),
        kind: 'health'
      })).data);
      assert.equal((await call('one', 'application', {})).salary, 6800000);
      const dir = await call('cust', 'directory', {
        service,
        date: '2027-01-05',
        time: '11:00',
        hours: 2,
        point
      });
      assert.ok(!dir.items.find(w => w.id === u('one')));
      const all = await call('cust', 'directory', {});
      assert.deepEqual(all.items.find(w => w.id === u('one')).point, publicPoint(point));
      assert.ok(!JSON.stringify(all.items).includes(base.address));
    });
    await t.test('Đơn có người ưu tiên, gửi lặp và từ chối rồi mở lại', async () => {
      const req = booking({ preferred: u('one') });
      id = (await call('cust', 'book', req)).id;
      assert.match(id, /^BH-20270104-\d{5,}$/);
      assert.equal((await call('cust', 'book', req)).id, id);
      assert.ok(!await doc('job_offers/' + id));
      await assert.rejects(action('two', id, 'accept'), /Đơn đã/);
      await assert.rejects(action('one', id, 'decline', { reasons: [] }), /Chọn lý do/);
      const original = (await doc('orders/' + id)).expiresAtMs;
      await action('one', id, 'decline', { reasons: ['distance'] });
      assert.equal((await doc('job_offers/' + id)).expiresAtMs, original);
      assert.ok(!JSON.stringify(await doc('job_offers/' + id)).includes('Số 22'));
    });
    await t.test('Hai người nhận cùng lúc, giữ một người và chặn hồ sơ cũ', async () => {
      await assert.rejects(action('old', id, 'accept'), /chưa trống/);
      const race = await Promise.allSettled([
        action('one', id, 'accept'),
        action('two', id, 'accept')
      ]);
      assert.equal(race.filter(r => r.status === 'fulfilled').length, 1);
      const o = await doc('orders/' + id);
      assert.equal(o.status, 'accepted');
      assert.ok([
        u('one'),
        u('two')
      ].includes(o.workerId));
    });
    await t.test('Hành trình, giờ thực tế, ảnh và tiền mặt cuối ca', async () => {
      const worker = (await doc('orders/' + id)).workerId.slice(ns.length + 1);
      await assert.rejects(action(worker, id, 'finish'), /bỏ qua/);
      for (const op of [
          'enroute',
          'arrived',
          'working'
        ])
        await action(worker, id, op);
      n += 45 * 60000;
      await action(worker, id, 'finish', { proof: image });
      await assert.rejects(call('other', 'proof', { id }), /quyền/);
      assert.equal((await call('cust', 'proof', { id })).data, image);
      await action(worker, id, 'payCash');
      await assert.rejects(action(worker, id, 'payCash'));
      await action(worker, id, 'remit');
      await action('admin', id, 'receive');
      assert.equal((await doc('payments/' + id)).settlement, 'settled');
      await call('cust', 'review', {
        id,
        stars: 5,
        comment: 'Làm kỹ.',
        publish: true
      });
      const info = await call('other', 'workerDetails', { uid: u(worker) });
      assert.ok(info.hours >= 0.75);
      assert.equal(info.reviews[0].comment, 'Làm kỹ.');
      assert.equal(info.salary, undefined);
      const privateReview = db.doc('reviews/' + u('private-review'));
      await privateReview.set({workerId: u(worker), stars: 4, comment: 'Nhận xét riêng'});
      try {
        for (const viewer of ['admin', worker, 'other']) {
          const publicProfile = await call(viewer, 'workerDetails', {uid: u(worker), publicOnly: true});
          assert.deepEqual(publicProfile, info);
        }
        const ownStats = await call(worker, 'workerDetails', {});
        assert.ok(ownStats.reviews.some(r => r.comment === 'Nhận xét riêng'));
        assert.ok(Array.isArray(ownStats.history));
      } finally {
        await privateReview.delete();
      }
      await call('admin', 'bonus', {
        uid: u(worker),
        amount: 150000,
        period: '2027-01',
        note: 'Được khách đánh giá tốt',
        requestKey: randomUUID()
      });
      assert.equal((await call(worker, 'workerDetails', {})).bonuses[0].amount, 150000);
    });
    await t.test('QR đúng đơn, chờ sao kê, chỉ quản lý được xác nhận', async () => {
      second = (await call('cust', 'book', booking({
        method: 'bank',
        bank: 'test'
      }))).id;
      for (const op of [
          'accept',
          'enroute',
          'arrived',
          'working',
          'finish'
        ])
        await action('one', second, op);
      const qr = await call('cust', 'paymentQR', { id: second });
      assert.equal(qr.amount, 200000);
      assert.equal(qr.memo, second);
      assert.equal(qr.qr, vietQR(bank, 200000, second));
      assert.ok(qr.pattern.length >= 21);
      await action('cust', second, 'reportTransfer');
      assert.ok(!await doc('payments/' + second));
      await assert.rejects(action('cust', second, 'approveTransfer', {
        reference: 'TX-ABC',
        amount: 200000,
        bank: 'test'
      }), /Vai trò/);
      await assert.rejects(action('admin', second, 'approveTransfer', {
        reference: 'TX-ABC',
        amount: 1,
        bank: 'test'
      }), /khớp/);
      await action('admin', second, 'approveTransfer', {
        reference: ns + '-TX',
        amount: 200000,
        bank: 'test'
      });
      assert.equal((await doc('payments/' + second)).settlement, 'bankVerified');
    });
    await t.test('Hạn đúng 60 phút dù đã trả về danh sách, quét bù và thông báo', async () => {
      const id = (await call('cust', 'book', booking({ preferred: u('one') }))).id;
      n += 50 * 60000;
      await action('one', id, 'decline', { reasons: ['endShift'] });
      n += 10 * 60000;
      await assert.rejects(action('two', id, 'accept'), /hết hạn/);
      await srv.sweep();
      assert.equal((await doc('orders/' + id)).cancelReason, 'expired');
      assert.ok(!await doc('job_offers/' + id));
      const r = await call('admin', 'announce', {
        audience: 'worker',
        title: 'Nghỉ lễ',
        body: 'Thay đổi ca làm.',
        requestKey: randomUUID()
      });
      await srv.dispatch();
      await srv.dispatch();
      assert.equal((await doc('admin_broadcasts/' + r.id)).progress, 'done');
      const notices = await db.collection('notifications').where('title', '==', 'Nghỉ lễ').get();
      assert.ok(notices.docs.some(d => d.data().userId === u('one')));
      assert.ok(!notices.docs.some(d => d.data().userId === u('cust')));
      const stats = await call('admin', 'stats', { period: '2027-01' });
      assert.ok(stats.cash >= 200000 && stats.bank >= 200000);
    });
  } finally {
    await db.terminate();
    await deleteApp(app);
  }
});
