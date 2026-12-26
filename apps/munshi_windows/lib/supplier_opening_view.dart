import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/credentials.dart';
import 'package:pos_data/supplier_opening.dart';
import 'access_cubit.dart';
import 'strings.dart';

class SupplierOpeningView extends StatefulWidget {
  final AccessState state;
  const SupplierOpeningView({super.key, required this.state});
  @override
  State<SupplierOpeningView> createState() => _SupplierOpeningViewState();
}

class _SupplierOpeningViewState extends State<SupplierOpeningView> {
  final _form = GlobalKey<FormState>();
  final _cost = TextEditingController(),
      _date = TextEditingController(),
      _note = TextEditingController(),
      _pin = TextEditingController(),
      _maximum = TextEditingController();
  String? _position, _role, _lastPending;
  String _request = 'supplier-opening-${secureHex(16)}',
      _limitRequest = 'supplier-opening-limit-${secureHex(16)}';
  int? _reviewedMax;
  @override
  void didUpdateWidget(covariant SupplierOpeningView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final pending = widget.state.supplierOpening?.pending;
    if (_lastPending != null &&
        pending == null &&
        !widget.state.busy &&
        widget.state.error == null) {
      _cost.clear();
      _date.clear();
      _note.clear();
      _pin.clear();
      _position = null;
      _request = 'supplier-opening-${secureHex(16)}';
    }
    _lastPending = pending?.command.requestId;
  }

  @override
  void dispose() {
    for (final c in [_cost, _date, _note, _pin, _maximum]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _valid(
    String? value,
    int Function(String) parse, {
    bool positive = false,
  }) {
    try {
      final n = parse((value ?? '').trim());
      if (n < 0 || (positive && n == 0)) return S.supplierOpeningInvalid;
      return null;
    } catch (_) {
      return S.supplierOpeningInvalid;
    }
  }

  Future<void> _stage() async {
    if (widget.state.busy || !_form.currentState!.validate()) return;
    final p = widget.state.supplierOpening!.supplier;
    await context.read<AccessCubit>().stageSupplierOpening(
      SupplierOpeningCommand(
        _request,
        p.id,
        p.name,
        _position!,
        _position == 'balanced' ? 0 : money(_cost.text.trim()),
        _date.text.trim(),
        _note.text,
      ),
    );
  }

  Future<void> _save() async {
    if (widget.state.busy || _pin.text.isEmpty) return;
    final pin = _pin.text;
    _pin.clear();
    await context.read<AccessCubit>().applySupplierOpening(pin);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state,
        flow = state.supplierOpening!,
        pending = flow.pending;
    final access = context.read<AccessCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          pending?.saved == true
              ? S.supplierOpeningSaved
              : pending != null
              ? S.supplierOpeningReview
              : S.supplierOpening,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        const Text(S.supplierOpeningHelp),
        const SizedBox(height: 12),
        Text(
          pending?.command.name ?? flow.supplier.name,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              S.supplierOpeningFailed,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (pending != null) ...[
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text(S.supplierOpeningPosition)),
                DataColumn(label: Text(S.supplierOpeningAmount), numeric: true),
              ],
              rows: [
                DataRow(
                  cells: [
                    DataCell(
                      Text(
                        S.supplierOpeningPositionLabel(
                          pending.command.position,
                        ),
                      ),
                    ),
                    DataCell(Text(formatMoney(pending.command.magnitudePaisa))),
                  ],
                ),
              ],
            ),
          ),
          Text('${S.supplierOpeningDate}: ${pending.command.date}'),
          Text('${S.supplierOpeningNote}: ${pending.command.note}'),
          const SizedBox(height: 12),
          if (!pending.saved) ...[
            TextField(
              controller: _pin,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: S.supplierOpeningPin,
              ),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: state.busy ? null : _save,
              child: const Text(S.supplierOpeningSave),
            ),
          ],
          TextButton(
            onPressed: state.busy ? null : access.dismissSupplierOpening,
            child: Text(
              pending.saved ? S.supplierOpeningDone : S.supplierOpeningCancel,
            ),
          ),
        ] else if (flow.hasActivity)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(S.supplierOpeningBlocked),
          )
        else if (!flow.limits.containsKey(state.user?.role))
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(S.supplierOpeningNoLimit),
          )
        else
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                Text(
                  '${S.supplierOpeningLimitSaved}: ${formatMoney(flow.limits[state.user!.role]!)}',
                ),
                DropdownButtonFormField<String>(
                  initialValue: _position,
                  decoration: const InputDecoration(
                    labelText: S.supplierOpeningPosition,
                  ),
                  items: [
                    for (final position in ['payable', 'advance', 'balanced'])
                      DropdownMenuItem(
                        value: position,
                        child: Text(S.supplierOpeningPositionLabel(position)),
                      ),
                  ],
                  onChanged: state.busy
                      ? null
                      : (v) => setState(() {
                          _position = v;
                          if (v == 'balanced') {
                            _cost.text = '0';
                          } else {
                            _cost.clear();
                          }
                        }),
                  validator: (v) => v == null ? S.supplierOpeningInvalid : null,
                ),
                TextFormField(
                  controller: _cost,
                  enabled: _position != 'balanced',
                  decoration: const InputDecoration(
                    labelText: S.supplierOpeningAmount,
                  ),
                  validator: (v) => _position == 'balanced'
                      ? null
                      : _valid(v, money, positive: true),
                ),
                TextFormField(
                  controller: _date,
                  decoration: const InputDecoration(
                    labelText: S.supplierOpeningDate,
                  ),
                  validator: (v) {
                    final s = (v ?? '').trim(), d = DateTime.tryParse(s);
                    return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s) &&
                            d != null &&
                            d.toIso8601String().substring(0, 10) == s
                        ? null
                        : S.supplierOpeningInvalid;
                  },
                ),
                TextFormField(
                  controller: _note,
                  decoration: const InputDecoration(
                    labelText: S.supplierOpeningNote,
                  ),
                  maxLength: 1000,
                  validator: (v) =>
                      v == null ||
                          v.trim().isEmpty ||
                          v.contains(RegExp(r'[\x00-\x1f\x7f]'))
                      ? S.supplierOpeningInvalid
                      : null,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: state.busy ? null : _stage,
                  child: const Text(S.supplierOpeningReview),
                ),
              ],
            ),
          ),
        if (pending == null && state.user?.role == 'admin')
          ExpansionTile(
            title: const Text(S.supplierOpeningLimit),
            children: [
              const Text(S.supplierOpeningLimitHelp),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(
                  labelText: S.supplierOpeningRole,
                ),
                items: [
                  for (final role in ['admin', 'manager'])
                    DropdownMenuItem(value: role, child: Text(role)),
                ],
                onChanged: state.busy || _reviewedMax != null
                    ? null
                    : (v) => setState(() => _role = v),
              ),
              TextField(
                controller: _maximum,
                enabled: !state.busy && _reviewedMax == null,
                decoration: const InputDecoration(
                  labelText: S.supplierOpeningMax,
                ),
              ),
              if (_reviewedMax == null)
                TextButton(
                  onPressed: state.busy
                      ? null
                      : () {
                          final error = _valid(_maximum.text, money);
                          if (_role != null && error == null)
                            setState(
                              () => _reviewedMax = money(_maximum.text.trim()),
                            );
                        },
                  child: const Text(S.supplierOpeningReviewLimit),
                )
              else ...[
                Text('$_role: ${formatMoney(_reviewedMax!)}'),
                FilledButton(
                  onPressed: state.busy
                      ? null
                      : () async {
                          await access.reviewSupplierOpeningLimit(
                            _limitRequest,
                            _role!,
                            _reviewedMax!,
                          );
                          if (mounted && access.state.error == null)
                            setState(() {
                              _reviewedMax = null;
                              _maximum.clear();
                              _limitRequest =
                                  'supplier-opening-limit-${secureHex(16)}';
                            });
                        },
                  child: const Text(S.supplierOpeningSaveLimit),
                ),
                TextButton(
                  onPressed: state.busy
                      ? null
                      : () => setState(() => _reviewedMax = null),
                  child: const Text(S.supplierOpeningCancel),
                ),
              ],
            ],
          ),
        TextButton(
          onPressed: state.busy
              ? null
              : () => access.openSupplier(flow.supplier.id),
          child: const Text(S.supplierBackAccount),
        ),
      ],
    );
  }
}
