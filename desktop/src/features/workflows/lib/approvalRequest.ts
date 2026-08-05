export type ThreadApprovalRequest = {
  token: string;
  workflowId: string;
  runId: string;
  stepId: string;
  definitionHash: string;
  triggerEventId: string;
  approverPubkey: string;
  workflowOwnerPubkey: string;
  expiresAt: string;
};

const HEX_64 = /^[0-9a-f]{64}$/i;
const UUID =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function tagValue(tags: readonly string[][], name: string) {
  return tags.find((tag) => tag[0] === name)?.[1] ?? null;
}

/**
 * Relay-generated copies in the configured approval audit channel carry the
 * source channel explicitly. They are evidence, not an alternate place to
 * make the decision.
 */
export function isApprovalAuditCopy(tags: readonly string[][]) {
  return tagValue(tags, "source_channel") !== null;
}

export function parseThreadApprovalRequest(
  tags: readonly string[][],
): ThreadApprovalRequest | null {
  const token = tagValue(tags, "d");
  const workflowId = tagValue(tags, "workflow");
  const runId = tagValue(tags, "run");
  const stepId = tagValue(tags, "step");
  const definitionHash = tagValue(tags, "definition");
  const triggerEventId = tagValue(tags, "trigger");
  const approverPubkey = tagValue(tags, "p");
  const workflowOwnerPubkey = tagValue(tags, "owner");
  const expiresAt = tagValue(tags, "expires");

  if (
    !token ||
    !HEX_64.test(token) ||
    !workflowId ||
    !UUID.test(workflowId) ||
    !runId ||
    !UUID.test(runId) ||
    !stepId ||
    stepId.length > 64 ||
    !definitionHash ||
    !HEX_64.test(definitionHash) ||
    !triggerEventId ||
    !HEX_64.test(triggerEventId) ||
    !approverPubkey ||
    !HEX_64.test(approverPubkey) ||
    !workflowOwnerPubkey ||
    !HEX_64.test(workflowOwnerPubkey) ||
    !expiresAt ||
    Number.isNaN(Date.parse(expiresAt))
  ) {
    return null;
  }

  return {
    token: token.toLowerCase(),
    workflowId: workflowId.toLowerCase(),
    runId: runId.toLowerCase(),
    stepId,
    definitionHash: definitionHash.toLowerCase(),
    triggerEventId: triggerEventId.toLowerCase(),
    approverPubkey: approverPubkey.toLowerCase(),
    workflowOwnerPubkey: workflowOwnerPubkey.toLowerCase(),
    expiresAt,
  };
}
