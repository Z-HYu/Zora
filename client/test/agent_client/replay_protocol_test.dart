import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/replay_protocol.dart';

void main() {
  const page = <String, Object?>{
    'command_id': 'request',
    'run_id': 'run',
    'ok': true,
    'from_seq': 3,
    'through_seq': 7,
    'high_watermark': 7,
    'returned_count': 2,
    'last_returned_seq': 4,
    'next_from_seq': 5,
    'has_more': true,
  };

  ReplayReceipt parse(
    Map payload, {
    int from = 3,
    int? through,
    int next = 5,
    Set<int> sequences = const {3, 4},
  }) => ReplayReceipt.parse(
    payload,
    fromSeq: from,
    throughSeq: through,
    nextSeq: next,
    replaySequences: sequences,
  );

  test(
    'live events may advance past a page without moving its next request',
    () {
      final first = parse(page, next: 8);
      expect(first.errorCode, isNull);
      expect(first.nextFromSeq, 5);
      expect(first.throughSeq, 7);

      final last = parse(
        {
          ...page,
          'from_seq': 5,
          'high_watermark': 12,
          'returned_count': 3,
          'last_returned_seq': 7,
          'next_from_seq': 8,
          'has_more': false,
        },
        from: 5,
        through: 7,
        next: 8,
        sequences: {5, 6, 7},
      );
      expect(last.errorCode, isNull);
      expect(last.nextFromSeq, isNull);
      expect(last.throughSeq, 7);
    },
  );

  test('empty history and an already caught-up cursor are final', () {
    for (final watermark in [0, 6]) {
      final cursor = watermark + 1;
      final receipt = parse(
        {
          ...page,
          'from_seq': cursor,
          'through_seq': watermark,
          'high_watermark': watermark,
          'returned_count': 0,
          'last_returned_seq': null,
          'next_from_seq': cursor,
          'has_more': false,
        },
        from: cursor,
        next: cursor,
        sequences: {},
      );
      expect(receipt.errorCode, isNull);
      expect(receipt.throughSeq, watermark);
      expect(receipt.nextFromSeq, isNull);
    }
  });

  test(
    'a success cannot confirm events missing from the contiguous prefix',
    () {
      for (final more in [true, false]) {
        final receipt = parse({
          ...page,
          'high_watermark': more ? 7 : 4,
          'through_seq': more ? 7 : 4,
          'has_more': more,
        }, next: 4);
        expect(receipt.errorCode, 'HISTORY_GAP');
        expect(receipt.nextFromSeq, isNull);
      }
    },
  );

  test('a matching count cannot confirm different replay positions', () {
    for (final sequences in [
      {2, 3},
      {3, 5},
    ]) {
      final receipt = parse(page, next: 6, sequences: sequences);
      expect(receipt.errorCode, 'INVALID_REPLAY_RECEIPT');
      expect(receipt.nextFromSeq, isNull);
    }
  });

  test('first and subsequent pages must honor the snapshot boundary', () {
    expect(parse({...page, 'high_watermark': 8}).errorCode, isNotNull);
    expect(parse(page, through: 6).errorCode, isNotNull);
    expect(
      parse({...page, 'high_watermark': 6}, through: 7).errorCode,
      isNotNull,
    );
    expect(parse({...page, 'high_watermark': 8}, through: 7).errorCode, isNull);
  });

  test('page size and cursors respect Runtime limits', () {
    for (final count in [1000, 1001]) {
      final end = 2 + count;
      final receipt = parse(
        {
          ...page,
          'through_seq': end,
          'high_watermark': end,
          'returned_count': count,
          'last_returned_seq': end,
          'next_from_seq': end + 1,
          'has_more': false,
        },
        next: end + 1,
        sequences: {for (var i = 3; i <= end; i++) i},
      );
      expect(receipt.errorCode, count == 1000 ? isNull : isNotNull);
    }
    for (final cursor in [0, 9007199254740992]) {
      expect(parse(page, next: cursor).errorCode, 'INVALID_REPLAY_RECEIPT');
    }
  });

  test('missing fields and malformed successful pages fail closed', () {
    for (final malformed in [
      for (final key in page.keys.where((key) => !key.endsWith('_id')))
        {...page}..remove(key),
      {...page, 'from_seq': 2},
      {...page, 'from_seq': 3.0},
      {...page, 'has_more': false},
      {...page, 'has_more': 'true'},
      {...page, 'returned_count': '2'},
      {...page, 'returned_count': -1},
      {...page, 'last_returned_seq': 5},
      {...page, 'last_returned_seq': 4.0},
      {...page, 'next_from_seq': 3},
      {
        ...page,
        'error': {'code': 'HISTORY_GAP'},
      },
      {...page, 'through_seq': 3, 'high_watermark': 3, 'has_more': false},
      {
        ...page,
        'high_watermark': 9007199254740992,
        'through_seq': 9007199254740992,
      },
      {
        ...page,
        'returned_count': 0,
        'last_returned_seq': null,
        'next_from_seq': 3,
        'has_more': false,
      },
    ]) {
      final receipt = parse(malformed);
      expect(receipt.errorCode, 'INVALID_REPLAY_RECEIPT', reason: '$malformed');
      expect(receipt.nextFromSeq, isNull);
    }
  });

  test(
    'invalid cursor ranges and missing nullable last sequence fail closed',
    () {
      final empty = {
        ...page,
        'through_seq': 2,
        'high_watermark': 2,
        'returned_count': 0,
        'last_returned_seq': null,
        'next_from_seq': 3,
        'has_more': false,
      };
      expect(
        parse({...empty}..remove('last_returned_seq')).errorCode,
        isNotNull,
      );
      expect(parse(empty, through: 2).errorCode, isNotNull);
      expect(
        parse({...empty, 'through_seq': 1, 'high_watermark': 1}).errorCode,
        isNotNull,
      );
      expect(parse({...page, 'from_seq': 0}, from: 0).errorCode, isNotNull);
    },
  );

  test('failure receipts preserve Runtime codes and never advance a page', () {
    for (final code in ['RUN_NOT_FOUND', 'FORBIDDEN', 'HISTORY_GAP']) {
      final receipt = parse({
        ...page,
        'ok': false,
        'error': {'code': code},
      });
      expect(receipt.errorCode, code);
      expect(receipt.nextFromSeq, isNull);
    }
    for (final error in [
      null,
      3,
      {},
      {'code': false},
      {'code': ''},
    ]) {
      expect(
        parse({'ok': false, 'error': error}).errorCode,
        'INVALID_REPLAY_RECEIPT',
      );
    }
  });
}
