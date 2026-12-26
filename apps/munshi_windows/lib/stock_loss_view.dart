import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/credentials.dart';
import 'package:pos_data/stock_loss.dart';
import 'access_cubit.dart';
import 'strings.dart';

class StockLossView extends StatefulWidget {
  final AccessState state;
  const StockLossView({super.key, required this.state});
  @override
  State<StockLossView> createState() => _StockLossViewState();
}

class _StockLossViewState extends State<StockLossView> {
  final _form = GlobalKey<FormState>();
  final _quantity = TextEditingController(),
      _date = TextEditingController(),
      _note = TextEditingController(),
      _pin = TextEditingController(),
      _maximum = TextEditingController();
  String? _unit, _role, _lastPending, _reason;
  String _request = 'stock-loss-${secureHex(16)}',
      _limitRequest = 'stock-limit-${secureHex(16)}';
  int? _reviewedMax;
  @override
  void didUpdateWidget(covariant StockLossView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final pending = widget.state.stockLoss?.pending;
    if (_lastPending != null &&
        pending == null &&
        !widget.state.busy &&
        widget.state.error == null) {
      _quantity.clear();
      _reason = null;
      _date.clear();
      _note.clear();
      _pin.clear();
      _unit = null;
      _request = 'stock-loss-${secureHex(16)}';
    }
    _lastPending = pending?.command.requestId;
  }

  @override
  void dispose() {
    for (final c in [_quantity, _date, _note, _pin, _maximum]) {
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
      if (n < 0 || (positive && n == 0)) return S.stockLossInvalid;
      return null;
    } catch (_) {
      return S.stockLossInvalid;
    }
  }

  Future<void> _stage() async {
    if (widget.state.busy || !_form.currentState!.validate()) return;
    final p = widget.state.stockLoss!.product;
    await context.read<AccessCubit>().stageStockLoss(
      StockLossInput(
        _request,
        p.id,
        _quantity.text.trim(),
        _unit!,
        _date.text.trim(),
        _reason!,
        _note.text,
      ),
    );
  }

  Future<void> _save() async {
    if (widget.state.busy || _pin.text.isEmpty) return;
    final pin = _pin.text;
    _pin.clear();
    await context.read<AccessCubit>().applyStockLoss(pin);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state, flow = state.stockLoss!, pending = flow.pending;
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
              ? S.stockLossSaved
              : pending != null
              ? S.stockLossReview
              : S.stockLoss,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        const Text(S.stockLossHelp),
        const SizedBox(height: 12),
        Text(
          pending?.command.name ?? flow.product.name,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              S.stockLossFailed,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (pending != null) ...[
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text(S.stockLossQuantity), numeric: true),
                DataColumn(label: Text(S.stockLossUnit)),
                DataColumn(label: Text(S.stockLossCost), numeric: true),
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
          Text('${S.lossReason}: ${S.lossReasonLabel(pending.command.reason)}'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 16,
              horizontalMargin: 12,
              columns: const [
                DataColumn(label: Text(S.lossRemainingQuantity), numeric: true),
                DataColumn(label: Text(S.baseUnit)),
                DataColumn(label: Text(S.lossRemainingValue), numeric: true),
              ],
              rows: [
                DataRow(
                  cells: [
                    DataCell(Text('${pending.command.remainingQuantityBase}')),
                    DataCell(Text(pending.command.baseUnit)),
                    DataCell(
                      Text(formatMoney(pending.command.remainingValuePaisa)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Text('${S.stockLossDate}: ${pending.command.date}'),
          Text('${S.stockLossNote}: ${pending.command.note}'),
          const SizedBox(height: 12),
          if (!pending.saved) ...[
            TextField(
              controller: _pin,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: const InputDecoration(labelText: S.stockLossPin),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: state.busy ? null : _save,
              child: const Text(S.stockLossSave),
            ),
          ],
          TextButton(
            onPressed: state.busy ? null : access.dismissStockLoss,
            child: Text(pending.saved ? S.stockLossDone : S.stockLossCancel),
          ),
        ] else if (flow.quantityBase <= 0)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(S.lossNoStock),
          )
        else if (!flow.limits.containsKey(state.user?.role))
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(S.stockLossNoLimit),
          )
        else
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                Text(
                  '${S.stockLossLimitSaved}: ${formatMoney(flow.limits[state.user!.role]!)}',
                ),
                TextFormField(
                  controller: _quantity,
                  decoration: const InputDecoration(
                    labelText: S.stockLossQuantity,
                  ),
                  validator: (v) => _unit == null
                      ? S.stockLossInvalid
                      : _valid(v, (s) => quantity(s, _unit!), positive: true),
                ),
                DropdownButtonFormField<String>(
                  initialValue: _unit,
                  decoration: const InputDecoration(labelText: S.stockLossUnit),
                  items: [
                    for (final unit in units)
                      DropdownMenuItem(value: unit, child: Text(unit)),
                  ],
                  onChanged: state.busy
                      ? null
                      : (v) => setState(() => _unit = v),
                  validator: (v) => v == null ? S.stockLossInvalid : null,
                ),
                DropdownButtonFormField<String>(
                  initialValue: _reason,
                  decoration: const InputDecoration(labelText: S.lossReason),
                  items: [
                    for (final reason in ['damaged', 'spoiled', 'missing'])
                      DropdownMenuItem(
                        value: reason,
                        child: Text(S.lossReasonLabel(reason)),
                      ),
                  ],
                  onChanged: state.busy
                      ? null
                      : (v) => setState(() => _reason = v),
                  validator: (v) => v == null ? S.stockLossInvalid : null,
                ),
                TextFormField(
                  controller: _date,
                  decoration: const InputDecoration(labelText: S.stockLossDate),
                  validator: (v) {
                    final s = (v ?? '').trim(), d = DateTime.tryParse(s);
                    return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s) &&
                            d != null &&
                            d.toIso8601String().substring(0, 10) == s
                        ? null
                        : S.stockLossInvalid;
                  },
                ),
                TextFormField(
                  controller: _note,
                  decoration: const InputDecoration(labelText: S.stockLossNote),
                  maxLength: 1000,
                  validator: (v) =>
                      v == null ||
                          v.trim().isEmpty ||
                          v.contains(RegExp(r'[\x00-\x1f\x7f]'))
                      ? S.stockLossInvalid
                      : null,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: state.busy ? null : _stage,
                  child: const Text(S.stockLossReview),
                ),
              ],
            ),
          ),
        if (pending == null && state.user?.role == 'admin')
          ExpansionTile(
            title: const Text(S.stockLossLimit),
            children: [
              const Text(S.stockLossLimitHelp),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: S.stockLossRole),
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
                decoration: const InputDecoration(labelText: S.stockLossMax),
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
                  child: const Text(S.stockLossReviewLimit),
                )
              else ...[
                Text('$_role: ${formatMoney(_reviewedMax!)}'),
                FilledButton(
                  onPressed: state.busy
                      ? null
                      : () async {
                          await access.reviewLossLimit(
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
                  child: const Text(S.stockLossSaveLimit),
                ),
                TextButton(
                  onPressed: state.busy
                      ? null
                      : () => setState(() => _reviewedMax = null),
                  child: const Text(S.stockLossCancel),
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
