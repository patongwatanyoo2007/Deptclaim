const express = require('express');
const controller = require('../controllers/departmentController');
const { authenticate, authorizeRoles } = require('../middlewares/auth');
const router = express.Router();

router.get('/public', controller.getPublicDepartments);
router.get('/', authenticate, controller.getAllDepartments);
router.post('/', authenticate, authorizeRoles('admin'), controller.createDepartment);
router.patch('/:id', authenticate, authorizeRoles('admin'), controller.updateDepartment);

module.exports = router;
