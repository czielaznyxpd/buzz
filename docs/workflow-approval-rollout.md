# Task-scoped workflow approvals

## Scope

This feature adds an approval gate to Buzz workflows. A `request_approval`
step creates Approve and Reject controls in the thread that triggered the run,
and mirrors the request and final decision into a configured audit channel.

It does not turn an ordinary agent chat reply into an executable action. A
PROM action must be represented by a Buzz workflow, or a separately reviewed
PROM adapter must bind the proposed action to the identifiers described below.
The current conversation-only PROM bridge must remain read-only until that
adapter is deployed.

## Binding and trust model

The server snapshots the workflow definition hash when it creates the run. An
approval is bound to all of the following fields:

- community and source channel;
- token hash;
- workflow ID and run ID;
- step ID;
- workflow definition hash;
- triggering event ID;
- workflow owner pubkey;
- designated approver pubkey; and
- expiry timestamp.

The request is a relay-signed kind `46010` event. The desktop fails closed if
any required field is missing or malformed, and only the designated approver
sees active buttons. A button publishes a signed kind `46030` grant or `46031`
denial containing the public token hash in its `d` tag. The raw capability
token is never put in a thread or audit event.

Before accepting a decision, the relay verifies the community, pending state,
expiry, exact approver pubkey, and current definition hash. Its compare-and-set
update makes the decision one-shot. It then publishes kind `46011` (granted)
or `46012` (denied) into both the originating thread and the audit channel. A
grant resumes the exact suspended run only after both signed outcome events
have been stored. A denial cancels the run.

## Configuration

The feature is off by default:

```dotenv
BUZZ_WORKFLOW_APPROVAL_GATES=false
BUZZ_WORKFLOW_APPROVAL_AUDIT_CHANNEL_ID=
```

When enabling approval gates, `BUZZ_WORKFLOW_APPROVAL_AUDIT_CHANNEL_ID` must be
the UUID of an existing audit channel. Relay startup fails closed if the flag
is true and the channel is not configured.

## Staged rollout

1. Record the current relay and desktop versions, image digest, configuration,
   and migration level. Back up Postgres and the deployment configuration.
2. Build the relay and desktop from the approval branch. Keep
   `BUZZ_WORKFLOW_APPROVAL_GATES=false` and deploy to a non-production host.
3. Apply migration `0027_workflow_approval_definition_binding.sql`. It only
   adds and backfills definition-hash columns.
4. Smoke-test ordinary channels, messages, threads, and workflows while the
   feature flag is off.
5. Create a private test thread, an audit channel, and a harmless workflow whose
   post-approval action only posts a test message.
6. Set the audit channel UUID, enable the flag, and restart the test relay.
7. Verify that the request card appears in the original thread; a second user
   cannot use its buttons; Reject cancels the run; Approve resumes it once; and
   both outcomes appear in the audit channel.
8. Edit a waiting workflow and verify that the old card can no longer grant it.
   Also verify expiry, duplicate clicks, relay restart, and audit-publication
   failure all fail closed.
9. Only after those checks pass, repeat the deployment with a production backup
   and initially enable the feature for a harmless canary workflow.

## Rollback

For immediate containment, set `BUZZ_WORKFLOW_APPROVAL_GATES=false` and restart
the relay. New approval gates fail closed and no waiting approval is released.

For an application rollback, restore the recorded relay image/configuration and
the previous desktop build. Migration 0027 is additive and should normally be
left in place. Its fallback triggers populate the new definition snapshots for
legacy inserts, so the previous relay can continue creating workflow runs. Do
not drop the columns, functions, or triggers during an incident rollback.

Pending runs should be reviewed and explicitly cancelled or allowed to expire.
Do not auto-resume them during rollback.

Signed request and decision events in the original threads and audit channel
are intentionally append-only evidence. Rolling back executable behaviour does
not erase that history. If a decision was incorrect, append a corrective audit
entry rather than deleting the original record.

## PROM adapter contract

A PROM bridge that consumes decisions must subscribe explicitly to kinds
`46010`, `46011`, and `46012`; the default `buzz messages get` kinds do not
include workflow lifecycle events. It must trust only events signed by the
configured relay key and accept a decision only when every binding field
matches a locally pending request. The `owner` tag must equal PROM's pubkey,
the decision `p` and `actor` tags must equal the request's designated approver,
and the status must agree with the event kind.

The bridge must consume a grant once, by its community and token hash, and pass
only the stored action descriptor associated with that binding to its executor.
Free-form message text, mentions, `CONFIRM`, and an unpaired decision event are
not authorisation. Until this contract is implemented and tested, the current
PROM bridge remains conversation-only and Buzz's workflow engine is the only
component allowed to resume an approved action.
