import 'package:flutter_test/flutter_test.dart';
import 'package:mam/core/calculator.dart';
import 'package:mam/models/bill_models.dart';

void main() {
  group('UpfrontEntry & Participant backward compatibility', () {
    test('legacy JSON with only paidUpfront preserves total and effective entries', () {
      final p = Participant.fromJson({
        'id': 'p_1',
        'name': 'Minh',
        'paidUpfront': 250000,
      });

      expect(p.paidUpfront, 250000);
      expect(p.upfrontEntries, isEmpty);
      expect(p.effectiveUpfrontEntries.length, 1);
      expect(p.effectiveUpfrontEntries.single.amount, 250000);
      expect(p.effectiveUpfrontEntries.single.note, '');
    });

    test('JSON with upfrontEntries auto-sums paidUpfront and filters non-positive amounts', () {
      final p = Participant.fromJson({
        'id': 'p_2',
        'name': 'Lan',
        'paidUpfront': 999, // stale value should be overridden by entry sum
        'upfrontEntries': [
          {'amount': 120000, 'note': '  Drinks  '},
          {'amount': 0, 'note': 'Ignored'},
          {'amount': -5000, 'note': 'Negative'},
          {'amount': 80000},
        ],
      });

      expect(p.upfrontEntries.length, 2);
      expect(p.upfrontEntries[0].amount, 120000);
      expect(p.upfrontEntries[0].note, 'Drinks');
      expect(p.upfrontEntries[1].amount, 80000);
      expect(p.upfrontEntries[1].note, '');
      expect(p.paidUpfront, 200000);

      final encoded = p.toJson();
      expect(encoded['paidUpfront'], 200000);
      expect((encoded['upfrontEntries'] as List).length, 2);
      final roundTrip = Participant.fromJson(encoded);
      expect(roundTrip.paidUpfront, 200000);
      expect(roundTrip.upfrontEntries.length, 2);
      expect(roundTrip.upfrontEntries[0].note, 'Drinks');
    });

    test('copyWith(upfrontEntries) updates paidUpfront and omits empty keys in JSON', () {
      const base = Participant(id: 'p_1', name: 'Me', isHost: true, paid: true);
      final withEntries = base.copyWith(
        upfrontEntries: const [
          UpfrontEntry(amount: 150000, note: 'Hotpot'),
          UpfrontEntry(amount: 50000, note: 'Grab'),
        ],
      );
      expect(withEntries.paidUpfront, 200000);
      expect(withEntries.upfrontEntries.length, 2);

      final cleared = withEntries.copyWith(upfrontEntries: const []);
      expect(cleared.paidUpfront, 0);
      expect(cleared.upfrontEntries, isEmpty);
      expect(cleared.toJson().containsKey('paidUpfront'), isFalse);
      expect(cleared.toJson().containsKey('upfrontEntries'), isFalse);
    });

    test('BillCalculator settles multi-entry upfront participants accurately', () {
      final host = const Participant(
        id: 'h',
        name: 'Me',
        isHost: true,
        paid: true,
      );
      final minh = const Participant(id: 'm', name: 'Minh').copyWith(
        upfrontEntries: const [
          UpfrontEntry(amount: 200000, note: 'Drinks'),
          UpfrontEntry(amount: 100000, note: 'Ice'),
        ],
      );
      const lan = Participant(id: 'l', name: 'Lan');

      final payload = BillPayload(
        participants: [host, minh, lan],
        items: const [
          BillItem(
            id: 'i1',
            name: 'Dinner',
            lineTotal: 600000,
            shares: {'h': 1, 'm': 1, 'l': 1},
          ),
        ],
      );

      final calc = BillCalculator.calculate(payload);
      expect(calc.hasMultiPayer, isTrue);
      expect(calc.totalPaidUpfront, 300000);
      // Share = 200k each; Minh paid 300k => net -100k (refund); Lan paid 0 => net +200k (collect).
      expect(calc.hostCollectTotal, 200000);
      expect(calc.hostRefundTotal, 100000);
    });
  });
}
