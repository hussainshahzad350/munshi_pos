import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/credentials.dart';
import 'package:pos_data/saved_prices.dart';
import 'access_cubit.dart';
import 'strings.dart';

class SavedPriceView extends StatefulWidget {
  final AccessState state;
  const SavedPriceView({super.key, required this.state});
  @override
  State<SavedPriceView> createState() => _SavedPriceViewState();
}

class _SavedPriceViewState extends State<SavedPriceView> {
  final _form = GlobalKey<FormState>();
  final _rate = TextEditingController(), _reason = TextEditingController();
  String _request = 'price-${secureHex(16)}';
  String? _unit, _previous;
  @override
  void didUpdateWidget(covariant SavedPriceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final review = widget.state.priceFlow?.review;
    if (_previous != null &&
        review == null &&
        !widget.state.busy &&
        widget.state.error == null) {
      _rate.clear();
      _reason.clear();
      _unit = null;
      _request = 'price-${secureHex(16)}';
    }
    _previous = review?.command.requestId;
  }

  @override
  void dispose() {
    _rate.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _review() async {
    if (widget.state.busy || !_form.currentState!.validate()) return;
    final flow = widget.state.priceFlow!;
    await context.read<AccessCubit>().stagePrice(
      PriceCommand(
        _request,
        flow.product.id,
        money(_rate.text.trim()),
        _unit!,
        _reason.text,
        flow.current?.revision ?? 0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state, flow = state.priceFlow!, review = flow.review;
    final access = context.read<AccessCubit>();
    final old = review == null ? flow.current : review.previous;
    final units = switch (flow.product.baseUnit) {
      'pc' => ['pc'],
      'g' => ['g', 'kg'],
      _ => ['ml', 'L'],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          review?.saved == true
              ? S.priceSaved
              : review == null
              ? S.savedPrices
              : S.priceReview,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        const Text(S.priceHelp),
        const SizedBox(height: 12),
        Text(review?.productName ?? flow.product.name),
        Text('${S.baseUnit}: ${review?.baseUnit ?? flow.product.baseUnit}'),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              S.priceFailed,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: const [
              DataColumn(label: Text('')),
              DataColumn(label: Text(S.priceRate), numeric: true),
              DataColumn(label: Text(S.priceUnit)),
            ],
            rows: [
              DataRow(
                cells: [
                  DataCell(
                    Text(review == null ? S.priceCurrent : S.pricePrevious),
                  ),
                  DataCell(
                    Text(
                      old == null ? S.priceNotSet : formatMoney(old.ratePaisa),
                    ),
                  ),
                  DataCell(Text(old?.unit ?? '—')),
                ],
              ),
              if (review != null)
                DataRow(
                  cells: [
                    const DataCell(Text(S.priceNew)),
                    DataCell(Text(formatMoney(review.command.ratePaisa))),
                    DataCell(Text(review.command.unit)),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (review == null)
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const ValueKey('price-rate'),
                  controller: _rate,
                  decoration: const InputDecoration(labelText: S.priceRate),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (value) {
                    try {
                      if (money((value ?? '').trim()) > 0) return null;
                    } catch (_) {}
                    return S.priceInvalid;
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('price-unit-$_request'),
                  initialValue: _unit,
                  decoration: const InputDecoration(labelText: S.priceUnit),
                  items: [
                    for (final unit in units)
                      DropdownMenuItem(value: unit, child: Text(unit)),
                  ],
                  onChanged: state.busy
                      ? null
                      : (value) => setState(() => _unit = value),
                  validator: (value) =>
                      value == null ? S.priceUnitRequired : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('price-reason'),
                  controller: _reason,
                  maxLength: 500,
                  decoration: const InputDecoration(labelText: S.priceReason),
                  validator: (value) {
                    final text = (value ?? '').trim();
                    return text.isEmpty ||
                            text.length > 500 ||
                            text.contains(RegExp(r'[\x00-\x1f\x7f]'))
                        ? S.priceReasonRequired
                        : null;
                  },
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: state.busy ? null : _review,
                  child: const Text(S.priceReview),
                ),
              ],
            ),
          ),
        if (review != null) ...[
          Text('${S.priceReasonShort}: ${review.command.reason}'),
          const SizedBox(height: 20),
          if (!review.saved)
            FilledButton(
              onPressed: state.busy ? null : access.applyPrice,
              child: const Text(S.priceSave),
            ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: state.busy ? null : access.dismissPrice,
            child: Text(review.saved ? S.priceDone : S.priceCancel),
          ),
        ],
        const SizedBox(height: 12),
        TextButton(
          onPressed: state.busy ? null : () => access.openCatalogue(),
          child: const Text(S.products),
        ),
        if (flow.history.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(S.priceHistory, style: Theme.of(context).textTheme.titleMedium),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text(S.priceOld), numeric: true),
                DataColumn(label: Text(S.priceOldUnit)),
                DataColumn(label: Text(S.priceNewRate), numeric: true),
                DataColumn(label: Text(S.priceNewUnit)),
                DataColumn(label: Text(S.priceActor)),
                DataColumn(label: Text(S.priceTime)),
                DataColumn(label: Text(S.priceReasonShort)),
              ],
              rows: [
                for (final entry in flow.history)
                  DataRow(
                    cells: [
                      DataCell(
                        Text(
                          entry.oldRatePaisa == null
                              ? S.priceNotSet
                              : formatMoney(entry.oldRatePaisa!),
                        ),
                      ),
                      DataCell(Text(entry.oldUnit ?? '—')),
                      DataCell(Text(formatMoney(entry.ratePaisa))),
                      DataCell(Text(entry.unit)),
                      DataCell(Text(entry.actorId)),
                      DataCell(
                        Text(
                          DateTime.fromMillisecondsSinceEpoch(
                            entry.enteredMs,
                            isUtc: true,
                          ).toIso8601String(),
                        ),
                      ),
                      DataCell(
                        Tooltip(
                          message: entry.reason,
                          child: SizedBox(
                            width: 240,
                            child: Text(
                              entry.reason,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
