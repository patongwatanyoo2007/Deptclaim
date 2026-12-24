const prisma = require('../lib/prisma');
const { publishRefresh } = require('../lib/realtime');

exports.getNotifications = async (req, res) => {
  try {
    const notifications = await prisma.notification.findMany({
      where: { recipientId: req.user.id },
      orderBy: { createdAt: 'desc' },
      take: 50,
    });
    res.json({ data: notifications });
  } catch (error) {
    res.status(500).json({ message: error.message });
  }
};

exports.markAsRead = async (req, res) => {
  try {
    const result = await prisma.notification.updateMany({
      where: { id: Number(req.params.id), recipientId: req.user.id },
      data: { readAt: new Date() },
    });
    if (!result.count) {
      return res.status(404).json({ message: 'ไม่พบการแจ้งเตือนนี้' });
    }
    void publishRefresh();
    res.json({ message: 'ทำเครื่องหมายว่าอ่านแล้ว', data: { id: Number(req.params.id) } });
  } catch (error) {
    res.status(500).json({ message: error.message });
  }
};
