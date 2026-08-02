-- Bind every approval to the exact workflow definition that created it.
--
-- Without this snapshot hash, a workflow could be edited while a run is
-- waiting and the approval would resume a different set of actions. Existing
-- rows are backfilled from their owning workflow before the column becomes
-- mandatory.

ALTER TABLE workflow_runs
    ADD COLUMN definition_hash BYTEA;

UPDATE workflow_runs AS runs
SET definition_hash = workflows.definition_hash
FROM workflows
WHERE workflows.community_id = runs.community_id
  AND workflows.id = runs.workflow_id;

-- Keep application rollback safe. A pre-0027 relay does not name this column
-- in its INSERT, so populate it from the owning workflow before NOT NULL is
-- checked. The new relay supplies the value atomically itself; this trigger is
-- only a compatibility fallback.
CREATE FUNCTION populate_workflow_run_definition_hash()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.definition_hash IS NULL THEN
        SELECT workflows.definition_hash
        INTO NEW.definition_hash
        FROM workflows
        WHERE workflows.community_id = NEW.community_id
          AND workflows.id = NEW.workflow_id;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER workflow_runs_definition_hash_fallback
    BEFORE INSERT ON workflow_runs
    FOR EACH ROW
    EXECUTE FUNCTION populate_workflow_run_definition_hash();

ALTER TABLE workflow_runs
    ALTER COLUMN definition_hash SET NOT NULL;

ALTER TABLE workflow_approvals
    ADD COLUMN definition_hash BYTEA;

UPDATE workflow_approvals AS approvals
SET definition_hash = runs.definition_hash
FROM workflow_runs AS runs
WHERE runs.community_id = approvals.community_id
  AND runs.id = approvals.run_id;

CREATE FUNCTION populate_workflow_approval_definition_hash()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.definition_hash IS NULL THEN
        SELECT runs.definition_hash
        INTO NEW.definition_hash
        FROM workflow_runs AS runs
        WHERE runs.community_id = NEW.community_id
          AND runs.id = NEW.run_id;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER workflow_approvals_definition_hash_fallback
    BEFORE INSERT ON workflow_approvals
    FOR EACH ROW
    EXECUTE FUNCTION populate_workflow_approval_definition_hash();

ALTER TABLE workflow_approvals
    ALTER COLUMN definition_hash SET NOT NULL;
