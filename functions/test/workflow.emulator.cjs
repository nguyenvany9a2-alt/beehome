'use strict';

const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const test = require('node:test');

// End users authenticate with the local Auth emulator. Only legacy fixtures and
// test operator provisioning use Admin credentials for this disposable project.
const project = process.env.GCLOUD_PROJECT || 'demo-beehome-refit';
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
const dbHost = process.env.FIRESTORE_EMULATOR_HOST;
const local = host => /^127\.0\.0\.1:\d+$/.test(host || '');
const enabled = project.startsWith('demo-') && local(authHost) && local(dbHost);

test('BeeHome • HTTP xác thực, quyền Firestore và hoàn tất đơn cũ', {skip: !enabled}, async t => {
  const { initializeApp, deleteApp, cert } = require('firebase-admin/app');
  const { getAuth } = require('firebase-admin/auth');
  const {generateKeyPairSync} = require('node:crypto');
  const {spawn} = require('node:child_process');
  const fs = require('node:fs');
  const os = require('node:os');
  const path = require('node:path');
  const {getFirestore, Timestamp} = require('firebase-admin/firestore');
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(),'beehome-test-'));
  t.after(()=>fs.rmSync(tmp,{recursive:true,force:true}));
  const {privateKey} = generateKeyPairSync('rsa',{modulusLength:2048,
    privateKeyEncoding:{type:'pkcs8',format:'pem'},publicKeyEncoding:{type:'spki',format:'pem'}});
  const localCredentials = {type:'service_account',project_id:project,
    client_email:'qa@'+project+'.iam.gserviceaccount.com',private_key:privateKey};
  const adc = path.join(tmp,'emulator.json');
  fs.writeFileSync(adc,JSON.stringify(localCredentials),{mode:0o600});
  const app = initializeApp({projectId: project,credential:cert(adc)},randomUUID());
  const db = getFirestore(app);
  t.after(() => deleteApp(app));
  const root = 'projects/'+project+'/databases/(default)/documents';
  const api = 'http://'+dbHost+'/v1/'+root;
  const prefix = randomUUID().slice(0,8);
  const pass = randomUUID();
  async function callAuth(action, data) {
    const res = await fetch('http://'+authHost+'/identitytoolkit.googleapis.com/v1/accounts:'+action+'?key=test',
      {method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({...data,returnSecureToken:true})});
    const result = await res.json();
    assert.equal(res.status,200,JSON.stringify(result.error));
    return result;
  }
  async function signup(name) {
    const email = name+'-'+prefix+'@example.invalid';
    const res = await callAuth('signUp',{email,password:pass});
    return {name,email,uid:res.localId,token:res.idToken};
  }
  function value(v) {
    if(v===null) return {nullValue:null};
    if(v instanceof Date) return {timestampValue:v.toISOString()};
    if(Array.isArray(v)) return {arrayValue:{values:v.map(value)}};
    if(typeof v==='object') return {mapValue:{fields:fields(v)}};
    if(typeof v==='boolean') return {booleanValue:v};
    if(typeof v==='number') return Number.isInteger(v)?{integerValue:String(v)}:{doubleValue:v};
    return {stringValue:v};
  }
  function fields(d) {return Object.fromEntries(Object.entries(d).map(([k,v])=>[k,value(v)]));}
  function put(path,d,patch=false) {
    const w={update:{name:root+'/'+path,fields:fields(d)}};
    if(patch) w.updateMask={fieldPaths:Object.keys(d)};
    return w;
  }
  const del = path=>({delete:root+'/'+path});
  async function commit(person,writes,want=200) {
    const r=await fetch(api+':commit',{method:'POST',headers:{'Content-Type':'application/json',Authorization:'Bearer '+person.token},body:JSON.stringify({writes})});
    const result=await r.json();
    if(want!==null) assert.equal(r.status,want, JSON.stringify(result.error));
    return r.status;
  }
  async function read(person,path,status) {
    const r=await fetch(api+'/'+path,{headers:person?{Authorization:'Bearer '+person.token}:{}});
    assert.equal(r.status,status,path+' '+r.status);
    return r.json();
  }
  async function query(person, collection, field, arg) {
    const structuredQuery={from:[{collectionId:collection}]};
    if(field) structuredQuery.where={fieldFilter:{field:{fieldPath:field},op:'EQUAL',
      value:field==='__name__'?{referenceValue:root+'/'+collection+'/'+arg}:value(arg)}};
    const headers={'Content-Type':'application/json'};
    if(person)headers.Authorization='Bearer '+person.token;
    const r=await fetch(api+':runQuery',{method:'POST',headers,body:JSON.stringify({structuredQuery})});
    const result=await r.json();
    assert.equal(r.status,200,collection+' '+JSON.stringify(result.error));
  }
  const profile = (p,role)=>({name:p.name,email:p.email,phone:'0900000000',role,status:'active',avatarUrl:'',createdAt:new Date().toISOString()});
  const workerProfile = p=>({name:p.name,skills:'',area:'TP. Hồ Chí Minh',experience:'',bio:'',approval:'draft',reason:'',rating:0,reviewCount:0});
  const [c,a,w,v] = await Promise.all(['customer','staff','worker1','worker2'].map(signup));
  await commit(a,[put('users/'+a.uid,profile(a,'customer'))]);
  await getAuth(app).setCustomUserClaims(a.uid,{role:'admin'});
  a.token=(await callAuth('signInWithPassword',{email:a.email,password:pass})).idToken;
  await commit(c,[put('users/'+c.uid,profile(c,'customer'))]);
  for(const p of [w,v]) {
    await commit(p,[put('users/'+p.uid,profile(p,'worker')),put('worker_profiles/'+p.uid,workerProfile(p))]);
  }
  const svc='test-'+prefix;
  await commit(a,[put('services/'+svc,{name:'Vệ sinh theo lịch',active:true,unit:'giờ',price:80000,duration:2,category:'Dọn nhà'})]);
  await read(null,'services/'+svc,200);
  await query(null,'services','active',true);
  for(const p of [c,w,a]){
    await query(p,'users',p===a?null:'__name__',p.uid);
    await query(p,'worker_profiles',p===a?null:p===w?'__name__':'approval',p===w?p.uid:'approved');
    for(const col of ['orders','payments','reviews']) await query(p,col,p===a?null:p===w?'workerId':'customerId',p.uid);
    await query(p,'notifications','userId',p.uid);
    await query(p,'rating_totals');
  }
  await query(c,'addresses','userId',c.uid);
  await commit(c,[put('users/'+c.uid,{role:'admin'},true)],403);
  await commit(c,[put('users/'+c.uid,{appearance:{scene:'corner',tint:'sage',scale:1.15,still:true}},true)]);
  const book='users/'+c.uid+'/settings/addressBook', addr='a-'+prefix, addr2='b-'+prefix;
  const address={userId:c.uid,label:'Nhà',contact:'Khách',phone:'0900000000',detail:'Địa chỉ kiểm thử',area:'TP. Hồ Chí Minh',note:'',default:true};
  await commit(c,[put('addresses/'+addr,address),put(book,{ids:[addr],defaultId:addr})]);
  await commit(c,[put('addresses/'+addr,{default:false},true),put('addresses/'+addr2,address),put(book,{ids:[addr,addr2],defaultId:addr2})]);
  await commit(c,[del('addresses/'+addr2),put('addresses/'+addr,{default:true},true),put(book,{ids:[addr],defaultId:addr})]);
  await read(w,'addresses/'+addr,403);
  // Khởi động máy chủ khi một lời mời sắp hết giờ, kể cả khi từng mất bản ghi hẹn giờ.
  const expiring = 'waiting-' + prefix;
  const due = Date.now() + 2500;
  await db.doc('orders/' + expiring).set({
    status:'pending', customerId:c.uid, workerId:null, preferred:w.uid, inAppVersion:2,
    createdAt:new Date(due - 3600000).toISOString()
  });
  const invite = db.doc('worker_invitations/' + w.uid + '/offers/' + expiring);
  await invite.set({status:'pending', expiresAtMs:due});
  const proc = spawn(process.execPath,[path.join(__dirname,'../operations/server.cjs'),'--project='+project],{
    env:{...process.env,PORT:'0',GOOGLE_APPLICATION_CREDENTIALS:adc,BEE_BANK_FILE:'',BEE_BIND:'127.0.0.1'},
    stdio:['ignore','pipe','pipe']});
  t.after(()=>proc.kill());
  const port = await new Promise((resolve,reject)=>{
    const timeout=setTimeout(()=>reject(new Error('Máy chủ kiểm thử chưa mở cổng.')),20000);
    let logs='';
    proc.stdout.on('data',d=>{
      logs+=d.toString();
      const m=/port (\d+) /.exec(logs);
      if(m){clearTimeout(timeout);resolve(m[1]);}
    });
    proc.once('exit',code=>{clearTimeout(timeout);reject(new Error('Máy chủ dừng với mã '+code));});
  });
  async function ops(person, action, data, status=200) {
    const r=await fetch('http://127.0.0.1:'+port+'/api/'+action,{
      method:'POST',headers:{'Content-Type':'application/json',...(person?{Authorization:'Bearer '+person.token}:{})},
      body:JSON.stringify(data)});
    const result=await r.json();
    assert.equal(r.status,status,action+' '+JSON.stringify(result));return result;
  }
  await ops(null,'application',{},401);
  await ops({token:'invalid'},'application',{},401);
  await ops(c,'stats',{},403);
  await ops(w,'application',{uid:v.uid},403);
  await ops(a,'application',{uid:w.uid});
  const day=new Date(Date.now()+86400000).toISOString().slice(0,10);
  const booking={service:svc,address:addr,date:day,time:'15:00',hours:2,total:160000,
    method:'cod',confirmedAddress:address.detail+', '+address.area,requestKey:randomUUID()};
  const {id}=await ops(c,'book',booking);
  assert.match(id,/^BH-\d{8}-\d{5,}$/);
  assert.equal((await ops(c,'book',booking)).id,id);
  const code = 'BEE' + prefix.toUpperCase();
  const coupon = {code, type:'fixed', value:20000, minimum:160000, until:day};
  await ops(c,'createCoupon',coupon,403);
  await ops(a,'createCoupon',coupon);
  await read(c,'coupons/'+code,403);
  await commit(c,[put('coupons/'+code,{value:1},true)],403);
  const quote = await ops(c,'quoteCoupon',{code,service:svc,hours:2,total:160000});
  assert.equal(quote.total,140000);
  const reduced = await ops(c,'book',{...booking,requestKey:randomUUID(),couponCode:code,
    discount:quote.discount,payable:quote.total});
  const priced = (await read(c,'orders/'+reduced.id,200)).fields;
  assert.equal(Number(priced.total.integerValue),140000);
  assert.equal(priced.couponCode.stringValue,code);
  await ops(c,'orderAction',{id:reduced.id,action:'cancel'});
  await read(w,'orders/'+id,403);
  await read(c,'orders/'+id,200);
  await read(w,'job_offers/'+id,403);
  await commit(w,[put('worker_profiles/'+w.uid,{approval:'approved',version:2},true)],403);
  await read(c,'worker_applications/'+w.uid+'/files/identity',403);
  await commit(c,[put('orders/test-'+prefix,{status:'pending'})],403);
  await commit(c,[put('payments/'+id,{amount:160000,status:'paid'})],403);
  await commit(c,[put('orders/'+id,{status:'completed',paymentStatus:'paid'},true)],403);
  await ops(c,'orderAction',{id,action:'cancel'});
  assert.equal((await read(c,'orders/'+id,200)).fields.status.stringValue,'cancelled');

  const stop = Date.now() + 8000;
  const waiting = db.doc('orders/' + expiring);
  while ((await waiting.get()).data().status === 'pending' && Date.now() < stop) {
    await new Promise(resolve => setTimeout(resolve, 100));
  }
  const expired = (await waiting.get()).data();
  assert.equal(expired.status, 'cancelled');
  assert.equal(expired.cancelReason, 'expired');
  assert.ok(expired.timeline.cancelled >= due);
  assert.equal((await invite.get()).exists, false);

  // A legacy worker may finish a job already assigned; accepting new work requires the new dossier.
  const oldId='legacy-'+prefix, date=Timestamp.now();
  await db.doc('worker_profiles/'+w.uid).update({approval:'approved'});
  await db.doc('orders/'+oldId).set({status:'accepted',workerId:w.uid,customerId:c.uid,total:160000,
    inAppVersion:1,paymentMethod:'cod',paymentStatus:'unpaid'});
  await db.doc('work_calendars/'+w.uid).set({orderId:oldId,position:0,jobs:[{id:oldId,start:date,end:date}]});
  const notes=(status,title)=>[w,c].map(p=>put('notifications/'+[oldId,status,p.uid].join('_'),{
    orderId:oldId,userId:p.uid,status,title,body:'Đơn '+oldId+' có cập nhật mới.',read:false,createdAt:new Date().toISOString()}));
  await commit(w,[put('orders/'+oldId,{status:'working'},true),...notes('working','Công việc đã bắt đầu')]);
  const receipt=put('payments/'+oldId,{orderId:oldId,customerId:c.uid,workerId:w.uid,amount:160000,method:'cod',status:'paid'});
  receipt.updateTransforms=[{fieldPath:'paidAt',setToServerValue:'REQUEST_TIME'}];
  await commit(w,[put('orders/'+oldId,{status:'completed',paymentStatus:'paid'},true),
    ...notes('completed','Công việc đã hoàn thành'),receipt,put('work_calendars/'+w.uid,{orderId:oldId,position:0,jobs:[]})]);
  await read(c,'payments/'+oldId,200);
  const review={id:oldId,stars:5,comment:'Tốt',publish:true};
  await ops(c,'review',review);
  await ops(c,'review',review,409);
  await read(c,'reviews/'+oldId,200);
  await commit(a,[put('users/'+w.uid,{status:'blocked'},true)]);
  await read(w,'orders/'+oldId,403);
  await ops(w,'application',{},403);
});
