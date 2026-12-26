import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/credentials.dart';
import 'package:pos_data/stock_opening.dart';
import 'access_cubit.dart';
import 'strings.dart';

class StockOpeningView extends StatefulWidget {
  final AccessState state;
  const StockOpeningView({super.key, required this.state});
  @override
  State<StockOpeningView> createState() => _StockOpeningViewState();
}

class _StockOpeningViewState extends State<StockOpeningView> {
  final _form = GlobalKey<FormState>();
  final _quantity = TextEditingController(),
      _cost = TextEditingController(),
      _date = TextEditingController(),
      _note = TextEditingController(),
      _pin = TextEditingController(),
      _maximum = TextEditingController();
  String? _unit, _role, _lastPending;
  String _request = 'stock-opening-${secureHex(16)}',
      _limitRequest = 'stock-limit-${secureHex(16)}';
  int? _reviewedMax;
  @override
  void didUpdateWidget(covariant StockOpeningView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final pending = widget.state.stockOpening?.pending;
    if (_lastPending != null &&
        pending == null &&
        !widget.state.busy &&
        widget.state.error == null) {
      _quantity.clear();
      _cost.clear();
      _date.clear();
      _note.clear();
      _pin.clear();
      _unit = null;
      _request = 'stock-opening-${secureHex(16)}';
    }
    _lastPending = pending?.command.requestId;
  }

  @override
  void dispose() {
    for (final c in [_quantity, _cost, _date, _note, _pin, _maximum]) {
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
      if (n < 0 || (positive && n == 0)) return S.stockOpeningInvalid;
      return null;
    } catch (_) {
      return S.stockOpeningInvalid;
    }
  }

  Future<void> _stage() async {
    if (widget.state.busy || !_form.currentState!.validate()) return;
    final p = widget.state.stockOpening!.product;
    await context.read<AccessCubit>().stageStockOpening(
      StockOpeningCommand(
        _request,
        p.id,
        p.name,
        p.baseUnit,
        _quantity.text.trim(),
        _unit!,
        money(_cost.text.trim()),
        _date.text.trim(),
        _note.text,
      ),
    );
  }

  Future<void> _save() async {
    if (widget.state.busy || _pin.text.isEmpty) return;
    final pin = _pin.text;
    _pin.clear();
    await context.read<AccessCubit>().applyStockOpening(pin);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state,
        flow = state.stockOpening!,
        pending = flow.pending;
    final access = context.read<AccessCubit>();
    final units = switch (flow.product.baseUnit) {
      'pc' => ['pc'],
      'g' => ['g', 'kg'],
      _ => ['ml', 'L'],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          pending?.saved == true
              ? S.stockOpeningSaved
              : pending != null
              ? S.stockOpeningReview
              : S.stockOpening,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        const Text(S.stockOpeningHelp),
        const SizedBox(height: 12),
        Text(
          pending?.command.name ?? flow.product.name,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              S.stockOpeningFailed,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (pending != null) ...[
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text(S.stockOpeningQuantity), numeric: true),
                DataColumn(label: Text(S.stockOpeningUnit)),
                DataColumn(label: Text(S.stockOpeningCost), numeric: true),
              ],
              rows: [
                DataRow(
                  cells: [
                    DataCell(Text(pending.command.quantityText)),
                    DataCell(Text(pending.command.unit)),
                    DataCell(Text(formatMoney(pending.command.valuePaisa))),
                  ],
                ),
              ],
            ),
          ),
          Text('${S.stockOpeningDate}: ${pending.command.date}'),
          Text('${S.stockOpeningNote}: ${pending.command.note}'),
          const SizedBox(height: 12),
          if (!pending.saved) ...[
            TextField(
              controller: _pin,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: const InputDecoration(labelText: S.stockOpeningPin),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: state.busy ? null : _save,
              child: const Text(S.stockOpeningSave),
            ),
          ],
          TextButton(
            onPressed: state.busy ? null : access.dismissStockOpening,
            child: Text(
              pending.saved ? S.stockOpeningDone : S.stockOpeningCancel,
            ),
          ),
        ] else if (flow.hasMovements)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(S.stockHasMovements),
          )
        else if (!flow.limits.containsKey(state.user?.role))
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(S.stockOpeningNoLimit),
          )
        else
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                Text(
                  '${S.stockOpeningLimitSaved}: ${formatMoney(flow.limits[state.user!.role]!)}',
                ),
                TextFormField(
                  controller: _quantity,
                  decoration: const InputDecoration(
                    labelText: S.stockOpeningQuantity,
                  ),
                  validator: (v) => _unit == null
                      ? S.stockOpeningInvalid
                      : _valid(v, (s) => quantity(s, _unit!), positive: true),
                ),
                DropdownButtonFormField<String>(
                  initialValue: _unit,
                  decoration: const InputDecoration(
                    labelText: S.stockOpeningUnit,
                  ),
                  items: [
                    for (final unit in units)
                      DropdownMenuItem(value: unit, child: Text(unit)),
                  ],
                  onChanged: state.busy
                      ? null
                      : (v) => setState(() => _unit = v),
                  validator: (v) => v == null ? S.stockOpeningInvalid : null,
                ),
                TextFormField(
                  controller: _cost,
                  decoration: const InputDecoration(
                    labelText: S.stockOpeningCost,
                  ),
                  validator: (v) => _valid(v, money),
                ),
                TextFormField(
                  controller: _date,
                  decoration: const InputDecoration(
                    labelText: S.stockOpeningDate,
                  ),
                  validator: (v) {
                    final s = (v ?? '').trim(), d = DateTime.tryParse(s);
                    return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s) &&
                            d != null &&
                            d.toIso8601String().substring(0, 10) == s
                        ? null
                        : S.stockOpeningInvalid;
                  },
                ),
                TextFormField(
                  controller: _note,
                  decoration: const InputDecoration(
                    labelText: S.stockOpeningNote,
                  ),
                  maxLength: 1000,
                  validator: (v) =>
                      v == null ||
                          v.trim().isEmpty ||
                          v.contains(RegExp(r'[\x00-\x1f\x7f]'))
                      ? S.stockOpeningInvalid
                      : null,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: state.busy ? null : _stage,
                  child: const Text(S.stockOpeningReview),
                ),
              ],
            ),
          ),
        if (pending == null && state.user?.role == 'admin')
          ExpansionTile(
            title: const Text(S.stockOpeningLimit),
            children: [
              const Text(S.stockOpeningLimitHelp),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(
                  labelText: S.stockOpeningRole,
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
                decoration: const InputDecoration(labelText: S.stockOpeningMax),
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
                  child: const Text(S.stockOpeningReviewLimit),
                )
              else ...[
                Text('$_role: ${formatMoney(_reviewedMax!)}'),
                FilledButton(
                  onPressed: state.busy
                      ? null
                      : () async {
                          await access.reviewStockLimit(
                            _limitRequest,
                            _role!,
                            _reviewedMax!,
                          );
                          if (mounted && access.state.error == null)
                            setState(() {
                              _reviewedMax = null;
                              _maximum.clear();
                              _limitRequest = 'stock-limit-${secureHex(16)}';
                            });
                        },
                  child: const Text(S.stockOpeningSaveLimit),
                ),
                TextButton(
                  onPressed: state.busy
                      ? null
                      : () => setState(() => _reviewedMax = null),
                  child: const Text(S.stockOpeningCancel),
                ),
              ],
            ],
          ),
        TextButton(
          onPressed: state.busy
              ? null
              : () => access.openStock(flow.product.id),
          child: const Text(S.stockReview),
        ),
      ],
    );
  }
}
