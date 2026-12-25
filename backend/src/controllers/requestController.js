const prisma = require('../lib/prisma');
const { publishRefresh } = require('../lib/realtime');

exports.createRequest = async (req, res) => {
  try {
    const { title, budget, items, note } = req.body;
    if (!title) return res.status(400).json({ message: 'กรุณาระบุหัวข้อการเบิก' });
    if (!Array.isArray(items) || items.length === 0) {
      return res.status(400).json({ message: 'กรุณาระบุรายการวัสดุอย่างน้อย 1 รายการ' });
    }

    const targetDept = 'เทคโนโลยีสารสนเทศ';
    let totalAmount = 0;
    const formattedItems = [];

    for (const item of items) {
      let itemName = item.name;
      let itemUnit = item.unit || 'ชิ้น';
      let itemPrice = item.price !== undefined ? Number(item.price) : null;
      let itemCategory = item.category || 'อื่นๆ';

      if (item.materialId) {
        const mat = await prisma.material.findUnique({ where: { id: Number(item.materialId) } });
        if (!mat || !mat.active) {
          return res.status(400).json({ message: 'ไม่พบวัสดุหรือวัสดุถูกปิดใช้งาน' });
        }
        itemName = itemName || mat.name;
        itemUnit = mat.unit;
        itemPrice = Number(mat.stdPrice);
        itemCategory = mat.category;
      }

      const qty = Number(item.qty);
      if (!itemName || isNaN(qty) || qty <= 0 || itemPrice === null || isNaN(itemPrice) || itemPrice < 0) {
        return res.status(400).json({ message: 'ข้อมูลรายการวัสดุไม่ถูกต้อง' });
      }

      totalAmount += qty * itemPrice;
      formattedItems.push({ name: itemName, category: itemCategory, qty, unit: itemUnit, price: itemPrice });
    }

    const department = await prisma.department.findUnique({ where: { name: targetDept } });
    if (department && Number(department.budgetLimit) > 0) {
      const usedAgg = await prisma.request.aggregate({
        where: { dept: targetDept, status: { in: ['approved', 'paid'] } },
        _sum: { total: true },
      });
      const usedBudget = Number(usedAgg._sum.total || 0);
      if (usedBudget + totalAmount > Number(department.budgetLimit)) {
        return res.status(400).json({
          message: `งบประมาณคงเหลือของแผนก ${targetDept} ไม่เพียงพอ (คงเหลือ ${(Number(department.budgetLimit) - usedBudget).toFixed(2)} บาท)`,
        });
      }
    }

    const created = await prisma.$transaction(async (tx) => {
      const newReq = await tx.request.create({
        data: {
          title,
          dept: targetDept,
          budget: budget || null,
          requesterId: req.user.id,
          total: totalAmount,
          status: 'pending',
          items: { create: formattedItems },
        },
        include: { items: true },
      });

      await tx.requestLog.create({
        data: {
          requestId: newReq.id,
          userId: req.user.id,
          fromStatus: null,
          toStatus: 'pending',
          note: note || 'สร้างคำขอเบิกเงินค่าวัสดุ',
        },
      });

      const approvers = await tx.user.findMany({
        where: {
          active: true,
          OR: [
            { role: 'admin' },
            { role: 'approver', dept: targetDept },
          ],
        },
        select: { id: true },
      });
      if (approvers.length) {
        await tx.notification.createMany({
          data: approvers.map((approver) => ({
            recipientId: approver.id,
            requestId: newReq.id,
            eventType: 'request_submitted',
            title: 'มีคำขอเบิกใหม่',
            body: `${title} • ${req.user.name}`,
          })),
        });
      }
      return newReq;
    });

    void publishRefresh();
    res.status(201).json({ message: 'สร้างคำขอเบิกสำเร็จ', data: created });
  } catch (error) {
    res.status(500).json({ message: 'เกิดข้อผิดพลาดในการสร้างคำขอ', error: error.message });
  }
};

exports.reviewRequest = async (req, res) => {
  const { id } = req.params;
  const { action, note } = req.body;

  try {
    const normalizedAction = (action || '').toLowerCase();
    if (!['approve', 'reject'].includes(normalizedAction)) {
      return res.status(400).json({ message: 'กรุณาระบุ action เป็น approve หรือ reject' });
    }

    const updated = await prisma.$transaction(async (tx) => {
      const request = await tx.request.findUnique({ where: { id: Number(id) } });
      if (!request) throw new Error('ไม่พบคำขอเบิกนี้');
      if (req.user.role !== 'admin' && request.dept !== req.user.dept) {
        throw new Error('คุณไม่สามารถอนุมัติคำขอข้ามแผนกได้');
      }
      if (request.status !== 'pending') {
        throw new Error('คำขอนี้ถูกดำเนินการไปแล้ว');
      }

      const nextStatus = normalizedAction === 'approve' ? 'approved' : 'rejected';

      if (nextStatus === 'approved') {
        const department = await tx.department.findUnique({ where: { name: request.dept } });
        if (department && Number(department.budgetLimit) > 0) {
          const usedAgg = await tx.request.aggregate({
            where: { dept: request.dept, status: { in: ['approved', 'paid'] } },
            _sum: { total: true },
          });
          const usedBudget = Number(usedAgg._sum.total || 0);
          if (usedBudget + Number(request.total) > Number(department.budgetLimit)) {
            throw new Error('งบประมาณคงเหลือของแผนกไม่เพียงพอสำหรับการอนุมัติ');
          }
        }
      }

      const resReq = await tx.request.update({
        where: { id: Number(id) },
        data: { status: nextStatus, actionBy: req.user.id },
      });

      await tx.requestLog.create({
        data: {
          requestId: request.id,
          userId: req.user.id,
          fromStatus: request.status,
          toStatus: nextStatus,
          note: note || (nextStatus === 'approved' ? 'อนุมัติคำขอเบิก' : 'ไม่อนุมัติคำขอเบิก'),
        },
      });
      await tx.notification.create({
        data: {
          recipientId: request.requesterId,
          requestId: request.id,
          eventType: nextStatus === 'approved' ? 'request_approved' : 'request_rejected',
          title: nextStatus === 'approved' ? 'คำขอได้รับการอนุมัติ' : 'คำขอไม่ได้รับการอนุมัติ',
          body: request.title,
        },
      });
      return resReq;
    });

    void publishRefresh();
    res.json({ message: 'ดำเนินการสำเร็จ', data: updated });
  } catch (error) {
    res.status(400).json({ message: error.message });
  }
};

exports.markAsPaid = async (req, res) => {
  const { id } = req.params;
  const { note } = req.body || {};

  try {
    const updated = await prisma.$transaction(async (tx) => {
      const request = await tx.request.findUnique({ where: { id: Number(id) } });
      if (!request) throw new Error('ไม่พบคำขอเบิกนี้');
      if (request.status !== 'approved') {
        throw new Error('คำขอต้องได้รับการอนุมัติก่อนจึงจะบันทึกการจ่ายเงินได้');
      }

      const resReq = await tx.request.update({
        where: { id: Number(id) },
        data: { status: 'paid', actionBy: req.user.id },
      });

      await tx.requestLog.create({
        data: {
          requestId: request.id,
          userId: req.user.id,
          fromStatus: 'approved',
          toStatus: 'paid',
          note: note || 'โอนเงิน/จ่ายเงินเรียบร้อยแล้ว',
        },
      });
      await tx.notification.create({
        data: {
          recipientId: request.requesterId,
          requestId: request.id,
          eventType: 'request_paid',
          title: 'คำขอได้รับการจ่ายเงินแล้ว',
          body: request.title,
        },
      });
      return resReq;
    });

    void publishRefresh();
    res.json({ message: 'บันทึกการจ่ายเงินเรียบร้อย', data: updated });
  } catch (error) {
    res.status(400).json({ message: error.message });
  }
};

exports.getRequests = async (req, res) => {
  try {
    const { status, dept } = req.query;
    const where = {};
    if (req.user.role === 'staff') where.requesterId = req.user.id;
    else if (req.user.role === 'approver') where.dept = req.user.dept;
    else if (dept) where.dept = dept;
    if (status) where.status = status;

    const requests = await prisma.request.findMany({
      where,
      include: {
        requester: { select: { id: true, name: true, email: true, dept: true } },
        actor: { select: { id: true, name: true, role: true } },
        items: true,
        logs: { include: { user: { select: { id: true, name: true, role: true } } }, orderBy: { createdAt: 'asc' } },
      },
      orderBy: { createdAt: 'desc' },
    });
    res.json({ data: requests });
  } catch (error) {
    res.status(500).json({ message: error.message });
  }
};

exports.getRequestById = async (req, res) => {
  try {
    const { id } = req.params;
    const request = await prisma.request.findUnique({
      where: { id: Number(id) },
      include: {
        requester: { select: { id: true, name: true, email: true, dept: true } },
        actor: { select: { id: true, name: true, role: true } },
        items: true,
        logs: { include: { user: { select: { id: true, name: true, role: true } } }, orderBy: { createdAt: 'asc' } },
      },
    });
    if (!request) return res.status(404).json({ message: 'ไม่พบคำขอเบิกนี้' });
    if (req.user.role === 'staff' && request.requesterId !== req.user.id) {
      return res.status(403).json({ message: 'คุณไม่มีสิทธิ์ดูคำขอของผู้อื่น' });
    }
    if (req.user.role === 'approver' && request.dept !== req.user.dept) {
      return res.status(403).json({ message: 'คุณไม่มีสิทธิ์ดูคำขอของแผนกอื่น' });
    }
    res.json({ data: request });
  } catch (error) {
    res.status(500).json({ message: error.message });
  }
};

exports.deleteRequest = async (req, res) => {
  try {
    const { id } = req.params;
    const request = await prisma.request.findUnique({ where: { id: Number(id) } });
    if (!request) return res.status(404).json({ message: 'ไม่พบคำขอเบิกนี้' });
    if (req.user.role !== 'admin' && request.requesterId !== req.user.id) {
      return res.status(403).json({ message: 'คุณไม่มีสิทธิ์ลบคำขอนี้' });
    }
    if (req.user.role !== 'admin' && request.status !== 'pending') {
      return res.status(400).json({ message: 'ลบได้เฉพาะคำขอที่ยังรออนุมัติเท่านั้น' });
    }
    await prisma.request.delete({ where: { id: Number(id) } });
    void publishRefresh();
    res.json({ message: 'ลบคำขอเบิกเรียบร้อยแล้ว' });
  } catch (error) {
    res.status(500).json({ message: error.message });
  }
};

exports.getSummary = async (req, res) => {
  try {
    const where = {};
    if (req.user.role === 'staff') where.requesterId = req.user.id;
    else if (req.user.role === 'approver') where.dept = req.user.dept;

    const grouped = await prisma.request.groupBy({
      by: ['status'],
      where,
      _count: { id: true },
      _sum: { total: true },
    });

    const summary = {
      pending: { count: 0, total: 0 },
      approved: { count: 0, total: 0 },
      rejected: { count: 0, total: 0 },
      paid: { count: 0, total: 0 },
    };

    for (const row of grouped) {
      summary[row.status] = { count: row._count.id, total: Number(row._sum.total || 0) };
    }
    res.json({ data: summary });
  } catch (error) {
    res.status(500).json({ message: error.message });
  }
};
