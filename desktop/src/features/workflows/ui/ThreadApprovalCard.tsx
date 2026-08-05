import { Check, Clock, ShieldCheck, X } from "lucide-react";
import * as React from "react";

import { useApprovalMutation } from "@/features/workflows/hooks";
import {
  isApprovalAuditCopy,
  parseThreadApprovalRequest,
} from "@/features/workflows/lib/approvalRequest";
import { useIdentityQuery } from "@/shared/api/hooks";
import { Button } from "@/shared/ui/button";
import { Textarea } from "@/shared/ui/textarea";

function short(value: string) {
  return `${value.slice(0, 8)}…`;
}

export function ThreadApprovalCard({
  content,
  tags,
}: {
  content: string;
  tags: string[][];
}) {
  const request = React.useMemo(() => parseThreadApprovalRequest(tags), [tags]);
  const isAuditCopy = React.useMemo(() => isApprovalAuditCopy(tags), [tags]);
  const identity = useIdentityQuery();
  const approval = useApprovalMutation();
  const [note, setNote] = React.useState("");

  if (!request) {
    return (
      <div className="rounded-lg border border-destructive/40 bg-destructive/5 p-3 text-sm text-destructive">
        This approval request is incomplete and cannot be acted on.
      </div>
    );
  }

  const expired = Date.parse(request.expiresAt) <= Date.now();
  const isDesignatedApprover =
    identity.data?.pubkey.toLowerCase() === request.approverPubkey;
  const decided = approval.isSuccess;

  return (
    <div
      className="max-w-xl rounded-lg border border-amber-500/30 bg-amber-500/5 p-3"
      data-testid="thread-approval-card"
    >
      <div className="mb-2 flex items-center gap-2">
        <ShieldCheck className="h-4 w-4 text-amber-600" />
        <p className="text-sm font-medium">Approval required</p>
      </div>
      <p className="mb-3 whitespace-pre-wrap text-sm">{content}</p>

      <dl className="mb-3 grid grid-cols-[auto_1fr] gap-x-2 gap-y-1 text-xs text-muted-foreground">
        <dt>Task</dt>
        <dd>
          Workflow {short(request.workflowId)} / run {short(request.runId)} /{" "}
          {request.stepId}
        </dd>
        <dt>Definition</dt>
        <dd className="font-mono">{short(request.definitionHash)}</dd>
        <dt>Origin</dt>
        <dd className="font-mono">{short(request.triggerEventId)}</dd>
        <dt>Expires</dt>
        <dd>{new Date(request.expiresAt).toLocaleString()}</dd>
      </dl>

      {decided ? (
        <p className="flex items-center gap-2 text-sm text-green-700">
          <Check className="h-4 w-4" /> Decision recorded.
        </p>
      ) : isAuditCopy ? (
        <p className="text-xs text-muted-foreground">
          Audit copy — decisions can only be made in the originating thread.
        </p>
      ) : expired ? (
        <p className="flex items-center gap-2 text-sm text-muted-foreground">
          <Clock className="h-4 w-4" /> This approval request has expired.
        </p>
      ) : !isDesignatedApprover ? (
        <p className="text-xs text-muted-foreground">
          Waiting for the designated approver ({short(request.approverPubkey)}).
        </p>
      ) : (
        <>
          <Textarea
            aria-label="Approval note"
            className="mb-2 h-16 resize-none text-xs"
            onChange={(event) => setNote(event.target.value)}
            placeholder="Optional note…"
            value={note}
          />
          <div className="flex gap-2">
            <Button
              className="flex-1 bg-green-600 text-white hover:bg-green-700"
              disabled={approval.isPending}
              onClick={() =>
                approval.mutate({
                  token: request.token,
                  action: "grant",
                  note: note || undefined,
                })
              }
              size="sm"
            >
              <Check className="mr-1 h-4 w-4" /> Approve
            </Button>
            <Button
              className="flex-1"
              disabled={approval.isPending}
              onClick={() =>
                approval.mutate({
                  token: request.token,
                  action: "deny",
                  note: note || undefined,
                })
              }
              size="sm"
              variant="destructive"
            >
              <X className="mr-1 h-4 w-4" /> Reject
            </Button>
          </div>
          {approval.isError ? (
            <p className="mt-2 text-xs text-destructive">
              {approval.error instanceof Error
                ? approval.error.message
                : "The decision could not be recorded."}
            </p>
          ) : null}
        </>
      )}
    </div>
  );
}

export function ThreadApprovalDecisionCard({
  approved,
  content,
  tags,
}: {
  approved: boolean;
  content: string;
  tags: string[][];
}) {
  const request = React.useMemo(() => parseThreadApprovalRequest(tags), [tags]);
  if (!request) {
    return null;
  }

  return (
    <div
      className={
        approved
          ? "max-w-xl rounded-lg border border-green-500/30 bg-green-500/5 p-3"
          : "max-w-xl rounded-lg border border-red-500/30 bg-red-500/5 p-3"
      }
      data-testid="thread-approval-decision"
    >
      <p className="flex items-center gap-2 text-sm font-medium">
        {approved ? (
          <Check className="h-4 w-4 text-green-600" />
        ) : (
          <X className="h-4 w-4 text-red-600" />
        )}
        {approved ? "Approved" : "Rejected"}
      </p>
      <p className="mt-1 whitespace-pre-wrap text-sm">{content}</p>
      <p className="mt-2 text-xs text-muted-foreground">
        Workflow {short(request.workflowId)} / run {short(request.runId)} /{" "}
        {request.stepId}
      </p>
    </div>
  );
}
