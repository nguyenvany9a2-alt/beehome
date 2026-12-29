'use strict';
const {requireThat: check, dayString, validDay, key, whole, str} = require('./domain.cjs');

function couponCode(input) {
  const code = str(input, 24).toUpperCase();
  check(/^[A-Z0-9][A-Z0-9_-]{2,23}$/.test(code),
    'Mã gồm 3–24 ký tự, bắt đầu bằng chữ hoặc số. Có thể dùng dấu - và _.', 400);
  return code;
}

// Giá của một buổi được tính từ cùng một bản ghi dịch vụ khi báo giá và khi đặt.
function servicePrice(service, requestedHours) {
  check(service?.active, 'Dịch vụ không còn hoạt động.');
  const hourly = service.unit === 'giờ';
  const hours = whole(hourly ? requestedHours : service.duration, 1, 8, 'Thời lượng từ 1 đến 8 giờ.');
  check(!hourly || hours >= service.duration, 'Thời lượng thấp hơn mức tối thiểu của dịch vụ.');
  const subtotal = whole(service.price * (hourly ? hours : 1), 1, 9999999999, 'Đơn giá chưa hợp lệ.');
  return {hours, subtotal};
}

async function quote(tx, db, code, subtotal, now) {
  const coupon = (await tx.get(db.collection('coupons').doc(code))).data();
  check(coupon, 'Mã giảm giá không tồn tại.');
  check(coupon.active, 'Mã giảm giá đang tạm dừng.');
  check(coupon.until >= dayString(now), 'Mã giảm giá đã hết hạn.');
  check(subtotal >= coupon.minimum,
    'Mã áp dụng cho mỗi buổi từ ' + coupon.minimum.toLocaleString('vi-VN') + 'đ.');
  const discount = coupon.type === 'percent'
    ? Math.floor(subtotal * coupon.value / 100)
    : coupon.value;
  check(Number.isSafeInteger(discount) && discount > 0 && discount < subtotal,
    'Mức giảm cần nhỏ hơn giá mỗi buổi. Hãy chọn mã khác.');
  return {couponCode: code, subtotal, discount, total: subtotal - discount};
}

function createCoupons({db, role, now, atomic}) {
  const coupons = db.collection('coupons');
  return {
    async createCoupon(a, v) {
      role(a, 'admin');
      const code = couponCode(v.code);
      const type = v.type;
      check(type === 'percent' || type === 'fixed', 'Chọn loại giảm giá.', 400);
      const value = type === 'percent'
        ? whole(v.value, 1, 99, 'Phần trăm giảm từ 1 đến 99.')
        : whole(v.value, 1, 9999999998, 'Số tiền giảm phải là số nguyên dương.');
      const minimum = whole(v.minimum ?? 0, 0, 9999999999, 'Giá tối thiểu không hợp lệ.');
      const until = v.until;
      return atomic(a, async tx => {
        const createdAt = now();
        check(validDay(until) && until >= dayString(createdAt), 'Hạn sử dụng phải từ hôm nay trở đi.', 400);
        const ref = coupons.doc(code);
        check(!(await tx.get(ref)).exists, 'Mã này đã tồn tại. Hãy chọn mã khác.');
        tx.create(ref, {code, type, value, minimum, until, active: true, createdAt, createdBy: a.uid});
        return {code};
      });
    },
    async setCouponActive(a, v) {
      role(a, 'admin');
      const code = couponCode(v.code);
      check(typeof v.active === 'boolean', 'Trạng thái mã chưa hợp lệ.', 400);
      return atomic(a, async tx => {
        const ref = coupons.doc(code);
        const item = (await tx.get(ref)).data();
        check(item, 'Mã giảm giá không tồn tại.', 404);
        check(!v.active || item.until >= dayString(now()), 'Mã giảm giá đã hết hạn.');
        tx.update(ref, {active: v.active});
        return {code, active: v.active};
      });
    },
    async listCoupons(a) {
      role(a, 'admin');
      const result = await coupons.orderBy('createdAt', 'desc').get();
      const today = dayString(now());
      return {items: result.docs.map(d => {
        const {code, type, value, minimum, until, active} = d.data();
        return {code, type, value, minimum, until, active, expired: until < today};
      })};
    },
    async quoteCoupon(a, v) {
      role(a, 'customer');
      const code = couponCode(v.code);
      const ref = db.collection('services').doc(key(v.service));
      return atomic(a, async tx => {
        const {subtotal} = servicePrice((await tx.get(ref)).data(), v.hours);
        check(v.total === subtotal, 'Giá đã thay đổi. Vui lòng chọn lại dịch vụ.');
        return quote(tx, db, code, subtotal, now());
      });
    }
  };
}

module.exports = {createCoupons, couponCode, quote, servicePrice};
