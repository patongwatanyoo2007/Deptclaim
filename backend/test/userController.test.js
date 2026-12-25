const assert = require('node:assert/strict');
const bcrypt = require('bcryptjs');
const test = require('node:test');

const createdUsers = [];
let departmentName = 'เทคโนโลยีสารสนเทศ';
const prisma = {
  user: {
    findFirst: async () => null,
    create: async ({ data }) => {
      createdUsers.push(data);
      return {
        id: createdUsers.length,
        username: data.username,
        email: data.email,
        name: data.name,
        dept: data.dept,
        role: data.role,
        active: true,
      };
    },
  },
  department: {
    findFirst: async () => ({ name: departmentName }),
  },
};

const prismaPath = require.resolve('../src/lib/prisma');
require.cache[prismaPath] = {
  id: prismaPath,
  filename: prismaPath,
  loaded: true,
  exports: prisma,
};

const userController = require('../src/controllers/userController');
const authController = require('../src/controllers/authController');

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

test('admin can create a finance account with a hashed password', async () => {
  const res = responseRecorder();
  await userController.createUser({
    body: {
      username: 'Finance.New',
      email: 'Finance.New@Example.com',
      password: 'securepass123',
      name: 'พนักงานการเงิน',
      departmentId: 1,
      role: 'finance',
    },
  }, res);

  assert.equal(res.statusCode, 201);
  assert.equal(res.body.data.username, 'finance.new');
  assert.equal(res.body.data.email, 'finance.new@example.com');
  assert.equal(res.body.data.role, 'finance');
  assert.equal('passwordHash' in res.body.data, false);
  assert.equal(await bcrypt.compare('securepass123', createdUsers.at(-1).passwordHash), true);
});

test('account creation rejects roles that are not enabled for admin provisioning', async () => {
  const res = responseRecorder();
  const createdBefore = createdUsers.length;
  await userController.createUser({
    body: {
      username: 'approver.new',
      email: 'approver@example.com',
      password: 'securepass123',
      name: 'หัวหน้าแผนก',
      departmentId: 1,
      role: 'approver',
    },
  }, res);

  assert.equal(res.statusCode, 400);
  assert.equal(createdUsers.length, createdBefore);
});

test('admin account creation only allows the IT department', async () => {
  departmentName = 'การเงิน';
  const res = responseRecorder();
  await userController.createUser({
    body: {
      username: 'other.dept',
      email: 'other.dept@example.com',
      password: 'securepass123',
      name: 'ผู้ใช้แผนกอื่น',
      departmentId: 2,
      role: 'finance',
    },
  }, res);
  departmentName = 'เทคโนโลยีสารสนเทศ';

  assert.equal(res.statusCode, 400);
  assert.equal(createdUsers.some(user => user.username === 'other.dept'), false);
});

test('admin user updates cannot assign a different department', async () => {
  const res = responseRecorder();
  await userController.updateUser({
    params: { id: '1' },
    body: { dept: 'การเงิน' },
  }, res);

  assert.equal(res.statusCode, 400);
});

test('public registration only accepts the IT department and always creates staff accounts', async () => {
  const res = responseRecorder();
  await authController.register({
    body: {
      username: 'new.staff',
      email: 'new.staff@example.com',
      password: 'securepass123',
      name: 'พนักงานใหม่',
      departmentId: 1,
      role: 'admin',
    },
  }, res);

  assert.equal(res.statusCode, 201);
  assert.equal(createdUsers.at(-1).role, 'staff');

  const createdBefore = createdUsers.length;
  departmentName = 'การเงิน';
  const otherDepartmentRes = responseRecorder();
  await authController.register({
    body: {
      username: 'new.finance',
      email: 'new.finance@example.com',
      password: 'securepass123',
      name: 'ผู้ใช้แผนกอื่น',
      departmentId: 2,
    },
  }, otherDepartmentRes);
  departmentName = 'เทคโนโลยีสารสนเทศ';

  assert.equal(otherDepartmentRes.statusCode, 400);
  assert.equal(createdUsers.length, createdBefore);
});
