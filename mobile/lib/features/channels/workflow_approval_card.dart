import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../shared/relay/relay.dart';
import '../../shared/theme/theme.dart';
import 'timeline_message.dart';

const _hex64 = r'^[0-9a-fA-F]{64}$';
const _uuid =
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$';
const _stepId = r'^[A-Za-z0-9_]{1,64}$';

/// The complete, public binding carried by a relay-signed approval request.
///
/// A client never receives the raw approval capability; it submits only the
/// public token hash. The relay is the authority for the pending status,
/// approver identity, expiry, and definition snapshot.
class WorkflowApprovalRequest {
  final String tokenHash;
  final String channelId;
  final String workflowId;
  final String runId;
  final String stepId;
  final String definitionHash;
  final String triggerEventId;
  final String ownerPubkey;
  final String approverPubkey;
  final DateTime expiresAt;

  const WorkflowApprovalRequest({
    required this.tokenHash,
    required this.channelId,
    required this.workflowId,
    required this.runId,
    required this.stepId,
    required this.definitionHash,
    required this.triggerEventId,
    required this.ownerPubkey,
    required this.approverPubkey,
    required this.expiresAt,
  });
}

/// Parses only complete, unambiguous approval requests. A malformed event is
/// rendered as non-actionable rather than guessing which task it represents.
WorkflowApprovalRequest? parseWorkflowApprovalRequest(List<List<String>> tags) {
  const required = {
    'd',
    'h',
    'workflow',
    'run',
    'step',
    'definition',
    'trigger',
    'owner',
    'p',
    'expires',
  };
  final values = <String, String>{};
  for (final tag in tags) {
    if (tag.length < 2 || !required.contains(tag.first)) continue;
    if (values.containsKey(tag.first)) return null;
    values[tag.first] = tag[1];
  }
  if (!required.every(values.containsKey)) return null;

  bool isHex(String key) => RegExp(_hex64).hasMatch(values[key]!);
  bool isUuid(String key) => RegExp(_uuid).hasMatch(values[key]!);
  if (!isHex('d') ||
      !isUuid('h') ||
      !isUuid('workflow') ||
      !isUuid('run') ||
      !RegExp(_stepId).hasMatch(values['step']!) ||
      !isHex('definition') ||
      !isHex('trigger') ||
      !isHex('owner') ||
      !isHex('p')) {
    return null;
  }
  final expiresAt = DateTime.tryParse(values['expires']!);
  if (expiresAt == null || !expiresAt.isUtc) return null;

  return WorkflowApprovalRequest(
    tokenHash: values['d']!.toLowerCase(),
    channelId: values['h']!.toLowerCase(),
    workflowId: values['workflow']!.toLowerCase(),
    runId: values['run']!.toLowerCase(),
    stepId: values['step']!,
    definitionHash: values['definition']!.toLowerCase(),
    triggerEventId: values['trigger']!.toLowerCase(),
    ownerPubkey: values['owner']!.toLowerCase(),
    approverPubkey: values['p']!.toLowerCase(),
    expiresAt: expiresAt,
  );
}

/// Relay-generated copies in the approval audit channel identify their source.
/// They remain visible as evidence but must never offer an alternate decision.
bool isWorkflowApprovalAuditCopy(List<List<String>> tags) =>
    tags.any((tag) => tag.length >= 2 && tag.first == 'source_channel');

bool isWorkflowApprovalLifecycle(int kind) =>
    kind == EventKind.workflowApprovalRequested ||
    kind == EventKind.workflowApprovalGranted ||
    kind == EventKind.workflowApprovalDenied;

class WorkflowApprovalCard extends HookConsumerWidget {
  final TimelineMessage message;
  final String? currentPubkey;

  const WorkflowApprovalCard({
    super.key,
    required this.message,
    required this.currentPubkey,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isRequest = message.kind == EventKind.workflowApprovalRequested;
    final isGranted = message.kind == EventKind.workflowApprovalGranted;
    final request = parseWorkflowApprovalRequest(message.tags);
    final isAuditCopy = isWorkflowApprovalAuditCopy(message.tags);
    final pending = useState(false);
    final decided = useState(false);
    final error = useState<String?>(null);

    if (request == null) {
      return _NoticeCard(
        color: context.colors.error,
        icon: LucideIcons.triangleAlert,
        title: 'Approval unavailable',
        message: 'This approval request is incomplete and cannot be acted on.',
      );
    }

    final expired = !request.expiresAt.isAfter(DateTime.now().toUtc());
    final isApprover = currentPubkey?.toLowerCase() == request.approverPubkey;
    final decisionRecorded = decided.value || !isRequest;
    final approved = isGranted || (isRequest && decided.value);

    Future<void> decide(bool approve) async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(approve ? 'Approve this task?' : 'Reject this task?'),
          content: Text(
            approve
                ? 'This records a signed approval for this exact workflow run.'
                : 'This records a signed rejection and cancels this workflow run.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: ValueKey(
                approve ? 'approval-confirm-grant' : 'approval-confirm-deny',
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: approve
                  ? null
                  : FilledButton.styleFrom(
                      backgroundColor: context.colors.error,
                    ),
              child: Text(approve ? 'Approve' : 'Reject'),
            ),
          ],
        ),
      );
      if (confirmed != true || pending.value) return;

      pending.value = true;
      error.value = null;
      try {
        final config = ref.read(relayConfigProvider);
        await SignedEventRelay(
          session: ref.read(relaySessionProvider.notifier),
          nsec: config.nsec,
        ).submit(
          kind: approve ? EventKind.approvalGrant : EventKind.approvalDeny,
          content: '',
          tags: [
            ['d', request.tokenHash],
          ],
        );
        decided.value = true;
      } catch (_) {
        error.value = 'The decision could not be recorded. Try again.';
      } finally {
        pending.value = false;
      }
    }

    final borderColor = approved
        ? context.colors.primary
        : context.colors.error;
    final title = decisionRecorded
        ? (approved ? 'Approved' : 'Rejected')
        : 'Approval required';

    return Container(
      key: const ValueKey('workflow-approval-card'),
      margin: const EdgeInsets.only(top: Grid.half),
      padding: const EdgeInsets.all(Grid.md),
      decoration: BoxDecoration(
        color: borderColor.withValues(alpha: 0.08),
        border: Border.all(color: borderColor.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                decisionRecorded
                    ? (approved ? LucideIcons.badgeCheck : LucideIcons.circleX)
                    : LucideIcons.shieldCheck,
                size: Grid.md,
                color: borderColor,
              ),
              const SizedBox(width: Grid.half),
              Text(title, style: context.textTheme.titleSmall),
            ],
          ),
          if (message.content.trim().isNotEmpty) ...[
            const SizedBox(height: Grid.half),
            Text(message.content, style: context.textTheme.bodyMedium),
          ],
          const SizedBox(height: Grid.half),
          Text(
            'Workflow ${_short(request.workflowId)} · run ${_short(request.runId)}\n'
            'Step ${request.stepId} · expires ${_formatExpiry(request.expiresAt)}',
            style: context.textTheme.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          if (isRequest && !decisionRecorded) ...[
            const SizedBox(height: Grid.md),
            if (isAuditCopy)
              Text(
                'Audit copy — decisions can only be made in the originating thread.',
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              )
            else if (expired)
              Text(
                'This approval has expired.',
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              )
            else if (!isApprover)
              Text(
                'Waiting for the designated approver (${_short(request.approverPubkey)}).',
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const ValueKey('approval-grant'),
                      onPressed: pending.value ? null : () => decide(true),
                      icon: const Icon(LucideIcons.check),
                      label: Text(pending.value ? 'Recording…' : 'Approve'),
                    ),
                  ),
                  const SizedBox(width: Grid.half),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('approval-deny'),
                      onPressed: pending.value ? null : () => decide(false),
                      icon: Icon(LucideIcons.x, color: context.colors.error),
                      label: Text(
                        'Reject',
                        style: TextStyle(color: context.colors.error),
                      ),
                    ),
                  ),
                ],
              ),
            if (error.value != null) ...[
              const SizedBox(height: Grid.half),
              Text(
                error.value!,
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.colors.error,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String title;
  final String message;

  const _NoticeCard({
    required this.color,
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: Grid.half),
    padding: const EdgeInsets.all(Grid.md),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      border: Border.all(color: color.withValues(alpha: 0.45)),
      borderRadius: BorderRadius.circular(Radii.md),
    ),
    child: Row(
      children: [
        Icon(icon, color: color, size: Grid.md),
        const SizedBox(width: Grid.half),
        Expanded(
          child: Text('$title: $message', style: context.textTheme.bodySmall),
        ),
      ],
    ),
  );
}

String _short(String value) => '${value.substring(0, 8)}…';

String _formatExpiry(DateTime value) =>
    value.toLocal().toString().substring(0, 16);
