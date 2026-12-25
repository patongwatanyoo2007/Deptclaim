const prisma = require('../lib/prisma');
const PRIMARY_DEPARTMENT = 'เทคโนโลยีสารสนเทศ';

exports.getPublicDepartments = async (req, res) => {
  try {
    const departments = await prisma.department.findMany({
      where: { active: true, name: PRIMARY_DEPARTMENT },
      select: { id: true, code: true, name: true },
      orderBy: { name: 'asc' },
    });
    res.json({ data: departments });
  } catch (error) {
    res.status(500).json({ message: error.message });
  }
};

exports.getAllDepartments = async (req, res) => {
  try {
    const departments = await prisma.department.findMany({
      where: { name: PRIMARY_DEPARTMENT },
      orderBy: { code: 'asc' },
    });
    const usageStats = await prisma.request.groupBy({
      by: ['dept'],
      where: { status: { in: ['approved', 'paid'] } },
      _sum: { total: true },
    });

    const usageMap = Object.fromEntries(usageStats.map((u) => [u.dept, Number(u._sum.total || 0)]));
    const enriched = departments.map((dept) => {
      const budgetLimit = Number(dept.budgetLimit);
      const usedBudget = usageMap[dept.name] || 0;
      return { ...dept, budgetLimit, usedBudget, remainingBudget: budgetLimit - usedBudget };
    });

    res.json({ data: enriched });
  } catch (error) {
    res.status(500).json({ message: error.message });
  }
};

exports.createDepartment = async (req, res) => {
  try {
    const { code, name, budgetLimit, active } = req.body;
    if (typeof code !== 'string' || !code.trim() || typeof name !== 'string' || !name.trim()) {
      return res.status(400).json({ message: 'กรุณาระบุรหัสแผนกและชื่อแผนก' });
    }
    if (name.trim() !== PRIMARY_DEPARTMENT || active === false) {
      return res.status(400).json({ message: 'ระบบรองรับเฉพาะแผนกเทคโนโลยีสารสนเทศที่เปิดใช้งาน' });
    }

    const department = await prisma.department.create({
      data: {
        code: code.trim().toUpperCase(),
        name: name.trim(),
        budgetLimit: Number(budgetLimit || 0),
        active: true,
      },
    });
    res.status(201).json({ message: 'เพิ่มแผนกสำเร็จ', data: department });
  } catch (error) {
    if (error.code === 'P2002') return res.status(400).json({ message: 'รหัสแผนกหรือชื่อแผนกซ้ำในระบบ' });
    res.status(500).json({ message: error.message });
  }
};

exports.updateDepartment = async (req, res) => {
  try {
    const { id } = req.params;
    const { code, name, budgetLimit, active } = req.body;
    const department = await prisma.department.findUnique({ where: { id: Number(id) } });
    if (!department || department.name !== PRIMARY_DEPARTMENT) {
      return res.status(404).json({ message: 'ไม่พบแผนกเทคโนโลยีสารสนเทศ' });
    }
    if ((name !== undefined && (typeof name !== 'string' || name.trim() !== PRIMARY_DEPARTMENT)) || active === false) {
      return res.status(400).json({ message: 'ระบบรองรับเฉพาะแผนกเทคโนโลยีสารสนเทศที่เปิดใช้งาน' });
    }
    const updated = await prisma.department.update({
      where: { id: Number(id) },
      data: {
        ...(code !== undefined && { code: code.trim().toUpperCase() }),
        ...(name !== undefined && { name: name.trim() }),
        ...(budgetLimit !== undefined && { budgetLimit: Number(budgetLimit) }),
        ...(active !== undefined && { active: Boolean(active) }),
      },
    });
    res.json({ message: 'อัปเดตข้อมูลแผนกสำเร็จ', data: updated });
  } catch (error) {
    res.status(400).json({ message: error.message });
  }
};

exports.deleteDepartment = async (req, res) => {
  try {
    const { id } = req.params;
    const department = await prisma.department.findUnique({ where: { id: Number(id) } });
    if (!department) return res.status(404).json({ message: 'ไม่พบแผนกนี้' });
    if (department.name === PRIMARY_DEPARTMENT) {
      return res.status(400).json({ message: 'ไม่สามารถลบแผนกเทคโนโลยีสารสนเทศซึ่งเป็นแผนกเดียวของระบบได้' });
    }
    await prisma.department.update({
      where: { id: Number(id) },
      data: { active: false },
    });
    res.json({ message: 'ลบแผนกเรียบร้อยแล้ว' });
  } catch (error) {
    if (error.code === 'P2025') return res.status(404).json({ message: 'ไม่พบแผนกนี้' });
    res.status(500).json({ message: error.message });
  }
};
