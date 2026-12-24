import 'dart:async';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'app_locale.dart';
import 'auth_service.dart';
import 'backend_api.dart';
import 'profile_image_cropper.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.auth,
    required this.onThemeToggle,
    required this.onAuthActionChanged,
  });

  final DeptClaimAuthService auth;
  final VoidCallback onThemeToggle;
  final ValueChanged<bool> onAuthActionChanged;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _imagePicker = ImagePicker();
  XFile? _avatar;
  Uint8List? _avatarBytes;
  DeptClaimDepartment? _selectedDepartment;
  bool _isLogin = true;
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  bool _isLoadingDepartments = false;
  String? _errorMessage;
  String? _successMessage;

  String _text(String thai, String english) => appText(context, thai, english);

  Future<void> _loadDepartments() async {
    setState(() {
      _isLoadingDepartments = true;
      _errorMessage = null;
      _selectedDepartment = null;
    });
    try {
      final departments = await widget.auth.departments();
      if (!mounted) return;
      final itDepartments = departments.where(
        (department) => department.code == 'IT',
      );
      final itDepartment = itDepartments.isEmpty ? null : itDepartments.first;
      setState(() {
        _selectedDepartment = itDepartment;
        if (itDepartment == null) {
          _errorMessage = _text(
            'ไม่พบแผนกเทคโนโลยีสารสนเทศ (IT) กรุณาตรวจสอบข้อมูลแผนกใน MySQL backend',
            'The Information Technology (IT) department was not found. '
                'Check the departments in the backend database.',
          );
        }
      });
    } on DeptClaimApiException catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage =
              '${_text('โหลดรายชื่อแผนกไม่สำเร็จ', 'Could not load departments')}: ${error.message}';
        });
      }
    } finally {
      if (mounted) setState(() => _isLoadingDepartments = false);
    }
  }

  void _toggleAuthMode() {
    final enteringSignUp = _isLogin;
    setState(() {
      _isLogin = !_isLogin;
      _errorMessage = null;
      _successMessage = null;
    });
    if (enteringSignUp) unawaited(_loadDepartments());
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    try {
      final image = await pickCroppedProfileImage(
        context,
        picker: _imagePicker,
      );
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() {
        _avatar = image;
        _avatarBytes = bytes;
        _errorMessage = null;
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(
        () => _errorMessage =
            '${_text('เปิดรูปภาพไม่สำเร็จ', 'Could not open photo')}: ${error.message}',
      );
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _successMessage = null;
    });
    widget.onAuthActionChanged(true);

    try {
      if (_isLogin) {
        await widget.auth.signIn(
          username: _usernameController.text.trim(),
          password: _passwordController.text,
        );
      } else {
        final account = await widget.auth.signUp(
          username: _usernameController.text.trim(),
          displayName: _nameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
          departmentId: _selectedDepartment!.id,
          avatar: _avatar,
        );
        if (account == null && mounted) {
          setState(() {
            _isLogin = true;
            _successMessage = _text(
              'สมัครสมาชิกสำเร็จ กรุณายืนยันอีเมล แล้วเข้าสู่ระบบ '
                  'หากยังไม่ได้อัปโหลดรูป สามารถเพิ่มได้จากหน้าโปรไฟล์',
              'Account created. Confirm your email, then sign in. You can add '
                  'a profile photo later in Settings.',
            );
          });
        }
      }
    } on DeptClaimApiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _errorMessage =
              '${_text('เข้าถึงรูปภาพไม่สำเร็จ', 'Could not access photo')}: ${error.message}',
        );
      }
    } finally {
      widget.onAuthActionChanged(false);
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? const [Color(0xFF07172D), Color(0xFF102B4A)]
                        : const [Color(0xFFEAF5FF), Color(0xFFF7FBFF)],
                  ),
                ),
              ),
            ),
            Positioned(
              top: -110,
              right: -100,
              child: Container(
                width: 290,
                height: 290,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF20B9EA).withValues(alpha: 0.12),
                ),
              ),
            ),
            Positioned(
              bottom: -155,
              left: -105,
              child: Container(
                width: 330,
                height: 330,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1469B8)
                      .withValues(alpha: isDark ? 0.18 : 0.08),
                ),
              ),
            ),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 76, 20, 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Card(
                    elevation: 18,
                    shadowColor: const Color(0xFF071F49)
                        .withValues(alpha: isDark ? 0.28 : 0.12),
                    color: Theme.of(context).colorScheme.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: isDark ? 0.12 : 0.06),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(26),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildBrand(),
                            const SizedBox(height: 30),
                            Text(
                              _isLogin
                                  ? _text('ยินดีต้อนรับกลับ', 'Welcome back')
                                  : _text(
                                      'สร้างบัญชี DeptClaim',
                                      'Create your DeptClaim account',
                                    ),
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _isLogin
                                  ? _text(
                                      'เข้าสู่ระบบเพื่อจัดการการเบิกวัสดุของคุณ',
                                      'Sign in to manage your material requests.',
                                    )
                                  : _text(
                                      'สมัครสมาชิกเพื่อเริ่มใช้งานระบบเบิกวัสดุ',
                                      'Create an account to start making requests.',
                                    ),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (!_isLogin) ...[
                              const SizedBox(height: 22),
                              _buildAvatarPicker(),
                              const SizedBox(height: 20),
                              TextFormField(
                                controller: _nameController,
                                textCapitalization: TextCapitalization.words,
                                autofillHints: const [AutofillHints.name],
                                decoration: InputDecoration(
                                  labelText: _text(
                                    'ชื่อที่แสดง',
                                    'Display name',
                                  ),
                                  prefixIcon: Icon(
                                    Icons.person_outline_rounded,
                                  ),
                                  border: OutlineInputBorder(),
                                ),
                                validator: (value) {
                                  if (!_isLogin &&
                                      (value == null || value.trim().isEmpty)) {
                                    return _text(
                                      'กรุณากรอกชื่อที่แสดง',
                                      'Enter your display name.',
                                    );
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: _usernameController,
                                keyboardType: TextInputType.text,
                                autofillHints: const [AutofillHints.username],
                                textCapitalization: TextCapitalization.none,
                                decoration: InputDecoration(
                                  labelText: _text('ชื่อผู้ใช้', 'Username'),
                                  helperText: _text(
                                    'ใช้ a-z, 0-9, จุด ขีดกลาง หรือขีดล่าง (3-32 ตัว)',
                                    'Use a-z, 0-9, dot, dash, or underscore (3-32 characters).',
                                  ),
                                  prefixIcon: Icon(
                                    Icons.person_outline_rounded,
                                  ),
                                  border: OutlineInputBorder(),
                                ),
                                validator: (value) {
                                  if (!_isLogin &&
                                      !RegExp(
                                        r'^[a-zA-Z0-9][a-zA-Z0-9._-]{2,31}$',
                                      ).hasMatch(value?.trim() ?? '')) {
                                    return _text(
                                      'ชื่อผู้ใช้ต้องมี 3-32 ตัว และเริ่มด้วยตัวอักษรหรือตัวเลข',
                                      'Username must be 3-32 characters and start with a letter or number.',
                                    );
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 16),
                              if (_isLoadingDepartments)
                                const LinearProgressIndicator()
                              else
                                FormField<String>(
                                  key: ValueKey(_selectedDepartment?.id),
                                  initialValue: _selectedDepartment?.id,
                                  validator: (value) => value == null
                                      ? _text(
                                          'ไม่พบแผนกเทคโนโลยีสารสนเทศ (IT)',
                                          'Information Technology (IT) is unavailable.',
                                        )
                                      : null,
                                  builder: (field) => InputDecorator(
                                    decoration: InputDecoration(
                                      labelText: _text('แผนก', 'Department'),
                                      prefixIcon: Icon(Icons.apartment_rounded),
                                      suffixIcon: Icon(
                                        Icons.lock_outline_rounded,
                                        size: 19,
                                      ),
                                      border: OutlineInputBorder(),
                                      errorText: field.errorText,
                                    ),
                                    child: Text(
                                      _selectedDepartment == null
                                          ? _text(
                                              'ไม่พบแผนก IT',
                                              'IT department unavailable',
                                            )
                                          : _text(
                                              'เทคโนโลยีสารสนเทศ',
                                              'Information Technology (IT)',
                                            ),
                                    ),
                                  ),
                                ),
                            ],
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _isLogin
                                  ? _usernameController
                                  : _emailController,
                              keyboardType: _isLogin
                                  ? TextInputType.text
                                  : TextInputType.emailAddress,
                              autofillHints: [
                                _isLogin
                                    ? AutofillHints.username
                                    : AutofillHints.email,
                              ],
                              decoration: InputDecoration(
                                labelText: _isLogin
                                    ? _text('ชื่อผู้ใช้', 'Username')
                                    : _text('อีเมล', 'Email'),
                                prefixIcon: Icon(
                                  _isLogin
                                      ? Icons.person_outline_rounded
                                      : Icons.mail_outline_rounded,
                                ),
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                if (_isLogin) {
                                  final username = value?.trim() ?? '';
                                  if (username.isEmpty) {
                                    return _text(
                                      'กรุณากรอกชื่อผู้ใช้',
                                      'Enter your username.',
                                    );
                                  }
                                  return null;
                                }
                                final email = value?.trim() ?? '';
                                if (email.isEmpty ||
                                    !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                        .hasMatch(email)) {
                                  return _text(
                                    'กรุณากรอกอีเมลให้ถูกต้อง',
                                    'Enter a valid email address.',
                                  );
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              autofillHints: [
                                _isLogin
                                    ? AutofillHints.password
                                    : AutofillHints.newPassword,
                              ],
                              decoration: InputDecoration(
                                labelText: _text('รหัสผ่าน', 'Password'),
                                prefixIcon: const Icon(
                                  Icons.lock_outline_rounded,
                                ),
                                suffixIcon: IconButton(
                                  tooltip: _obscurePassword
                                      ? _text('แสดงรหัสผ่าน', 'Show password')
                                      : _text('ซ่อนรหัสผ่าน', 'Hide password'),
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                                border: const OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final password = value ?? '';
                                if (password.isEmpty) {
                                  return _text(
                                    'กรุณากรอกรหัสผ่าน',
                                    'Enter your password.',
                                  );
                                }
                                if (!_isLogin && password.length < 8) {
                                  return _text(
                                    'รหัสผ่านต้องมีอย่างน้อย 8 ตัวอักษร',
                                    'Use at least 8 characters.',
                                  );
                                }
                                return null;
                              },
                            ),
                            if (_isLogin) ...[
                              const SizedBox(height: 10),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _text(
                                        'username : ใส่ชื่อผู้ใช้ที่สมัคร หรืออีเมลที่ใช้สมัคร',
                                        'username: Enter your registered username or registration email.',
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _text(
                                        'password : ให้ใส่รหัสที่คุณลงทะเบียนไว้',
                                        'password: Enter the password you registered.',
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            if (!_isLogin) ...[
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: _confirmPasswordController,
                                obscureText: true,
                                decoration: InputDecoration(
                                  labelText: _text(
                                    'ยืนยันรหัสผ่าน',
                                    'Confirm password',
                                  ),
                                  prefixIcon: Icon(Icons.lock_reset_rounded),
                                  border: OutlineInputBorder(),
                                ),
                                validator: (value) {
                                  if (!_isLogin &&
                                      value != _passwordController.text) {
                                    return _text(
                                      'รหัสผ่านไม่ตรงกัน',
                                      'The passwords do not match.',
                                    );
                                  }
                                  return null;
                                },
                              ),
                            ],
                            if (_errorMessage != null) ...[
                              const SizedBox(height: 16),
                              _buildNotice(_errorMessage!, isError: true),
                            ],
                            if (_successMessage != null) ...[
                              const SizedBox(height: 16),
                              _buildNotice(_successMessage!),
                            ],
                            const SizedBox(height: 22),
                            FilledButton(
                              onPressed: _isSubmitting ? null : _submit,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF1266B1),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 15,
                                ),
                              ),
                              child: _isSubmitting
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      _isLogin
                                          ? _text('เข้าสู่ระบบ', 'Sign in')
                                          : _text(
                                              'สมัครสมาชิก',
                                              'Create account',
                                            ),
                                    ),
                            ),
                            const SizedBox(height: 14),
                            TextButton(
                              onPressed: _isSubmitting ? null : _toggleAuthMode,
                              child: Text(
                                _isLogin
                                    ? _text(
                                        'ยังไม่มีบัญชี? สมัครสมาชิก',
                                        'New here? Create an account',
                                      )
                                    : _text(
                                        'มีบัญชีอยู่แล้ว? เข้าสู่ระบบ',
                                        'Already registered? Sign in',
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 12,
              child: IconButton(
                tooltip: isDark
                    ? _text('เปลี่ยนเป็นธีมสว่าง', 'Switch to light theme')
                    : _text('เปลี่ยนเป็นธีมมืด', 'Switch to dark theme'),
                onPressed: widget.onThemeToggle,
                icon: Icon(
                  isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrand() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(19),
            gradient: const LinearGradient(
              colors: [Color(0xFF24C8F3), Color(0xFF1266B1)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: Image.asset(
              'assets/icon/Designer.png',
              key: const ValueKey('auth-brand-logo'),
              width: 62,
              height: 62,
              fit: BoxFit.cover,
              semanticLabel: 'DeptClaim logo',
            ),
          ),
        ),
        const SizedBox(width: 15),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'DeptClaim',
                style: TextStyle(
                  color: isDark ? Colors.white : const Color(0xFF102B4A),
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                _text(
                  'ระบบเบิกจ่ายวัสดุแผนก KPT IT',
                  'KPT IT · Material Requests',
                ),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAvatarPicker() {
    return Center(
      child: Column(
        children: [
          Stack(
            alignment: Alignment.bottomRight,
            children: [
              CircleAvatar(
                radius: 43,
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                child: _avatarBytes == null
                    ? Icon(
                        Icons.person_rounded,
                        size: 42,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : ClipOval(
                        child: Image.memory(
                          _avatarBytes!,
                          width: 86,
                          height: 86,
                          fit: BoxFit.cover,
                        ),
                      ),
              ),
              Material(
                color: const Color(0xFF168A68),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _pickAvatar,
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(
                      Icons.add_a_photo_outlined,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _pickAvatar,
            icon: const Icon(Icons.photo_library_outlined, size: 17),
            label: Text(
              _avatar == null
                  ? _text(
                      'เพิ่มรูปโปรไฟล์ (ไม่บังคับ)',
                      'Add profile photo (optional)',
                    )
                  : _text('เปลี่ยนรูปโปรไฟล์', 'Change profile photo'),
            ),
          ),
          Text(
            _text(
              'รูปโปรไฟล์จะถูกจัดเก็บใน bucket สาธารณะของระบบ',
              'Profile photos are stored in the app’s public storage bucket.',
            ),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontSize: 10),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildNotice(String message, {bool isError = false}) {
    final color = isError
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(message, style: TextStyle(color: color, fontSize: 12)),
    );
  }
}
