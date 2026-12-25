const bcrypt = require('bcryptjs');
const prisma = require('../lib/prisma');

exports.createUser = async (req, res) => {
  try {
    const { username, email, password, name, departmentId, role } = req.body || {};
    const normalizedUsername = typeof username === 'string' ? username.trim().toLowerCase() : '';
    const normalizedEmail = typeof email === 'string' ? email.trim().toLowerCase() : '';
    const normalizedName = typeof name === 'string' ? name.trim() : '';
    const parsedDepartmentId = Number(departmentId);

    if (!normalizedUsername || !normalizedEmail || typeof password !== 'string'
      || !normalizedName || !Number.isInteger(parsedDepartmentId) || parsedDepartmentId < 1 || !role) {
      return res.status(400).json({ message: 'กรุณากรอกข้อมูลให้ครบถ้วน' });
    }
    if (!/^[a-z0-9._-]{3,50}$/.test(normalizedUsername)) {
      return res.status(400).json({ message: 'ชื่อผู้ใช้ต้องมี 3-50 ตัว และใช้ a-z, 0-9, จุด, ขีดกลาง หรือขีดล่าง' });
    }
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail) || normalizedEmail.length > 190) {
      return res.status(400).json({ message: 'รูปแบบอีเมลไม่ถูกต้อง' });
    }
    if (normalizedName.length > 150) {
      return res.status(400).json({ message: 'ชื่อต้องมีความยาวไม่เกิน 150 ตัวอักษร' });
    }
    if (password.length < 8) {
      return res.status(400).json({ message: 'รหัสผ่านต้องมีอย่างน้อย 8 ตัวอักษร' });
    }
    if (!['staff', 'finance', 'admin'].includes(role)) {
      return res.status(400).json({ message: 'ประเภทบัญชีไม่ถูกต้อง' });
    }

    const existingUser = await prisma.user.findFirst({
      where: { OR: [{ email: normalizedEmail }, { username: normalizedUsername }] },
      select: { id: true },
    });
    if (existingUser) {
      return res.status(400).json({ message: 'ชื่อผู้ใช้หรืออีเมลนี้ถูกใช้งานแล้ว' });
    }

    const department = await prisma.department.findFirst({
      where: { id: parsedDepartmentId, active: true },
      select: { name: true },
    });
    if (!department || department.name !== 'เทคโนโลยีสารสนเทศ') {
      return res.status(400).json({ message: 'เลือกได้เฉพาะแผนกเทคโนโลยีสารสนเทศที่เปิดใช้งาน' });
    }

    const user = await prisma.user.create({
      data: {
        username: normalizedUsername,
        email: normalizedEmail,
        passwordHash: await bcrypt.hash(password, 10),
        name: normalizedName,
        dept: department.name,
        role,
      },
      select: { id: true, username: true, email: true, name: true, dept: true, role: true, active: true },
    });
    res.status(201).json({ message: 'สร้างบัญชีผู้ใช้สำเร็จ', data: user });
  } catch (error) {
    if (error.code === 'P2002') return res.status(400).json({ message: 'ชื่อผู้ใช้หรืออีเมลนี้ถูกใช้งานแล้ว' });
    res.status(500).json({ message: error.message });
  }
};

exports.getAllUsers = async (req, res) => {
  try {
    const users = await prisma.user.findMany({
      select: { id: true, username: true, email: true, name: true, dept: true, role: true, active: true, createdAt: true },
      orderBy: { id: 'asc' },
    });
    res.json({ data: users });
  } catch (error) {
    res.status(500).json({ message: error.message });
  }
};

exports.updateUser = async (req, res) => {
  try {
    const { id } = req.params;
    const { name, dept, role, active, password } = req.body;
    const normalizedDept = typeof dept === 'string' ? dept.trim() : dept;
    if (normalizedDept !== undefined && normalizedDept !== 'เทคโนโลยีสารสนเทศ') {
      return res.status(400).json({ message: 'กำหนดผู้ใช้ได้เฉพาะแผนกเทคโนโลยีสารสนเทศ' });
    }
    const data = {
      ...(name !== undefined && { name }),
      ...(normalizedDept !== undefined && { dept: normalizedDept }),
      ...(role !== undefined && { role }),
      ...(active !== undefined && { active: Boolean(active) }),
    };
    if (password) data.passwordHash = await bcrypt.hash(password, 10);

    const updated = await prisma.user.update({
      where: { id: Number(id) },
      data,
      select: { id: true, email: true, name: true, dept: true, role: true, active: true },
    });
    res.json({ message: 'อัปเดตข้อมูลผู้ใช้งานสำเร็จ', data: updated });
  } catch (error) {
    res.status(400).json({ message: error.message });
  }
};
