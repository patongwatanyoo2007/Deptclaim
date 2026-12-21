const prisma = require('../lib/prisma');

exports.getPublicDepartments = async (req, res) => {
  try {
    const departments = await prisma.department.findMany({
      where: { active: true },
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
    const departments = await prisma.department.findMany({ orderBy: { code: 'asc' } });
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
    if (!code || !name) return res.status(400).json({ message: 'กรุณาระบุรหัสแผนกและชื่อแผนก' });

    const department = await prisma.department.create({
      data: {
        code: code.trim().toUpperCase(),
        name: name.trim(),
        budgetLimit: Number(budgetLimit || 0),
        active: active !== undefined ? Boolean(active) : true,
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
