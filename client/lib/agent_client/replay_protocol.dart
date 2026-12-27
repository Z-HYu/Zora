/// The validated outcome of one Replay V2 page for a single run.
///
/// The coordinator correlates scope, run and command IDs before parsing.
/// A successful final receipt confirms only the requested snapshot. Events
/// arriving beyond that boundary may still require independent gap recovery.
final class ReplayReceipt {
  const ReplayReceipt._({this.errorCode, this.nextFromSeq, this.throughSeq});

  static const _invalid = ReplayReceipt._(errorCode: 'INVALID_REPLAY_RECEIPT');
  // The Bun Runtime accepts only JavaScript safe integers as replay cursors.
  static const _maxCursor = 9007199254740991;

  /// Maximum number of distinct sequence positions in one Runtime page.
  static const maxPageSize = 1000;

  /// Runtime error or local validation failure, null on success.
  final String? errorCode;

  /// First sequence to request on a successful, non-final page only.
  final int? nextFromSeq;

  /// Inclusive snapshot boundary shared by all successful pages.
  final int? throughSeq;

  /// Validates a receipt against the request's inclusive [fromSeq] and fixed
  /// [throughSeq]. A null boundary means the first page chooses the watermark.
  ///
  /// [nextSeq] is the first event missing from the local contiguous prefix.
  /// Live events may advance it beyond the receipt. Only [replaySequences]
  /// received for this command can confirm the returned range.
  factory ReplayReceipt.parse(
    Map payload, {
    required int fromSeq,
    required int? throughSeq,
    required int nextSeq,
    required Set<int> replaySequences,
  }) {
    if (payload case {'ok': false, 'error': {'code': String code}}) {
      return code.trim().isEmpty ? _invalid : ReplayReceipt._(errorCode: code);
    }
    if (payload case {
      'ok': true,
      'from_seq': int start,
      'through_seq': int end,
      'high_watermark': int high,
      'returned_count': int count,
      'last_returned_seq': final last,
      'next_from_seq': int next,
      'has_more': bool more,
    }) {
      if (payload.containsKey('error') ||
          start != fromSeq ||
          start < 1 ||
          start > _maxCursor ||
          nextSeq < 1 ||
          nextSeq > _maxCursor ||
          end != (throughSeq ?? high) ||
          end < 0 ||
          end > high ||
          high > _maxCursor ||
          count < 0 ||
          count > maxPageSize ||
          next != start + count ||
          next > _maxCursor ||
          next > end + 1 ||
          more != (next <= end)) {
        return _invalid;
      }
      if (count == 0) {
        // Only an empty history or a caught-up initial request can be empty.
        if (last != null || more || (throughSeq != null && high != 0)) {
          return _invalid;
        }
      } else if (last is! int || last != next - 1) {
        return _invalid;
      }
      if (nextSeq < next) {
        return const ReplayReceipt._(errorCode: 'HISTORY_GAP');
      }
      if (replaySequences.length != count ||
          replaySequences.any((seq) => seq < start || seq >= next)) {
        return _invalid;
      }
      return ReplayReceipt._(throughSeq: end, nextFromSeq: more ? next : null);
    }
    return _invalid;
  }
}
