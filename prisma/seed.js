const { PrismaClient } = require('@prisma/client');
const bcrypt = require('bcryptjs');

const prisma = new PrismaClient();

async function main() {
  const passwordHash = await bcrypt.hash('password123', 10);

  // สร้างแผนกตัวอย่าง
  const itDept = await prisma.department.upsert({
    where: { name: 'IT & Infrastructure' },
    update: {},
    create: {
      name: 'IT & Infrastructure',
      totalBudget: 50000.00,
      remainingBudget: 50000.00,
    },
  });

  const adminDept = await prisma.department.upsert({
    where: { name: 'ธุรการและจัดซื้อ' },
    update: {},
    create: {
      name: 'ธุรการและจัดซื้อ',
      totalBudget: 30000.00,
      remainingBudget: 30000.00,
    },
  });

  // สร้างผู้ใช้งานตัวอย่างทั้ง 3 บทบาท
  await prisma.user.upsert({
    where: { email: 'employee@company.com' },
    update: {},
    create: {
      email: 'employee@company.com',
      passwordHash,
      fullName: 'สมชาย ใจดี (พนักงาน)',
      role: 'EMPLOYEE',
      departmentId: itDept.id,
    },
  });

  await prisma.user.upsert({
    where: { email: 'manager@company.com' },
    update: {},
    create: {
      email: 'manager@company.com',
      passwordHash,
      fullName: 'วิชัย บริหาร (หัวหน้าแผนก IT)',
      role: 'MANAGER',
      departmentId: itDept.id,
    },
  });

  await prisma.user.upsert({
    where: { email: 'finance@company.com' },
    update: {},
    create: {
      email: 'finance@company.com',
      passwordHash,
      fullName: 'สุดา การเงิน (ฝ่ายการเงิน)',
      role: 'FINANCE',
      departmentId: adminDept.id,
    },
  });

  console.log('Seed ข้อมูลแผนกและผู้ใช้งานตัวอย่างเรียบร้อยแล้ว (รหัสผ่านทุกบัญชี: password123)');
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
