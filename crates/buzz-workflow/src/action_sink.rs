//! Action sink trait — interface for workflow side-effects.
//!
//! The relay implements [`ActionSink`] to provide direct DB access to the
//! executor, replacing the HTTP loopback pattern.

use std::future::Future;
use std::pin::Pin;

use buzz_core::tenant::CommunityId;

/// Durable identity and presentation data for a workflow approval request.
#[derive(Debug, Clone)]
pub struct ApprovalRequestEvent {
    /// Channel that contains the originating conversation.
    pub channel_id: String,
    /// Triggering event to which the approval card must be threaded.
    pub trigger_event_id: String,
    /// Hash of the opaque approval token exposed to signed decision events.
    pub token_hash: String,
    /// Workflow definition identifier.
    pub workflow_id: String,
    /// Workflow run identifier.
    pub run_id: String,
    /// Step identifier within the workflow definition.
    pub step_id: String,
    /// Hash of the exact workflow definition this request authorizes.
    pub definition_hash: String,
    /// Pubkey of the workflow owner whose definition created the request.
    pub workflow_owner_pubkey: String,
    /// Exact pubkey allowed to approve or deny the request.
    pub approver_pubkey: String,
    /// Human-readable approval prompt.
    pub message: String,
    /// RFC 3339 expiry timestamp.
    pub expires_at: String,
}

/// Errors from action sink operations.
#[derive(Debug, thiserror::Error)]
pub enum ActionSinkError {
    /// An input parameter is malformed (e.g. invalid UUID).
    #[error("invalid input: {0}")]
    InvalidInput(String),
    /// The target channel does not exist.
    #[error("channel not found: {0}")]
    ChannelNotFound(String),
    /// The target channel is archived.
    #[error("channel is archived: {0}")]
    ChannelArchived(String),
    /// Nostr event construction or signing failed.
    #[error("event construction failed: {0}")]
    EventBuild(String),
    /// A database operation failed.
    #[error("database error: {0}")]
    Database(String),
    /// Message content is empty or whitespace-only.
    #[error("empty message content")]
    EmptyContent,
}

impl From<ActionSinkError> for crate::WorkflowError {
    fn from(e: ActionSinkError) -> Self {
        crate::WorkflowError::WebhookError(e.to_string())
    }
}

/// Interface for workflow actions that produce side effects.
///
/// Implemented by the relay to provide direct DB/event access to the executor.
/// This replaces the HTTP loopback where the executor POSTed to the relay's
/// REST API (which failed with 401 auth errors).
///
/// Returns `Pin<Box<dyn Future>>` for dyn-compatibility — required because
/// `WorkflowEngine` stores `Arc<dyn ActionSink>`.
pub trait ActionSink: Send + Sync {
    /// Post a message to a channel on behalf of a workflow owner.
    ///
    /// - `community_id`: the server-resolved community that owns the workflow
    ///   run driving this side effect. The relay-signed message is published
    ///   under *this* community, never the deployment/default tenant — the run
    ///   carries its owning community so a workflow in community B posts into B
    ///   even though the side effect has no inbound connection to bind.
    /// - `channel_id`: UUID string of the target channel
    /// - `text`: message body (must not be empty/whitespace-only)
    /// - `author_pubkey`: hex-encoded pubkey of the workflow owner (used for
    ///   the `p` attribution tag; the relay keypair signs the event)
    ///
    /// Returns the event ID hex string on success.
    fn send_message(
        &self,
        community_id: CommunityId,
        channel_id: &str,
        text: &str,
        author_pubkey: &str,
    ) -> Pin<Box<dyn Future<Output = Result<String, ActionSinkError>> + Send + '_>>;

    /// Publish a workflow approval card into its originating conversation.
    ///
    /// Implementations must preserve the supplied workflow/run/step,
    /// definition hash, trigger event, and token hash as immutable event tags.
    fn publish_approval_request(
        &self,
        community_id: CommunityId,
        request: ApprovalRequestEvent,
    ) -> Pin<Box<dyn Future<Output = Result<String, ActionSinkError>> + Send + '_>>;
}
