const express = require('express');
const controller = require('../controllers/userController');
const { authenticate, authorizeRoles } = require('../middlewares/auth');
const router = express.Router();

router.use(authenticate, authorizeRoles('admin'));
router.get('/', controller.getAllUsers);
router.post('/', controller.createUser);
router.patch('/:id', controller.updateUser);

module.exports = router;
