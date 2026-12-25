const express = require('express');
const controller = require('../controllers/materialController');
const { authenticate, authorizeRoles } = require('../middlewares/auth');
const router = express.Router();

router.get('/categories', authenticate, controller.getMaterialCategories);
router.get('/', authenticate, controller.getAllMaterials);
router.post('/', authenticate, authorizeRoles('admin'), controller.createMaterial);
router.patch('/:id', authenticate, authorizeRoles('admin'), controller.updateMaterial);
router.delete('/:id', authenticate, authorizeRoles('admin'), controller.deleteMaterial);

module.exports = router;
