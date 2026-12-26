import 'package:material_ui/material_ui.dart';

import '../core/amount_input_formatter.dart';
import '../core/currency.dart';
import '../core/formatters.dart';
import '../l10n/mam_strings.dart';
import '../models/bill_models.dart';
import '../theme/mam_theme.dart';

/// Live summary banner for upfront payments.
///
/// When [billTotal] is provided (e.g. in SplitAssign), displays 3 states:
/// - `< billTotal`: neutral info explaining Host covers the remaining amount.
/// - `== billTotal`: success mint badge (`Matched`).
/// - `> billTotal`: danger warning (`Over` + check amounts/items).
///
/// When [billTotal] is null (e.g. in QuickEqual multi-payer), displays the
/// running total derived from upfront entries.
class UpfrontSummaryBanner extends StatelessWidget {
  const UpfrontSummaryBanner({
    super.key,
    required this.totalUpfront,
    required this.currency,
    this.billTotal,
    this.hostName,
  });

  final int totalUpfront;
  final CurrencySpec currency;
  final int? billTotal;
  final String? hostName;

  @override
  Widget build(BuildContext context) {
    final p = context.mam;
    final s = context.s;

    if (billTotal == null) {
      return Container(
        key: const ValueKey('upfront_summary_banner'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: p.primarySoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                s.totalPaidUpfrontLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: p.primary,
                ),
              ),
            ),
            Text(
              formatMoney(totalUpfront, currency: currency),
              style: kTabularStyle.copyWith(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: p.primary,
              ),
            ),
          ],
        ),
      );
    }

    final total = billTotal!;
    final diff = totalUpfront - total;
    final paidStr = formatMoney(totalUpfront, currency: currency);
    final totalStr = formatMoney(total, currency: currency);

    final Color bg;
    final Color fg;
    final String pillText;
    final String? subtext;

    if (diff == 0) {
      bg = p.successSoft;
      fg = p.success;
      pillText = s.upfrontMatched;
      subtext = null;
    } else if (diff > 0) {
      bg = p.dangerSoft;
      fg = p.danger;
      pillText = s.upfrontOverBadge(formatMoney(diff, currency: currency));
      subtext = s.upfrontOverWarning;
    } else {
      bg = p.primarySoft;
      fg = p.primary;
      pillText =
          s.upfrontRemainingBadge(formatMoney(-diff, currency: currency));
      subtext = s.upfrontHostCoversRemaining(
        (hostName != null && hostName!.trim().isNotEmpty)
            ? hostName!.trim()
            : s.host,
      );
    }

    return Container(
      key: const ValueKey('upfront_summary_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  s.upfrontPaidOfTotal(paidStr, totalStr),
                  style: kTabularStyle.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  pillText,
                  style: kTabularStyle.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
          if (subtext != null) ...[
            const SizedBox(height: 4),
            Text(
              subtext,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: fg.withValues(alpha: 0.92),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Chip-stack + inline quick-add composer for multi-entry upfront payments
/// (Variant B). Shared by `SplitAssignScreen` and `QuickEqualScreen`.
class UpfrontChipStackEditor extends StatefulWidget {
  const UpfrontChipStackEditor({
    super.key,
    required this.participants,
    required this.entriesByPerson,
    required this.currency,
    required this.inputFormat,
    required this.onEntriesChanged,
    this.onTapParticipant,
    this.onRemoveParticipant,
  });

  final List<Participant> participants;
  final Map<String, List<UpfrontEntry>> entriesByPerson;
  final CurrencySpec currency;
  final AmountInputFormat inputFormat;
  final void Function(String participantId, List<UpfrontEntry> entries)
      onEntriesChanged;
  final void Function(int index)? onTapParticipant;
  final void Function(int index)? onRemoveParticipant;

  @override
  State<UpfrontChipStackEditor> createState() => UpfrontChipStackEditorState();
}

class UpfrontChipStackEditorState extends State<UpfrontChipStackEditor> {
  String? _editingPersonId;
  int? _editingIndex; // null => adding new entry
  final TextEditingController _noteCtrl = TextEditingController();
  final TextEditingController _amountCtrl = TextEditingController();
  final FocusNode _amountFocus = FocusNode();

  @override
  void dispose() {
    _noteCtrl.dispose();
    _amountCtrl.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  /// If a composer is open with a positive amount, commits it silently so
  /// tapping Apply / Submit doesn't lose an unsaved draft.
  bool commitPendingDraft() {
    final pid = _editingPersonId;
    if (pid == null) return false;
    final amount = parseAmountInput(_amountCtrl.text);
    if (amount <= 0) {
      _closeComposer();
      return false;
    }
    _commitDraft(pid, amount, _noteCtrl.text.trim());
    return true;
  }

  void _openComposer(String participantId, {int? entryIndex}) {
    final entries = widget.entriesByPerson[participantId] ?? const [];
    if (entryIndex != null && entryIndex >= 0 && entryIndex < entries.length) {
      final entry = entries[entryIndex];
      _noteCtrl.text = entry.note;
      _amountCtrl.text = formatAmountForInput(
        entry.amount,
        currency: widget.currency,
        format: widget.inputFormat,
      );
    } else {
      _noteCtrl.clear();
      _amountCtrl.clear();
    }
    setState(() {
      _editingPersonId = participantId;
      _editingIndex = entryIndex;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _amountFocus.requestFocus();
    });
  }

  void _closeComposer() {
    setState(() {
      _editingPersonId = null;
      _editingIndex = null;
    });
  }

  void _addPreset(int delta) {
    final current = parseAmountInput(_amountCtrl.text);
    final next = current + delta;
    _amountCtrl.text = formatAmountForInput(
      next,
      currency: widget.currency,
      format: widget.inputFormat,
    );
    _amountCtrl.selection = TextSelection.collapsed(
      offset: _amountCtrl.text.length,
    );
  }

  void _saveComposer() {
    final pid = _editingPersonId;
    if (pid == null) return;
    final amount = parseAmountInput(_amountCtrl.text);
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.s.enterPositiveEntryAmount)),
      );
      return;
    }
    _commitDraft(pid, amount, _noteCtrl.text.trim());
  }

  void _commitDraft(String participantId, int amount, String note) {
    final current =
        List<UpfrontEntry>.from(widget.entriesByPerson[participantId] ?? const []);
    final entry = UpfrontEntry(amount: amount, note: note);
    final idx = _editingIndex;
    if (idx != null && idx >= 0 && idx < current.length) {
      current[idx] = entry;
    } else {
      current.add(entry);
    }
    widget.onEntriesChanged(participantId, current);
    _closeComposer();
  }

  void _deleteEntry(String participantId, int index) {
    final current =
        List<UpfrontEntry>.from(widget.entriesByPerson[participantId] ?? const []);
    if (index < 0 || index >= current.length) return;
    current.removeAt(index);
    widget.onEntriesChanged(participantId, current);
    if (_editingPersonId == participantId) {
      if (_editingIndex == index) {
        _closeComposer();
      } else if (_editingIndex != null && _editingIndex! > index) {
        setState(() {
          _editingIndex = _editingIndex! - 1;
        });
      }
    }
  }

  List<(int, String)> _presetOptions() {
    final c = widget.currency;
    if (c.code == 'VND') {
      return const [
        (50000, '+50k'),
        (100000, '+100k'),
        (200000, '+200k'),
      ];
    }
    final picks = c.quickPresets.take(3).toList();
    return [
      for (final amt in picks)
        (amt, '+${formatMoney(amt, currency: c)}'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = context.mam;
    final s = context.s;
    final currency = widget.currency;
    final formatter = AmountTextInputFormatter(
      currency: currency,
      format: widget.inputFormat,
    );
    final zeroHint = currency.decimalDigits > 0 ? '0.00' : '0';
    final presets = _presetOptions();

    return Column(
      children: [
        for (var i = 0; i < widget.participants.length; i++) ...[
          _buildPersonCard(
            context: context,
            index: i,
            person: widget.participants[i],
            entries:
                widget.entriesByPerson[widget.participants[i].id] ?? const [],
            p: p,
            s: s,
            currency: currency,
            formatter: formatter,
            zeroHint: zeroHint,
            presets: presets,
          ),
          if (i < widget.participants.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildPersonCard({
    required BuildContext context,
    required int index,
    required Participant person,
    required List<UpfrontEntry> entries,
    required MamPalette p,
    required MamStrings s,
    required CurrencySpec currency,
    required AmountTextInputFormatter formatter,
    required String zeroHint,
    required List<(int, String)> presets,
  }) {
    final total = entries.fold<int>(0, (sum, e) => sum + e.amount);
    final isEditingThis = _editingPersonId == person.id;

    final nameWidget = Row(
      children: [
        CircleAvatar(
          backgroundColor: p.participantColor(index),
          radius: 5.5,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            person.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: person.isHost ? FontWeight.w700 : FontWeight.w600,
              color: person.isHost ? p.primary : p.ink,
            ),
          ),
        ),
        if (person.isHost) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: p.primarySoft,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              s.host,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: p.primary,
              ),
            ),
          ),
        ],
      ],
    );

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isEditingThis
              ? p.primary.withValues(alpha: 0.45)
              : p.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: widget.onTapParticipant != null
                    ? InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => widget.onTapParticipant!(index),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: nameWidget,
                        ),
                      )
                    : nameWidget,
              ),
              const SizedBox(width: 8),
              Text(
                formatMoney(total, currency: currency),
                style: kTabularStyle.copyWith(
                  fontSize: 14.5,
                  fontWeight: total > 0 ? FontWeight.w800 : FontWeight.w600,
                  color: total > 0
                      ? p.ink
                      : p.muted.withValues(alpha: 0.6),
                ),
              ),
              if (widget.onRemoveParticipant != null &&
                  widget.participants.length > 1) ...[
                const SizedBox(width: 2),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  onPressed: () => widget.onRemoveParticipant!(index),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: p.muted,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (var j = 0; j < entries.length; j++)
                _buildEntryChip(
                  personId: person.id,
                  entryIndex: j,
                  entry: entries[j],
                  isEditing: isEditingThis && _editingIndex == j,
                  p: p,
                  currency: currency,
                ),
              InkWell(
                key: ValueKey('upfront_add_${person.id}'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => _openComposer(person.id),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: p.primarySoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: p.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    s.addUpfrontEntryBtn,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: p.primary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (isEditingThis) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: p.ground,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.primary.withValues(alpha: 0.3)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('upfront_composer_note'),
                          controller: _noteCtrl,
                          textInputAction: TextInputAction.next,
                          style: const TextStyle(fontSize: 13),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 9,
                            ),
                            hintText: s.upfrontNoteOptionalHint,
                          ),
                          onSubmitted: (_) => _saveComposer(),
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 124,
                        child: TextField(
                          key: const ValueKey('upfront_composer_amount'),
                          controller: _amountCtrl,
                          focusNode: _amountFocus,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          inputFormatters: [formatter],
                          textAlign: TextAlign.right,
                          style: kTabularStyle.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 9,
                            ),
                            hintText: zeroHint,
                            hintStyle: kTabularStyle.copyWith(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: p.muted.withValues(alpha: 0.35),
                            ),
                            prefixText: currency.symbolBefore
                                ? '${currency.symbol} '
                                : null,
                            suffixText: currency.symbolBefore
                                ? null
                                : currency.symbol,
                          ),
                          onSubmitted: (_) => _saveComposer(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 5,
                          runSpacing: 5,
                          children: [
                            for (final preset in presets)
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => _addPreset(preset.$1),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.surface,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: p.border),
                                  ),
                                  child: Text(
                                    preset.$2,
                                    style: kTabularStyle.copyWith(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: p.muted,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      TextButton(
                        key: const ValueKey('upfront_composer_cancel'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 32),
                          foregroundColor: p.muted,
                        ),
                        onPressed: _closeComposer,
                        child: Text(
                          s.cancel,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      FilledButton(
                        key: const ValueKey('upfront_composer_save'),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          minimumSize: const Size(0, 32),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: _saveComposer,
                        child: Text(s.save),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEntryChip({
    required String personId,
    required int entryIndex,
    required UpfrontEntry entry,
    required bool isEditing,
    required MamPalette p,
    required CurrencySpec currency,
  }) {
    return InkWell(
      key: ValueKey('upfront_chip_${personId}_$entryIndex'),
      borderRadius: BorderRadius.circular(10),
      onTap: () => _openComposer(personId, entryIndex: entryIndex),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 5, 4, 5),
        decoration: BoxDecoration(
          color: isEditing ? p.primarySoft : p.surfaceSubtle,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isEditing ? p.primary : p.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (entry.note.isNotEmpty) ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Text(
                  '${entry.note} · ',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: p.muted,
                  ),
                ),
              ),
            ],
            Text(
              formatMoney(entry.amount, currency: currency),
              style: kTabularStyle.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
            const SizedBox(width: 2),
            GestureDetector(
              key: ValueKey('upfront_del_${personId}_$entryIndex'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _deleteEntry(personId, entryIndex),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                child: Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: p.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
