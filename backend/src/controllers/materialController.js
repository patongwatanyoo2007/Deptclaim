const prisma = require('../lib/prisma');

exports.getMaterialCategories = async (req, res) => {
  try {
    const categories = await prisma.material.findMany({
      where: { active: true },
      distinct: ['category'],
      select: { category: true },
      orderBy: { category: 'asc' },
    });
    const names = new Set(categories.map((item) => item.category));
    names.add('อื่นๆ');
    res.json({ data: [...names].sort((a, b) => a.localeCompare(b, 'th')) });
  } catch (error) {
    res.status(500).json({ message: error.message });
  }
};

exports.getAllMaterials = async (req, res) => {
  try {
    const { search, category, includeInactive } = req.query;
    const where = {
      ...(includeInactive !== 'true' && { active: true }),
      ...(category && { category }),
      ...(search && { OR: [{ name: { contains: search } }, { sku: { contains: search } }] }),
    };
    const materials = await prisma.material.findMany({
      where,
      orderBy: [{ category: 'asc' }, { name: 'asc' }],
    });
    res.json({ data: materials });
  } catch (error) {
    res.status(500).json({ message: error.message });
  }
};

exports.createMaterial = async (req, res) => {
  try {
    const { sku, name, category, unit, stdPrice, active } = req.body;
    if (!name) return res.status(400).json({ message: 'กรุณาระบุชื่อวัสดุ' });

    const material = await prisma.material.create({
      data: {
        sku: sku ? sku.trim() : null,
        name: name.trim(),
        category: category || 'วัสดุสำนักงาน',
        unit: unit || 'ชิ้น',
        stdPrice: Number(stdPrice || 0),
        active: active !== undefined ? Boolean(active) : true,
      },
    });
    res.status(201).json({ message: 'เพิ่มรายการวัสดุสำเร็จ', data: material });
  } catch (error) {
    if (error.code === 'P2002') return res.status(400).json({ message: 'รหัส SKU ซ้ำในระบบ' });
    res.status(500).json({ message: error.message });
  }
};

exports.updateMaterial = async (req, res) => {
  try {
    const { id } = req.params;
    const { sku, name, category, unit, stdPrice, active } = req.body;
    const updated = await prisma.material.update({
      where: { id: Number(id) },
      data: {
        ...(sku !== undefined && { sku: sku ? sku.trim() : null }),
        ...(name !== undefined && { name: name.trim() }),
        ...(category !== undefined && { category }),
        ...(unit !== undefined && { unit }),
        ...(stdPrice !== undefined && { stdPrice: Number(stdPrice) }),
        ...(active !== undefined && { active: Boolean(active) }),
      },
    });
    res.json({ message: 'อัปเดตรายการวัสดุสำเร็จ', data: updated });
  } catch (error) {
    res.status(400).json({ message: error.message });
  }
};

exports.deleteMaterial = async (req, res) => {
  try {
    const { id } = req.params;
    await prisma.material.update({
      where: { id: Number(id) },
      data: { active: false },
    });
    res.json({ message: 'ลบรายการวัสดุเรียบร้อยแล้ว' });
  } catch (error) {
    if (error.code === 'P2025') return res.status(404).json({ message: 'ไม่พบรายการวัสดุนี้' });
    res.status(500).json({ message: error.message });
  }
};
