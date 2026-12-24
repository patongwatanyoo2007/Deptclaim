const assert = require('node:assert/strict');
const test = require('node:test');

const createdRequests = [];
const prisma = {
  material: {
    findMany: async () => [{ category: 'วัสดุสำนักงาน' }],
    findUnique: async () => ({
      id: 1,
      name: 'กระดาษ A4',
      category: 'วัสดุสำนักงาน',
      unit: 'รีม',
      stdPrice: 120,
      active: true,
    }),
  },
  department: {
    findUnique: async () => ({ budgetLimit: 0 }),
  },
  request: {
    aggregate: async () => ({ _sum: { total: 0 } }),
  },
  $transaction: async (callback) =>
    callback({
      request: {
        create: async ({ data }) => {
          createdRequests.push(data);
          return {
            id: createdRequests.length,
            title: data.title,
            status: data.status,
            createdAt: new Date('2026-12-18T00:00:00.000Z'),
            requester: { name: 'ผู้ทดสอบ' },
            items: data.items.create,
          };
        },
      },
      requestLog: { create: async () => ({}) },
      user: { findMany: async () => [] },
      notification: { createMany: async () => ({ count: 0 }) },
    }),
};

const prismaPath = require.resolve('../src/lib/prisma');
require.cache[prismaPath] = {
  id: prismaPath,
  filename: prismaPath,
  loaded: true,
  exports: prisma,
};

const materialController = require('../src/controllers/materialController');
const requestController = require('../src/controllers/requestController');

function responseRecorder() {
  return {
    statusCode: 200,
    body: null,
    status(code) {
      this.statusCode = code;
      return this;
    },
    json(body) {
      this.body = body;
      return this;
    },
  };
}

test('material categories always include Other', async () => {
  const res = responseRecorder();
  await materialController.getMaterialCategories({}, res);

  assert.equal(res.statusCode, 200);
  assert.deepEqual(res.body.data.sort(), ['อื่นๆ', 'วัสดุสำนักงาน'].sort());
});

test('custom materials are persisted with the Other category and entered price', async () => {
  const res = responseRecorder();
  await requestController.createRequest(
    {
      body: {
        title: 'เบิกวัสดุอื่นๆ',
        items: [
          {
            name: 'หัวแปลง USB-C',
            category: 'อื่นๆ',
            qty: 2,
            unit: 'ชิ้น',
            price: 85,
          },
        ],
      },
      user: { id: 10, name: 'ผู้ทดสอบ' },
    },
    res,
  );

  assert.equal(res.statusCode, 201);
  assert.equal(createdRequests.at(-1).total, 170);
  assert.deepEqual(createdRequests.at(-1).items.create[0], {
    name: 'หัวแปลง USB-C',
    category: 'อื่นๆ',
    qty: 2,
    unit: 'ชิ้น',
    price: 85,
  });
});

test('catalog material requests use the backend standard price', async () => {
  const res = responseRecorder();
  await requestController.createRequest(
    {
      body: {
        title: 'เบิกกระดาษ',
        items: [
          {
            materialId: 1,
            name: 'กระดาษ A4',
            category: 'อื่นๆ',
            qty: 1,
            unit: 'แพ็ก',
            price: 1,
          },
        ],
      },
      user: { id: 10, name: 'ผู้ทดสอบ' },
    },
    res,
  );

  assert.equal(res.statusCode, 201);
  assert.equal(createdRequests.at(-1).total, 120);
  assert.deepEqual(createdRequests.at(-1).items.create[0], {
    name: 'กระดาษ A4',
    category: 'วัสดุสำนักงาน',
    qty: 1,
    unit: 'รีม',
    price: 120,
  });
});
