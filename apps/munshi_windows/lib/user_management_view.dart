import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_data/credentials.dart';
import 'package:pos_data/user_management.dart';
import 'access_cubit.dart';
import 'strings.dart';

class UserManagementView extends StatefulWidget {
  final AccessState state;
  const UserManagementView({super.key, required this.state});
  @override
  State<UserManagementView> createState() => _UserManagementViewState();
}

class _UserManagementViewState extends State<UserManagementView> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _username = TextEditingController();
  final _pin = TextEditingController(), _confirm = TextEditingController();
  final _reason = TextEditingController();
  String _role = 'cashier', _request = 'user-${secureHex(16)}';
  bool _adding = false, _active = true;
  ManagedUser? _selected;
  void _changed() => _request = 'user-${secureHex(16)}';
  @override
  void initState() {
    super.initState();
    for (final c in [_name, _username, _reason]) {
      c.addListener(_changed);
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _username, _pin, _confirm, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? text) =>
      (text ?? '').trim().isEmpty ? S.required : null;
  Future<void> _submit() async {
    if (widget.state.busy || !_form.currentState!.validate()) return;
    final access = context.read<AccessCubit>();
    if (_adding) {
      final pin = _pin.text;
      _pin.clear();
      _confirm.clear();
      await access.createUser(_request, _username.text, _name.text, _role, pin);
    } else if (_selected != null) {
      await access.changeUser(
        _request,
        _selected!,
        _role,
        _active,
        _reason.text,
      );
    }
    if (mounted && access.state.notice == 'userSaved') {
      setState(() {
        _adding = false;
        _selected = null;
        _name.clear();
        _username.clear();
        _reason.clear();
        _changed();
      });
    }
  }

  Widget _input(
    String label,
    TextEditingController c, {
    bool secret = false,
    String? Function(String?)? validate,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      key: ValueKey(label),
      controller: c,
      obscureText: secret,
      autocorrect: false,
      enableSuggestions: !secret,
      enabled: !widget.state.busy,
      decoration: InputDecoration(
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.always,
      ),
      validator: validate ?? _required,
      onFieldSubmitted: (_) => _submit(),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final access = context.read<AccessCubit>(), state = widget.state;
    final editing = _adding || _selected != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(S.users, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text(S.usersIntro),
        const SizedBox(height: 16),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              S.message(state.error!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (state.notice != null) Text(S.message(state.notice!)),
        if (!editing) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text(S.username)),
                DataColumn(label: Text(S.userName)),
                DataColumn(label: Text(S.userRole)),
                DataColumn(label: Text(S.active)),
                DataColumn(label: Text(S.editAccess)),
              ],
              rows: [
                for (final u in state.users)
                  DataRow(
                    cells: [
                      DataCell(Text(u.username)),
                      DataCell(Text(u.name)),
                      DataCell(Text(_roleName(u.role))),
                      DataCell(Text(u.active ? S.active : S.inactive)),
                      DataCell(
                        TextButton(
                          onPressed: state.busy
                              ? null
                              : () => setState(() {
                                  _selected = u;
                                  _role = u.role;
                                  _active = u.active;
                                  _reason.clear();
                                  _changed();
                                }),
                          child: const Text(S.editAccess),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: state.busy
                ? null
                : () => setState(() {
                    _adding = true;
                    _role = 'cashier';
                    _changed();
                  }),
            child: const Text(S.addUser),
          ),
          TextButton(
            onPressed: state.busy ? null : access.openUsers,
            child: const Text(S.refreshUsers),
          ),
        ] else
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_adding) ...[
                  _input(
                    S.userName,
                    _name,
                    validate: (v) =>
                        (v ?? '').trim().isEmpty || v!.trim().length > 160
                        ? S.required
                        : null,
                  ),
                  _input(
                    S.username,
                    _username,
                    validate: (v) =>
                        RegExp(
                          r'^[a-z][a-z0-9._-]{0,79}$',
                        ).hasMatch((v ?? '').trim().toLowerCase())
                        ? null
                        : S.usernameHelp,
                  ),
                ] else ...[
                  Text(
                    '${_selected!.name} · ${_selected!.username}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  const Text(S.accessEffect),
                  const SizedBox(height: 16),
                ],
                DropdownButtonFormField<String>(
                  key: ValueKey('user-role-$_adding-${_selected?.id}'),
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: S.userRole),
                  items: [
                    for (final role in ['cashier', 'manager', 'admin'])
                      DropdownMenuItem(
                        value: role,
                        child: Text(_roleName(role)),
                      ),
                  ],
                  onChanged: state.busy
                      ? null
                      : (v) => setState(() {
                          _role = v!;
                          _changed();
                        }),
                ),
                const SizedBox(height: 16),
                if (_adding) ...[
                  _input(
                    S.pin,
                    _pin,
                    secret: true,
                    validate: (v) => RegExp(r'^\d{6,12}$').hasMatch(v ?? '')
                        ? null
                        : S.pinHelp,
                  ),
                  _input(
                    S.confirmPin,
                    _confirm,
                    secret: true,
                    validate: (v) => v == _pin.text ? null : S.mismatch,
                  ),
                ] else ...[
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(S.active),
                    value: _active,
                    onChanged: state.busy
                        ? null
                        : (v) => setState(() {
                            _active = v!;
                            _changed();
                          }),
                  ),
                  _input(
                    S.accessReason,
                    _reason,
                    validate: (v) =>
                        (v ?? '').trim().isEmpty || v!.trim().length > 500
                        ? S.required
                        : null,
                  ),
                  Text(
                    '${_roleName(_selected!.role)} · ${_selected!.active ? S.active : S.inactive} → ${_roleName(_role)} · ${_active ? S.active : S.inactive}',
                  ),
                  const SizedBox(height: 16),
                ],
                FilledButton(
                  onPressed:
                      state.busy ||
                          (!_adding &&
                              _selected!.role == _role &&
                              _selected!.active == _active)
                      ? null
                      : _submit,
                  child: Text(
                    state.busy
                        ? S.working
                        : (_adding ? S.addUser : S.saveAccess),
                  ),
                ),
                TextButton(
                  onPressed: state.busy
                      ? null
                      : () => setState(() {
                          _adding = false;
                          _selected = null;
                          _pin.clear();
                          _confirm.clear();
                        }),
                  child: const Text(S.backUsers),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: state.busy ? null : access.showWorkspace,
          child: const Text(S.backWorkspace),
        ),
      ],
    );
  }

  String _roleName(String role) => switch (role) {
    'admin' => S.adminRole,
    'manager' => S.managerRole,
    _ => S.cashierRole,
  };
}
