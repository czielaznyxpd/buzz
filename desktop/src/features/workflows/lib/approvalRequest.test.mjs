import assert from "node:assert/strict";
import test from "node:test";

import {
  isApprovalAuditCopy,
  parseThreadApprovalRequest,
} from "./approvalRequest.ts";

const token = "a".repeat(64);
const definition = "b".repeat(64);
const trigger = "c".repeat(64);
const approver = "d".repeat(64);
const owner = "e".repeat(64);

function validTags() {
  return [
    ["d", token],
    ["workflow", "11111111-1111-4111-8111-111111111111"],
    ["run", "22222222-2222-4222-8222-222222222222"],
    ["step", "confirm_release"],
    ["definition", definition],
    ["trigger", trigger],
    ["p", approver],
    ["owner", owner],
    ["expires", "2026-08-03T12:00:00Z"],
  ];
}

test("parses a fully bound approval request", () => {
  assert.deepEqual(parseThreadApprovalRequest(validTags()), {
    token,
    workflowId: "11111111-1111-4111-8111-111111111111",
    runId: "22222222-2222-4222-8222-222222222222",
    stepId: "confirm_release",
    definitionHash: definition,
    triggerEventId: trigger,
    approverPubkey: approver,
    workflowOwnerPubkey: owner,
    expiresAt: "2026-08-03T12:00:00Z",
  });
});

for (const requiredTag of [
  "d",
  "workflow",
  "run",
  "step",
  "definition",
  "trigger",
  "p",
  "owner",
  "expires",
]) {
  test(`fails closed without ${requiredTag}`, () => {
    assert.equal(
      parseThreadApprovalRequest(
        validTags().filter((tag) => tag[0] !== requiredTag),
      ),
      null,
    );
  });
}

test("fails closed for an unbound token or definition", () => {
  assert.equal(
    parseThreadApprovalRequest(
      validTags().map((tag) => (tag[0] === "d" ? ["d", "short"] : tag)),
    ),
    null,
  );
  assert.equal(
    parseThreadApprovalRequest(
      validTags().map((tag) =>
        tag[0] === "definition" ? ["definition", "not-a-hash"] : tag,
      ),
    ),
    null,
  );
});

test("identifies relay-generated audit copies", () => {
  assert.equal(isApprovalAuditCopy(validTags()), false);
  assert.equal(
    isApprovalAuditCopy([
      ...validTags(),
      ["source_channel", "51dac2e2-f616-457c-b9c8-bbfad50240e5"],
    ]),
    true,
  );
});
