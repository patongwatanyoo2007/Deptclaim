const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const crypto = require('crypto');
const prisma = require('../lib/prisma');
const { getAvatarBucket, getSupabaseClient, removeAvatar } = require('../lib/supabase');
const { sendPasswordResetCode } = require('../lib/resetDelivery');

const RESET_OTP_TTL_MINUTES = 15;
const RESET_OTP_MAX_ATTEMPTS = 5;

function hashResetCode(code) {
  return crypto.createHash('sha256').update(String(code)).digest('hex');
}

function safeEqualHex(a, b) {
  const bufA = Buffer.from(String(a), 'hex');
  const bufB = Buffer.from(String(b), 'hex');
  if (bufA.length !== bufB.length) return false;
  return crypto.timingSafeEqual(bufA, bufB);
}

exports.register = async (req, res) => {
  try {
    const { username, email, password, name, departmentId } = req.body;
    const normalizedUsername = String(username || '').trim().toLowerCase();
    const normalizedEmail = String(email || '').trim().toLowerCase();
    if (!normalizedUsername || !normalizedEmail || !password || !name || !departmentId) {
      return res.status(400).json({ message: 'กรุณากรอกข้อมูลให้ครบถ้วน' });
    }
    if (!/^[a-z0-9._-]{3,50}$/.test(normalizedUsername)) {
      return res.status(400).json({ message: 'ชื่อผู้ใช้ต้องมี 3-50 ตัว และใช้ a-z, 0-9, จุด, ขีดกลาง หรือขีดล่าง' });
    }
    if (String(password).length < 8) {
      return res.status(400).json({ message: 'รหัสผ่านต้องมีอย่างน้อย 8 ตัวอักษร' });
    }

    const existingUser = await prisma.user.findFirst({
      where: { OR: [{ email: normalizedEmail }, { username: normalizedUsername }] },
    });
    if (existingUser) {
      return res.status(400).json({ message: 'ชื่อผู้ใช้หรืออีเมลนี้ถูกใช้งานแล้ว' });
    }

    const department = await prisma.department.findFirst({
      where: { id: Number(departmentId), active: true },
      select: { name: true },
    });
    if (!department || department.name !== 'เทคโนโลยีสารสนเทศ') {
      return res.status(400).json({ message: 'เลือกได้เฉพาะแผนกเทคโนโลยีสารสนเทศที่เปิดใช้งาน' });
    }

    const passwordHash = await bcrypt.hash(password, 10);
    const user = await prisma.user.create({
      data: {
        username: normalizedUsername,
        email: normalizedEmail,
        passwordHash,
        name: name.trim(),
        dept: department.name,
        role: 'staff',
      },
      select: { id: true, username: true, email: true, name: true, dept: true, role: true, active: true },
    });

    res.status(201).json({ message: 'ลงทะเบียนสำเร็จ', data: user });
  } catch (error) {
    res.status(500).json({ message: 'เกิดข้อผิดพลาดในการลงทะเบียน', error: error.message });
  }
};

exports.login = async (req, res) => {
  try {
    const { username, email, password } = req.body;
    const login = String(username || email || '').trim().toLowerCase();
    if (!login || !password) {
      return res.status(400).json({ message: 'กรุณาระบุชื่อผู้ใช้หรืออีเมลและรหัสผ่าน' });
    }

    const user = await prisma.user.findFirst({
      where: { OR: [{ email: login }, { username: login }] },
    });
    if (!user || !(await bcrypt.compare(password, user.passwordHash))) {
      return res.status(401).json({ message: 'อีเมลหรือรหัสผ่านไม่ถูกต้อง' });
    }

    if (!user.active) {
      return res.status(403).json({ message: 'บัญชีผู้ใช้งานนี้ถูกปิดการใช้งาน' });
    }

    const token = jwt.sign(
      { id: user.id, email: user.email, role: user.role, dept: user.dept },
      process.env.JWT_SECRET,
      { expiresIn: '1d' }
    );

    res.json({
      message: 'เข้าสู่ระบบสำเร็จ',
      token,
      user: {
        id: user.id,
        username: user.username,
        email: user.email,
        name: user.name,
        dept: user.dept,
        role: user.role,
        avatarUrl: user.avatarUrl,
      },
    });
  } catch (error) {
    res.status(500).json({ message: 'เกิดข้อผิดพลาดในการเข้าสู่ระบบ', error: error.message });
  }
};

exports.getMe = async (req, res) => {
  try {
    const department = await prisma.department.findUnique({ where: { name: req.user.dept } });
    const user = await prisma.user.findUnique({
      where: { id: req.user.id },
      select: { id: true, username: true, email: true, name: true, dept: true, role: true, avatarUrl: true },
    });
    res.json({ data: { ...user, departmentInfo: department || null } });
  } catch (error) {
    res.status(500).json({ message: error.message });
  }
};

exports.updateMe = async (req, res) => {
  const name = String(req.body.name || '').trim();
  if (!name || name.length > 100) {
    return res.status(400).json({ message: 'ชื่อต้องมีความยาว 1 ถึง 100 ตัวอักษร' });
  }
  try {
    const user = await prisma.user.update({
      where: { id: req.user.id },
      data: { name },
      select: { id: true, username: true, email: true, name: true, dept: true, role: true, avatarUrl: true },
    });
    res.json({ message: 'อัปเดตชื่อเรียบร้อยแล้ว', data: user });
  } catch (error) {
    res.status(500).json({ message: error.message });
  }
};

exports.updatePassword = async (req, res) => {
  const password = String(req.body.password || '');
  if (password.length < 8) {
    return res.status(400).json({ message: 'รหัสผ่านต้องมีอย่างน้อย 8 ตัวอักษร' });
  }
  try {
    const passwordHash = await bcrypt.hash(password, 10);
    await prisma.user.update({
      where: { id: req.user.id },
      data: { passwordHash },
    });
    res.json({ message: 'เปลี่ยนรหัสผ่านเรียบร้อยแล้ว' });
  } catch (error) {
    res.status(500).json({ message: error.message });
  }
};

exports.updateAvatar = async (req, res) => {
  if (!Buffer.isBuffer(req.body) || req.body.length === 0) {
    return res.status(400).json({ message: 'กรุณาส่งไฟล์รูปภาพ PNG, JPG หรือ WebP' });
  }

  const extensions = {
    'image/jpeg': 'jpg',
    'image/png': 'png',
    'image/webp': 'webp',
  };
  const contentType = req.headers['content-type'];
  const extension = extensions[contentType];
  if (!extension) return res.status(415).json({ message: 'ชนิดไฟล์รูปภาพไม่รองรับ' });
  const isImage =
    (contentType === 'image/jpeg' &&
      req.body[0] === 0xff &&
      req.body[1] === 0xd8 &&
      req.body[2] === 0xff) ||
    (contentType === 'image/png' &&
      req.body.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))) ||
    (contentType === 'image/webp' &&
      req.body.toString('ascii', 0, 4) === 'RIFF' &&
      req.body.toString('ascii', 8, 12) === 'WEBP');
  if (!isImage) return res.status(415).json({ message: 'เนื้อหาไฟล์ไม่ใช่รูปภาพที่รองรับ' });

  const objectPath = `${req.user.id}/${crypto.randomUUID()}.${extension}`;
  const bucket = getAvatarBucket();
  try {
    const supabase = getSupabaseClient();
    if (!supabase) {
      return res.status(503).json({ message: 'ยังไม่ได้ตั้งค่า Supabase Storage สำหรับรูปโปรไฟล์' });
    }

    const previous = await prisma.user.findUnique({
      where: { id: req.user.id },
      select: { avatarUrl: true },
    });

    const { error: uploadError } = await supabase.storage
      .from(bucket)
      .upload(objectPath, req.body, { contentType, upsert: false });
    if (uploadError) throw uploadError;

    const { data } = supabase.storage.from(bucket).getPublicUrl(objectPath);
    let user;
    try {
      user = await prisma.user.update({
        where: { id: req.user.id },
        data: { avatarUrl: data.publicUrl },
        select: { avatarUrl: true },
      });
    } catch (error) {
      try {
        const { error: cleanupError } = await supabase.storage
          .from(bucket)
          .remove([objectPath]);
        if (cleanupError) throw cleanupError;
      } catch (cleanupError) {
        console.error('Could not remove unlinked profile photo:', cleanupError);
      }
      throw error;
    }

    try {
      await removeAvatar(previous?.avatarUrl);
    } catch (cleanupError) {
      console.error('Could not remove previous profile photo:', cleanupError);
    }
    res.json({ data: user });
  } catch (error) {
    res.status(500).json({ message: 'บันทึกรูปโปรไฟล์ไม่สำเร็จ', error: error.message });
  }
};

exports.deleteMe = async (req, res) => {
  try {
    const user = await prisma.user.findUnique({
      where: { id: req.user.id },
      select: { avatarUrl: true },
    });
    await prisma.$transaction(async (tx) => {
      const currentUser = await tx.user.findUnique({ where: { id: req.user.id } });
      if (!currentUser) throw new Error('ไม่พบบัญชีผู้ใช้');
      if (currentUser.role === 'admin') {
        const activeAdmins = await tx.user.count({ where: { role: 'admin', active: true } });
        if (activeAdmins <= 1) throw new Error('ไม่สามารถลบบัญชีผู้ดูแลระบบคนสุดท้ายได้');
      }
      await tx.notification.deleteMany({ where: { recipientId: currentUser.id } });
      await tx.user.update({
        where: { id: currentUser.id },
        data: {
          username: `deleted-${currentUser.id}`,
          email: `deleted-${currentUser.id}@deleted.local`,
          name: 'บัญชีที่ลบแล้ว',
          passwordHash: await bcrypt.hash(crypto.randomUUID(), 10),
          avatarUrl: null,
          active: false,
        },
      });
    });
    try {
      await removeAvatar(user?.avatarUrl);
    } catch (cleanupError) {
      console.error('Could not remove deleted account profile photo:', cleanupError);
    }
    res.json({ message: 'ลบบัญชีเรียบร้อยแล้ว' });
  } catch (error) {
    res.status(400).json({ message: error.message });
  }
};

exports.requestPasswordReset = async (req, res) => {
  const genericMessage = 'หากพบบัญชีที่ตรงกับข้อมูล ระบบได้ส่งรหัสยืนยัน 6 หลักไปยังอีเมลของคุณแล้ว';
  try {
    const identifier = String(req.body.identifier || req.body.email || req.body.username || '')
      .trim()
      .toLowerCase();
    if (!identifier) {
      return res.status(400).json({ message: 'กรุณาระบุอีเมลหรือชื่อผู้ใช้' });
    }

    const user = await prisma.user.findFirst({
      where: {
        active: true,
        OR: [{ email: identifier }, { username: identifier }],
      },
      select: { id: true, email: true },
    });

    if (!user) {
      return res.json({ message: genericMessage });
    }

    const code = String(crypto.randomInt(0, 1000000)).padStart(6, '0');
    const codeHash = hashResetCode(code);
    const expiresAt = new Date(Date.now() + RESET_OTP_TTL_MINUTES * 60 * 1000);

    await prisma.passwordResetToken.updateMany({
      where: { userId: user.id, usedAt: null },
      data: { usedAt: new Date() },
    });

    await prisma.passwordResetToken.create({
      data: {
        userId: user.id,
        channel: 'email',
        target: user.email,
        codeHash,
        expiresAt,
      },
    });

    await sendPasswordResetCode({
      channel: 'email',
      target: user.email,
      code,
      expiresInMinutes: RESET_OTP_TTL_MINUTES,
    });

    return res.json({ message: genericMessage });
  } catch (error) {
    console.error('requestPasswordReset error:', error);
    return res.status(500).json({ message: 'ไม่สามารถส่งรหัสยืนยันได้ในขณะนี้', error: error.message });
  }
};

exports.confirmPasswordReset = async (req, res) => {
  try {
    const identifier = String(req.body.identifier || req.body.email || req.body.username || '')
      .trim()
      .toLowerCase();
    const code = String(req.body.code || '').trim();
    const newPassword = String(req.body.newPassword || req.body.password || '');

    if (!identifier || !/^\d{6}$/.test(code) || newPassword.length < 8) {
      return res.status(400).json({
        message: 'กรุณาระบุอีเมล รหัส OTP 6 หลัก และรหัสผ่านใหม่อย่างน้อย 8 ตัวอักษร',
      });
    }

    const user = await prisma.user.findFirst({
      where: {
        active: true,
        OR: [{ email: identifier }, { username: identifier }],
      },
      select: { id: true },
    });

    if (!user) {
      return res.status(400).json({ message: 'รหัสยืนยันไม่ถูกต้องหรือหมดอายุแล้ว' });
    }

    const token = await prisma.passwordResetToken.findFirst({
      where: {
        userId: user.id,
        usedAt: null,
        expiresAt: { gt: new Date() },
      },
      orderBy: { createdAt: 'desc' },
    });

    if (!token || token.attempts >= RESET_OTP_MAX_ATTEMPTS) {
      return res.status(400).json({ message: 'รหัสยืนยันไม่ถูกต้องหรือหมดอายุแล้ว' });
    }

    const isMatch = safeEqualHex(hashResetCode(code), token.codeHash);
    if (!isMatch) {
      await prisma.passwordResetToken.update({
        where: { id: token.id },
        data: { attempts: { increment: 1 } },
      });
      return res.status(400).json({ message: 'รหัสยืนยันไม่ถูกต้องหรือหมดอายุแล้ว' });
    }

    const passwordHash = await bcrypt.hash(newPassword, 10);
    await prisma.$transaction([
      prisma.user.update({
        where: { id: user.id },
        data: { passwordHash },
      }),
      prisma.passwordResetToken.update({
        where: { id: token.id },
        data: { usedAt: new Date() },
      }),
    ]);

    return res.json({ message: 'เปลี่ยนรหัสผ่านสำเร็จ' });
  } catch (error) {
    console.error('confirmPasswordReset error:', error);
    return res.status(500).json({ message: 'ไม่สามารถเปลี่ยนรหัสผ่านได้', error: error.message });
  }
};