const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const bcrypt = require('bcryptjs');

const prisma = require('../src/lib/prisma');
const authController = require('../src/controllers/authController');
const { createRateLimiter } = require('../src/middlewares/rateLimit');
const { normalizePhone, isValidPhone } = require('../src/lib/phone');

function createRes() {
  return {
    statusCode: 200,
    headers: {},
    body: null,
    set(key, value) {
      this.headers[key] = value;
      return this;
    },
    status(code) {
      this.statusCode = code;
      return this;
    },
    json(payload) {
      this.body = payload;
      return this;
    },
  };
}

test('normalizePhone and isValidPhone handle Thai and E.164 numbers', () => {
  assert.equal(normalizePhone('+66 81-234-5678'), '0812345678');
  assert.equal(normalizePhone('081 234 5678'), '0812345678');
  assert.equal(isValidPhone('0812345678'), true);
  assert.equal(isValidPhone('123'), false);
});

test('requestPasswordReset returns generic message when account does not exist', async () => {
  const originalFindFirst = prisma.user.findFirst;
  prisma.user.findFirst = async () => null;

  try {
    const req = { body: { identifier: 'missing@example.com' } };
    const res = createRes();
    await authController.requestPasswordReset(req, res);

    assert.equal(res.statusCode, 200);
    assert.equal(
      res.body.message,
      'หากพบบัญชีที่ตรงกับข้อมูล ระบบได้ส่งรหัสยืนยันไปยังช่องทางที่ลงทะเบียนไว้แล้ว',
    );
  } finally {
    prisma.user.findFirst = originalFindFirst;
  }
});

test('requestPasswordReset hashes code, sets expiration, and returns generic message for existing user', async () => {
  const originalFindFirst = prisma.user.findFirst;
  const originalTransaction = prisma.$transaction;

  let createdTokenData = null;
  prisma.user.findFirst = async () => ({
    id: 7,
    email: 'user@example.com',
    phone: '0812345678',
    active: true,
  });
  prisma.$transaction = async (fn) =>
    fn({
      passwordResetToken: {
        updateMany: async () => ({ count: 0 }),
        create: async ({ data }) => {
          createdTokenData = data;
          return { id: 1, ...data };
        },
      },
    });

  try {
    const req = { body: { identifier: '081-234-5678' } };
    const res = createRes();
    await authController.requestPasswordReset(req, res);

    assert.equal(res.statusCode, 200);
    assert.equal(
      res.body.message,
      'หากพบบัญชีที่ตรงกับข้อมูล ระบบได้ส่งรหัสยืนยันไปยังช่องทางที่ลงทะเบียนไว้แล้ว',
    );
    assert.ok(createdTokenData);
    assert.equal(createdTokenData.channel, 'sms');
    assert.equal(createdTokenData.target, '0812345678');
    assert.equal(createdTokenData.codeHash.length, 64);
    assert.ok(createdTokenData.expiresAt instanceof Date);
    assert.ok(createdTokenData.expiresAt.getTime() > Date.now());
  } finally {
    prisma.user.findFirst = originalFindFirst;
    prisma.$transaction = originalTransaction;
  }
});

test('confirmPasswordReset increments attempts on wrong code and locks after max attempts', async () => {
  const originalUserFindFirst = prisma.user.findFirst;
  const originalTokenFindFirst = prisma.passwordResetToken.findFirst;
  const originalTokenUpdate = prisma.passwordResetToken.update;

  let attempts = 4;
  prisma.user.findFirst = async () => ({ id: 7, active: true });
  prisma.passwordResetToken.findFirst = async () => ({
    id: 10,
    userId: 7,
    codeHash: crypto.createHash('sha256').update('123456').digest('hex'),
    attempts,
    expiresAt: new Date(Date.now() + 60_000),
    usedAt: null,
  });
  prisma.passwordResetToken.update = async () => {
    attempts += 1;
    return { id: 10, attempts };
  };

  try {
    const res1 = createRes();
    await authController.confirmPasswordReset(
      { body: { identifier: 'user@example.com', code: '000000', newPassword: 'newpassword123' } },
      res1,
    );
    assert.equal(res1.statusCode, 400);
    assert.equal(attempts, 5);

    const res2 = createRes();
    await authController.confirmPasswordReset(
      { body: { identifier: 'user@example.com', code: '123456', newPassword: 'newpassword123' } },
      res2,
    );
    assert.equal(res2.statusCode, 429);
  } finally {
    prisma.user.findFirst = originalUserFindFirst;
    prisma.passwordResetToken.findFirst = originalTokenFindFirst;
    prisma.passwordResetToken.update = originalTokenUpdate;
  }
});

test('confirmPasswordReset updates password and marks token used on valid code', async () => {
  const originalUserFindFirst = prisma.user.findFirst;
  const originalTokenFindFirst = prisma.passwordResetToken.findFirst;
  const originalTransaction = prisma.$transaction;

  let updatedPasswordHash = null;
  let markedUsedAt = null;

  prisma.user.findFirst = async () => ({ id: 7, active: true });
  prisma.passwordResetToken.findFirst = async () => ({
    id: 11,
    userId: 7,
    codeHash: crypto.createHash('sha256').update('654321').digest('hex'),
    attempts: 0,
    expiresAt: new Date(Date.now() + 60_000),
    usedAt: null,
  });
  prisma.$transaction = async (fn) =>
    fn({
      user: {
        update: async ({ data }) => {
          updatedPasswordHash = data.passwordHash;
          return { id: 7 };
        },
      },
      passwordResetToken: {
        update: async ({ data }) => {
          markedUsedAt = data.usedAt;
          return { id: 11 };
        },
      },
    });

  try {
    const res = createRes();
    await authController.confirmPasswordReset(
      { body: { identifier: 'user@example.com', code: '654321', newPassword: 'newpassword123' } },
      res,
    );
    assert.equal(res.statusCode, 200);
    assert.equal(res.body.message, 'เปลี่ยนรหัสผ่านสำเร็จ');
    assert.ok(await bcrypt.compare('newpassword123', updatedPasswordHash));
    assert.ok(markedUsedAt instanceof Date);
  } finally {
    prisma.user.findFirst = originalUserFindFirst;
    prisma.passwordResetToken.findFirst = originalTokenFindFirst;
    prisma.$transaction = originalTransaction;
  }
});

test('createRateLimiter blocks requests over limit with 429', () => {
  const limiter = createRateLimiter({ windowMs: 60_000, max: 2, keyGenerator: () => 'test-key' });
  let nextCalls = 0;
  const next = () => {
    nextCalls += 1;
  };

  limiter({ ip: '127.0.0.1' }, createRes(), next);
  limiter({ ip: '127.0.0.1' }, createRes(), next);
  const res3 = createRes();
  limiter({ ip: '127.0.0.1' }, res3, next);

  assert.equal(nextCalls, 2);
  assert.equal(res3.statusCode, 429);
  assert.ok(res3.headers['Retry-After']);
});
