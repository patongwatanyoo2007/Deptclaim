import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'app_locale.dart';
import 'auth_service.dart';
import 'backend_api.dart';
import 'profile_image_cropper.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.auth,
    required this.account,
    required this.isDarkMode,
    required this.locale,
    required this.onThemeChanged,
    required this.onLocaleChanged,
    required this.onAvatarChanged,
  });

  final DeptClaimAuthService auth;
  final DeptClaimAccount account;
  final bool isDarkMode;
  final Locale locale;
  final Future<void> Function(bool) onThemeChanged;
  final Future<void> Function(Locale) onLocaleChanged;
  final ValueChanged<String> onAvatarChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _nameController = TextEditingController();
  final _imagePicker = ImagePicker();
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _nameController.text = widget.account.displayName;
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.account.displayName != widget.account.displayName) {
      _nameController.text = widget.account.displayName;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String _text(String thai, String english) => appText(context, thai, english);

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
        ),
      );
  }

  Future<void> _changeAvatar() async {
    try {
      final image = await pickCroppedProfileImage(
        context,
        picker: _imagePicker,
      );
      if (image == null || !mounted) return;
      setState(() => _isBusy = true);
      final url = await widget.auth.updateAvatar(image);
      widget.onAvatarChanged(url);
      _showMessage(_text('เปลี่ยนรูปโปรไฟล์แล้ว', 'Profile photo updated.'));
    } on DeptClaimApiException catch (error) {
      _showMessage(error.message, isError: true);
    } on PlatformException catch (error) {
      _showMessage(
        _text('เปิดรูปภาพไม่สำเร็จ', 'Could not open the photo') +
            (error.message == null ? '.' : ': ${error.message}'),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _saveDisplayName() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || name.length > 100) {
      _showMessage(
        _text(
          'กรุณากรอกชื่อ 1 ถึง 100 ตัวอักษร',
          'Enter a name between 1 and 100 characters.',
        ),
        isError: true,
      );
      return;
    }

    await _run(
      () => widget.auth.updateDisplayName(name),
      successMessage: _text('บันทึกชื่อแล้ว', 'Name saved.'),
    );
  }

  Future<void> _selectTheme(bool isDarkMode) async {
    await _run(
      () => widget.onThemeChanged(isDarkMode),
      successMessage: _text('บันทึกการแสดงผลแล้ว', 'Appearance saved.'),
    );
  }

  Future<void> _selectLocale(Locale locale) async {
    await _run(
      () => widget.onLocaleChanged(locale),
      successMessage: _text('เปลี่ยนภาษาแล้ว', 'Language changed.'),
    );
  }

  Future<void> _changePassword() async {
    final formKey = GlobalKey<FormState>();
    final passwordController = TextEditingController();
    final confirmController = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(_text('เปลี่ยนรหัสผ่าน', 'Change password')),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: _text('รหัสผ่านใหม่', 'New password'),
                  ),
                  validator: (value) {
                    if ((value ?? '').length < 8) {
                      return _text(
                        'รหัสผ่านต้องมีอย่างน้อย 8 ตัวอักษร',
                        'Use at least 8 characters.',
                      );
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: confirmController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: _text('ยืนยันรหัสผ่านใหม่', 'Confirm password'),
                  ),
                  validator: (value) => value != passwordController.text
                      ? _text(
                          'รหัสผ่านไม่ตรงกัน',
                          'The passwords do not match.',
                        )
                      : null,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(_text('ยกเลิก', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, passwordController.text);
                } else {
                  setDialogState(() {});
                }
              },
              child: Text(_text('บันทึกรหัสผ่าน', 'Save password')),
            ),
          ],
        ),
      ),
    );
    passwordController.dispose();
    confirmController.dispose();
    if (password == null || !mounted) return;
    await _run(
      () => widget.auth.updatePassword(password),
      successMessage: _text('เปลี่ยนรหัสผ่านแล้ว', 'Password updated.'),
    );
  }

  Future<void> _signOut() async {
    final shouldSignOut = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_text('ออกจากระบบ', 'Sign out')),
        content: Text(
          _text(
            'ต้องการออกจากระบบในอุปกรณ์นี้หรือไม่?',
            'Sign out of DeptClaim on this device?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_text('ยกเลิก', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_text('ออกจากระบบ', 'Sign out')),
          ),
        ],
      ),
    );
    if (shouldSignOut != true || !mounted) return;
    await _run(widget.auth.signOut);
  }

  Future<void> _deleteAccount() async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_forever_outlined),
        title: Text(_text('ลบบัญชีถาวร?', 'Permanently delete account?')),
        content: Text(
          _text(
            'การลบนี้ย้อนกลับไม่ได้ ระบบจะลบโปรไฟล์และการแจ้งเตือน '
                'พร้อมลบรูปโปรไฟล์ ส่วนรายการเบิกเดิมจะเก็บไว้เพื่อประวัติ '
                'แต่ไม่ระบุชื่อผู้ขอ',
            'This cannot be undone. Your profile, notifications, and profile '
                'photos will be deleted. Existing requests are retained for '
                'record-keeping but anonymized.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_text('ยกเลิก', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_text('ยืนยันลบบัญชี', 'Delete account')),
          ),
        ],
      ),
    );
    if (shouldDelete != true || !mounted) return;

    setState(() => _isBusy = true);
    try {
      await widget.auth.deleteAccount();
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } on DeptClaimApiException catch (error) {
      _showMessage(error.message, isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _run(
    Future<void> Function() action, {
    String? successMessage,
  }) async {
    setState(() => _isBusy = true);
    try {
      await action();
      if (successMessage != null) _showMessage(successMessage);
    } on DeptClaimApiException catch (error) {
      _showMessage(error.message, isError: true);
    } on StateError catch (error) {
      _showMessage(error.message, isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_text('การตั้งค่า', 'Settings')),
        backgroundColor: theme.scaffoldBackgroundColor,
      ),
      body: AbsorbPointer(
        absorbing: _isBusy,
        child: ListView(
          key: const ValueKey('settings-list'),
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
          children: [
            _sectionTitle(
              _text('บัญชีและโปรไฟล์', 'Account and profile'),
              Icons.person_outline_rounded,
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 32,
                          backgroundColor: colorScheme.primaryContainer,
                          backgroundImage: widget.account.avatarUrl == null
                              ? null
                              : NetworkImage(widget.account.avatarUrl!),
                          child: widget.account.avatarUrl == null
                              ? Text(
                                  widget.account.displayName.isEmpty
                                      ? '?'
                                      : widget
                                            .account
                                            .displayName
                                            .characters
                                            .first,
                                )
                              : null,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.account.displayName,
                                style: theme.textTheme.titleMedium,
                              ),
                              Text(
                                widget.account.email,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: _text('เปลี่ยนรูป', 'Change photo'),
                          onPressed: _isBusy ? null : _changeAvatar,
                          icon: const Icon(Icons.photo_camera_outlined),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _nameController,
                      maxLength: 100,
                      decoration: InputDecoration(
                        labelText: _text('ชื่อที่แสดง', 'Display name'),
                        prefixIcon: const Icon(Icons.badge_outlined),
                      ),
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _saveDisplayName(),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.tonalIcon(
                        onPressed: _isBusy ? null : _saveDisplayName,
                        icon: const Icon(Icons.save_outlined),
                        label: Text(_text('บันทึกชื่อ', 'Save name')),
                      ),
                    ),
                    const Divider(height: 28),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.lock_outline_rounded),
                      title: Text(_text('รหัสผ่าน', 'Password')),
                      subtitle: Text(
                        _text(
                          'เปลี่ยนรหัสผ่านสำหรับบัญชีนี้',
                          'Update the password for this account.',
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _isBusy ? null : _changePassword,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            _sectionTitle(
              _text('รูปลักษณ์และภาษา', 'Appearance and language'),
              Icons.palette_outlined,
            ),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: Icon(
                      widget.isDarkMode
                          ? Icons.dark_mode_outlined
                          : Icons.light_mode_outlined,
                    ),
                    title: Text(_text('ธีมมืด', 'Dark theme')),
                    subtitle: Text(
                      _text(
                        'ปรับสีสำหรับใช้งานในที่มืด',
                        'Use a dark color scheme.',
                      ),
                    ),
                    value: widget.isDarkMode,
                    onChanged: _isBusy ? null : _selectTheme,
                  ),
                  const Divider(height: 1, indent: 18, endIndent: 18),
                  ListTile(
                    leading: const Icon(Icons.translate_rounded),
                    title: Text(_text('ภาษาแอป', 'App language')),
                    trailing: DropdownButton<String>(
                      value: widget.locale.languageCode,
                      underline: const SizedBox.shrink(),
                      items: [
                        DropdownMenuItem(
                          value: 'th',
                          child: Text(_text('ไทย', 'Thai')),
                        ),
                        DropdownMenuItem(
                          value: 'en',
                          child: Text(_text('อังกฤษ', 'English')),
                        ),
                      ],
                      onChanged: _isBusy
                          ? null
                          : (value) {
                              if (value != null) {
                                _selectLocale(Locale(value));
                              }
                            },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _sectionTitle(
              _text('ความปลอดภัย', 'Security'),
              Icons.shield_outlined,
            ),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.logout_rounded),
                    title: Text(_text('ออกจากระบบ', 'Sign out')),
                    onTap: _isBusy ? null : _signOut,
                  ),
                  const Divider(height: 1, indent: 18, endIndent: 18),
                  ListTile(
                    key: const ValueKey('delete-account'),
                    leading: Icon(
                      Icons.delete_outline_rounded,
                      color: colorScheme.error,
                    ),
                    title: Text(
                      _text('ลบบัญชี', 'Delete account'),
                      style: TextStyle(color: colorScheme.error),
                    ),
                    subtitle: Text(
                      _text(
                        'ลบข้อมูลบัญชีอย่างถาวร',
                        'Permanently remove your account.',
                      ),
                    ),
                    onTap: _isBusy ? null : _deleteAccount,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: Text(
                'DeptClaim · ${_text('ระบบเบิกวัสดุแผนกวิชา', 'Department supplies claims')}',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: _isBusy
          ? const FloatingActionButton(
              onPressed: null,
              child: CircularProgressIndicator(),
            )
          : null,
    );
  }

  Widget _sectionTitle(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
      child: Row(
        children: [
          Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Text(title, style: Theme.of(context).textTheme.titleSmall),
        ],
      ),
    );
  }
}
