import 'package:buzz/features/channels/workflow_approval_card.dart';
import 'package:flutter_test/flutter_test.dart';

const _token =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _definition =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const _trigger =
    'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc';
const _owner =
    'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd';
const _approver =
    'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee';

List<List<String>> validTags({String expires = '2030-01-01T00:00:00Z'}) => [
  ['d', _token],
  ['h', '11111111-1111-4111-8111-111111111111'],
  ['workflow', '22222222-2222-4222-8222-222222222222'],
  ['run', '33333333-3333-4333-8333-333333333333'],
  ['step', 'confirm_delivery'],
  ['definition', _definition],
  ['trigger', _trigger],
  ['owner', _owner],
  ['p', _approver],
  ['expires', expires],
];

void main() {
  group('parseWorkflowApprovalRequest', () {
    test('accepts a complete task-bound approval request', () {
      final request = parseWorkflowApprovalRequest(validTags());

      expect(request, isNotNull);
      expect(request!.tokenHash, _token);
      expect(request.workflowId, '22222222-2222-4222-8222-222222222222');
      expect(request.stepId, 'confirm_delivery');
      expect(request.approverPubkey, _approver);
      expect(request.expiresAt, DateTime.utc(2030));
    });

    test('rejects duplicate, missing, and malformed bindings', () {
      final malformedStep = validTags();
      malformedStep[4] = ['step', 'contains spaces'];
      expect(
        parseWorkflowApprovalRequest([
          ...validTags(),
          [
            'd',
            'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff',
          ],
        ]),
        isNull,
      );
      expect(parseWorkflowApprovalRequest(validTags()..removeLast()), isNull);
      expect(parseWorkflowApprovalRequest(malformedStep), isNull);
    });

    test('requires an explicitly UTC expiry', () {
      expect(
        parseWorkflowApprovalRequest(validTags(expires: '2030-01-01T00:00:00')),
        isNull,
      );
    });

    test('identifies relay-generated audit copies', () {
      expect(isWorkflowApprovalAuditCopy(validTags()), isFalse);
      expect(
        isWorkflowApprovalAuditCopy([
          ...validTags(),
          ['source_channel', '11111111-1111-4111-8111-111111111111'],
        ]),
        isTrue,
      );
    });
  });
}
