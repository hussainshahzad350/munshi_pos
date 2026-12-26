import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/account_setup.dart';
import 'access_cubit.dart';
import 'strings.dart';

String? _moneyError(String? value) {
  try {
    return money((value ?? '').trim()) < 0 ? S.invalidMoney : null;
  } catch (_) {
    return S.invalidMoney;
  }
}

String? _required(String? value) =>
    (value ?? '').trim().isEmpty ? S.required : null;
String? _dateError(String? value) {
  final text = (value ?? '').trim(),
      parsed = DateTime.tryParse((value ?? '').trim());
  return !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text) ||
          parsed == null ||
          parsed.toIso8601String().substring(0, 10) != text
      ? S.invalidDate
      : null;
}

Widget _input(
  String label,
  TextEditingController controller, {
  String? Function(String?)? validate,
  bool secret = false,
  bool readOnly = false,
  bool enabled = true,
  FocusNode? focus,
  VoidCallback? submit,
  int? maxLength,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 16),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label),
      const SizedBox(height: 8),
      TextFormField(
        key: ValueKey(label),
        controller: controller,
        focusNode: focus,
        keyboardType: secret
            ? TextInputType.number
            : (label == S.openingAmount || label == S.openingPolicy
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : TextInputType.text),
        obscureText: secret,
        readOnly: readOnly,
        enabled: enabled,
        enableSuggestions: false,
        autocorrect: false,
        enableIMEPersonalizedLearning: false,
        maxLength: maxLength,
        decoration: const InputDecoration(counterText: '', errorMaxLines: 3),
        validator: validate ?? _required,
        onFieldSubmitted: (_) => submit?.call(),
        textInputAction: submit == null
            ? TextInputAction.next
            : TextInputAction.done,
      ),
    ],
  ),
);
Widget _feedback(AccessState state, BuildContext context) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    if (state.error != null)
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Semantics(
          liveRegion: true,
          child: Text(
            S.message(state.error!),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ),
    if (state.notice != null)
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Semantics(
          liveRegion: true,
          child: Text(S.message(state.notice!)),
        ),
      ),
  ],
);

class AccountSetupView extends StatefulWidget {
  final AccessState state;
  const AccountSetupView({super.key, required this.state});
  @override
  State<AccountSetupView> createState() => _AccountSetupViewState();
}

class _AccountSetupViewState extends State<AccountSetupView> {
  final _limit = TextEditingController(), _reason = TextEditingController();
  final _limitFocus = FocusNode(), _reasonFocus = FocusNode();
  final _limitForm = GlobalKey<FormState>(),
      _cancelForm = GlobalKey<FormState>();
  SetupAccount? _selected;
  bool _editing = false;
  bool _editingLimit = false;
  @override
  void dispose() {
    _limit.dispose();
    _reason.dispose();
    _limitFocus.dispose();
    _reasonFocus.dispose();
    super.dispose();
  }

  Future<void> _saveLimit() async {
    if (!widget.state.busy && _limitForm.currentState!.validate()) {
      final access = context.read<AccessCubit>();
      await access.reviewOpeningLimit(_limit.text);
      if (mounted &&
          access.state.error == null &&
          access.state.openings?.maximumPaisa != null) {
        setState(() => _editingLimit = false);
      }
    } else if (!widget.state.busy) {
      _limitFocus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state, overview = widget.state.openings!;
    final access = context.read<AccessCubit>();
    final blocked =
        state.busy || overview.pendingOtherAdmin || overview.pending != null;
    if (_editing)
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _feedback(state, context),
          _OpeningEditor(
            key: ValueKey(_selected?.id ?? 'new'),
            state: state,
            account: _selected,
          ),
          TextButton(
            onPressed: state.busy
                ? null
                : () => setState(() => _editing = false),
            child: const Text(S.backAccounts),
          ),
        ],
      );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(S.accounts, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        const Text(S.recordedBalanceNote),
        const SizedBox(height: 12),
        _feedback(state, context),
        if (overview.pendingOtherAdmin)
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: Text(S.pendingOtherAdmin),
          ),
        if (overview.pending != null) ...[
          const Text(S.pendingOpening),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: state.busy ? null : access.resumeOpening,
            child: const Text(S.resumeOpening),
          ),
          const SizedBox(height: 16),
          Form(
            key: _cancelForm,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _input(
                  S.discardReason,
                  _reason,
                  focus: _reasonFocus,
                  enabled: !state.busy,
                  maxLength: 1000,
                ),
                OutlinedButton(
                  onPressed: state.busy
                      ? null
                      : () {
                          if (_cancelForm.currentState!.validate())
                            access.cancelOpening(_reason.text);
                          else
                            _reasonFocus.requestFocus();
                        },
                  child: const Text(S.discardPending),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columnSpacing: 20,
            horizontalMargin: 8,
            headingRowHeight: 48,
            dataRowMinHeight: 48,
            dataRowMaxHeight: 64,
            columns: const [
              DataColumn(label: Text(S.account)),
              DataColumn(label: Text(S.type)),
              DataColumn(label: Text(S.openingBalance), numeric: true),
              DataColumn(label: Text(S.expected), numeric: true),
              DataColumn(label: Text(S.receiving)),
              DataColumn(label: Text(S.cutover)),
            ],
            rows: [
              for (final account in overview.accounts)
                DataRow(
                  cells: [
                    DataCell(
                      SizedBox(
                        width: 170,
                        child: Text(
                          account.name,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    DataCell(Text(S.accountType(account.kind))),
                    DataCell(
                      Text(
                        account.openingPaisa == null
                            ? S.needsOpening
                            : formatMoney(account.openingPaisa!),
                      ),
                    ),
                    DataCell(
                      Text(
                        account.openingPaisa == null
                            ? S.needsOpening
                            : formatMoney(account.expectedPaisa),
                      ),
                    ),
                    DataCell(Text(account.receiveEnabled ? S.on : S.off)),
                    DataCell(
                      account.openingPaisa == null
                          ? TextButton(
                              onPressed:
                                  blocked || overview.maximumPaisa == null
                                  ? null
                                  : () {
                                      setState(() {
                                        _selected = account;
                                        _editing = true;
                                      });
                                    },
                              child: const Text(S.reviewOpening),
                            )
                          : Text(account.openingDate ?? ''),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (overview.maximumPaisa != null)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            children: [
              Text(
                '${S.openingPolicy}: ${formatMoney(overview.maximumPaisa!)}',
              ),
              if (!overview.pendingOtherAdmin)
                TextButton(
                  onPressed: state.busy
                      ? null
                      : () => setState(() {
                          _limit.text = formatMoney(
                            overview.maximumPaisa!,
                          ).replaceAll(',', '');
                          _editingLimit = true;
                        }),
                  child: const Text(S.changeLimit),
                ),
            ],
          ),
        if (!overview.pendingOtherAdmin &&
            (overview.maximumPaisa == null || _editingLimit))
          Form(
            key: _limitForm,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(S.openingPolicyHelp),
                const SizedBox(height: 8),
                _input(
                  S.openingPolicy,
                  _limit,
                  focus: _limitFocus,
                  validate: _moneyError,
                  enabled: !state.busy,
                  submit: _saveLimit,
                ),
                if (overview.maximumPaisa == null)
                  FilledButton(
                    onPressed: state.busy ? null : _saveLimit,
                    child: const Text(S.reviewLimit),
                  )
                else
                  OutlinedButton(
                    onPressed: state.busy ? null : _saveLimit,
                    child: const Text(S.reviewLimit),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        if (overview.maximumPaisa != null &&
            overview.pending == null &&
            !overview.pendingOtherAdmin)
          FilledButton(
            onPressed: blocked || overview.maximumPaisa == null
                ? null
                : () {
                    setState(() {
                      _selected = null;
                      _editing = true;
                    });
                  },
            child: const Text(S.addAccount),
          ),
        const SizedBox(height: 12),
        const Text(S.dedicatedAccountNote),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          children: [
            TextButton(
              onPressed: state.busy ? null : access.openAccounts,
              child: const Text(S.refresh),
            ),
            TextButton(
              onPressed: state.busy ? null : access.showWorkspace,
              child: const Text(S.backWorkspace),
            ),
          ],
        ),
      ],
    );
  }
}

class _OpeningEditor extends StatefulWidget {
  final AccessState state;
  final SetupAccount? account;
  const _OpeningEditor({super.key, required this.state, this.account});
  @override
  State<_OpeningEditor> createState() => _OpeningEditorState();
}

class _OpeningEditorState extends State<_OpeningEditor> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _provider = TextEditingController();
  final _amount = TextEditingController(),
      _date = TextEditingController(),
      _note = TextEditingController();
  String _kind = 'bank';
  bool _receiving = true;
  late final _nodes = {
    for (final c in [_name, _provider, _amount, _date, _note]) c: FocusNode(),
  };
  @override
  void initState() {
    super.initState();
    final account = widget.account;
    if (account != null) {
      _name.text = account.name;
      _provider.text = account.provider ?? '';
      _kind = account.kind;
      _receiving = account.receiveEnabled;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _provider, _amount, _date, _note]) c.dispose();
    for (final node in _nodes.values) node.dispose();
    super.dispose();
  }

  Future<void> _review() async {
    if (widget.state.busy) return;
    if (!_form.currentState!.validate()) {
      final errors = [
        (_name, _required(_name.text)),
        if (_kind != 'cash') (_provider, _required(_provider.text)),
        (_amount, _moneyError(_amount.text)),
        (_date, _dateError(_date.text)),
        (_note, _required(_note.text)),
      ];
      final node = _nodes[errors.firstWhere((e) => e.$2 != null).$1]!;
      node.requestFocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && node.context != null)
          Scrollable.ensureVisible(node.context!, alignment: 0.3);
      });
      return;
    }
    await context.read<AccessCubit>().prepareOpening(
      account: widget.account,
      name: _name.text,
      kind: _kind,
      provider: _provider.text,
      receiveEnabled: _receiving,
      amount: _amount.text,
      date: _date.text,
      note: _note.text,
    );
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(S.reviewOpening, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 20),
        _input(
          S.accountName,
          _name,
          focus: _nodes[_name],
          enabled: !widget.state.busy,
          readOnly: widget.account != null,
          maxLength: 160,
        ),
        if (widget.account == null) ...[
          const Text(S.type),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            key: const ValueKey('account-kind'),
            initialValue: _kind,
            items: const [
              DropdownMenuItem(value: 'bank', child: Text(S.bank)),
              DropdownMenuItem(value: 'wallet', child: Text(S.wallet)),
            ],
            onChanged: widget.state.busy
                ? null
                : (v) => setState(() => _kind = v!),
          ),
          const SizedBox(height: 16),
        ] else
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(S.accountType(_kind)),
          ),
        if (_kind != 'cash')
          _input(
            S.provider,
            _provider,
            focus: _nodes[_provider],
            enabled: !widget.state.busy,
            maxLength: 80,
          ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text(S.acceptPayments),
          value: _receiving,
          onChanged: widget.state.busy || widget.account != null
              ? null
              : (v) => setState(() => _receiving = v!),
        ),
        const SizedBox(height: 16),
        _input(
          S.openingAmount,
          _amount,
          focus: _nodes[_amount],
          enabled: !widget.state.busy,
          validate: _moneyError,
        ),
        _input(
          S.openingDate,
          _date,
          focus: _nodes[_date],
          enabled: !widget.state.busy,
          validate: _dateError,
        ),
        _input(
          S.openingNote,
          _note,
          focus: _nodes[_note],
          enabled: !widget.state.busy,
          maxLength: 1000,
          submit: _review,
        ),
        FilledButton(
          onPressed: widget.state.busy ? null : _review,
          child: const Text(S.reviewOpening),
        ),
      ],
    ),
  );
}

class AccountOpeningReview extends StatefulWidget {
  final AccessState state;
  const AccountOpeningReview({super.key, required this.state});
  @override
  State<AccountOpeningReview> createState() => _AccountOpeningReviewState();
}

class _AccountOpeningReviewState extends State<AccountOpeningReview> {
  final _form = GlobalKey<FormState>(), _pin = TextEditingController();
  final _pinFocus = FocusNode();
  @override
  void dispose() {
    _pin.clear();
    _pin.dispose();
    _pinFocus.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    if (widget.state.busy) return;
    if (!_form.currentState!.validate()) {
      _pinFocus.requestFocus();
      return;
    }
    final pin = _pin.text;
    _pin.clear();
    await context.read<AccessCubit>().postOpening(pin);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state, draft = widget.state.openingDraft!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          S.openingReviewTitle,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        const Text(S.openingReviewHelp),
        const SizedBox(height: 24),
        _feedback(state, context),
        for (final entry in [
          (S.accountName, draft.name),
          (S.type, S.accountType(draft.kind)),
          if (draft.provider.isNotEmpty) (S.provider, draft.provider),
          (S.openingAmount, formatMoney(draft.amountPaisa)),
          (S.openingDate, draft.date),
          (S.openingNote, draft.note),
          (S.receiving, draft.receiveEnabled ? S.on : S.off),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(entry.$1)),
                const SizedBox(width: 16),
                Expanded(child: Text(entry.$2, textAlign: TextAlign.end)),
              ],
            ),
          ),
        const SizedBox(height: 16),
        Form(
          key: _form,
          child: _input(
            S.pin,
            _pin,
            focus: _pinFocus,
            secret: true,
            enabled: !state.busy,
            maxLength: 12,
            validate: (v) =>
                RegExp(r'^\d{6,12}$').hasMatch(v ?? '') ? null : S.invalidPin,
            submit: _post,
          ),
        ),
        FilledButton(
          onPressed: state.busy ? null : _post,
          child: Text(state.busy ? S.working : S.saveOpening),
        ),
        TextButton(
          onPressed: state.busy
              ? null
              : context.read<AccessCubit>().openAccounts,
          child: const Text(S.backAccounts),
        ),
      ],
    );
  }
}
