const express = require('express');
const controller = require('../controllers/requestController');
const { authenticate, authorizeRoles } = require('../middlewares/auth');
const router = express.Router();

router.use(authenticate);
router.get('/summary', controller.getSummary);
router.get('/', controller.getRequests);
router.get('/:id', controller.getRequestById);
router.post('/', controller.createRequest);
router.patch('/:id/review', authorizeRoles('approver', 'admin'), controller.reviewRequest);
router.patch('/:id/pay', authorizeRoles('finance', 'admin'), controller.markAsPaid);
router.delete('/:id', controller.deleteRequest);

module.exports = router;
