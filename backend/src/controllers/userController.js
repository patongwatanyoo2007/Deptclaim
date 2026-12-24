const bcrypt = require('bcryptjs');
const prisma = require('../lib/prisma');

exports.getAllUsers = async (req, res) => {
  try {
    const users = await prisma.user.findMany({
      select: { id: true, email: true, name: true, dept: true, role: true, active: true, createdAt: true },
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
    const data = {
      ...(name !== undefined && { name }),
      ...(dept !== undefined && { dept }),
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
