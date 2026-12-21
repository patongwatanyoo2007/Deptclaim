const express = require('express');
const controller = require('../controllers/notificationController');
const { authenticate } = require('../middlewares/auth');
const router = express.Router();

router.use(authenticate);
router.get('/', controller.getNotifications);
router.patch('/:id/read', controller.markAsRead);

module.exports = router;
