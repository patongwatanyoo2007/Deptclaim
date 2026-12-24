const path = require('path');
require('dotenv').config({ path: path.resolve(__dirname, '../.env') });
const express = require('express');
const cors = require('cors');

const authRoutes = require('./routes/authRoutes');
const departmentRoutes = require('./routes/departmentRoutes');
const materialRoutes = require('./routes/materialRoutes');
const userRoutes = require('./routes/userRoutes');
const requestRoutes = require('./routes/requestRoutes');
const notificationRoutes = require('./routes/notificationRoutes');

const app = express();
app.use(cors());
app.use(express.json());

// เสิร์ฟหน้าเว็บ Frontend จากโฟลเดอร์ public
app.use(express.static(path.join(__dirname, '../public')));

app.use('/api/auth', authRoutes);
app.use('/api/departments', departmentRoutes);
app.use('/api/materials', materialRoutes);
app.use('/api/users', userRoutes);
app.use('/api/requests', requestRoutes);
app.use('/api/notifications', notificationRoutes);

app.use('/uploads', express.static(path.join(__dirname, '../uploads')));
app.get('/health', (req, res) => {
  res.json({ app: 'DeptClaim', status: 'OK', database: 'DeptClaim (MySQL)' });
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, '0.0.0.0', () => {
  console.log(`DATABASE_URL loaded: ${process.env.DATABASE_URL ? 'YES' : 'NO'}`);
  console.log(`DeptClaim Full-Stack running on http://0.0.0.0:${PORT} (local: http://localhost:${PORT})`);
});