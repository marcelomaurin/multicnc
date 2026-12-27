DO $mig$
BEGIN
  CREATE TABLE {{schema}}.people (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email TEXT NOT NULL UNIQUE CHECK (email = lower(email) AND email <> ''),
    name TEXT NOT NULL CHECK (name <> ''),
    salt TEXT,
    rounds INTEGER,
    verifier TEXT,
    registered_at TIMESTAMPTZ,
    invite_hash TEXT,
    invite_expires TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
  );
  CREATE TABLE {{schema}}.project_roles (
    project_id UUID NOT NULL REFERENCES {{schema}}.projects(id) ON DELETE CASCADE,
    person_id UUID NOT NULL REFERENCES {{schema}}.people(id) ON DELETE CASCADE,
    role TEXT NOT NULL CHECK (role IN ('approver')),
    PRIMARY KEY (project_id, person_id, role)
  );
  CREATE TABLE {{schema}}.approval_requests (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id UUID NOT NULL REFERENCES {{schema}}.projects(id) ON DELETE CASCADE,
    project_name TEXT NOT NULL,
    version INTEGER NOT NULL CHECK (version > 0),
    print TEXT NOT NULL CHECK (print <> ''),
    sent_by TEXT NOT NULL,
    sent_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    document JSONB NOT NULL,
    closed_at TIMESTAMPTZ,
    closed_reason TEXT CHECK (closed_reason IN ('version', 'cancelled'))
  );
  CREATE UNIQUE INDEX approval_requests_open ON {{schema}}.approval_requests (project_id) WHERE closed_at IS NULL;
  CREATE TABLE {{schema}}.approval_answers (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    request_id UUID NOT NULL REFERENCES {{schema}}.approval_requests(id) ON DELETE CASCADE,
    person_id UUID NOT NULL REFERENCES {{schema}}.people(id),
    person_name TEXT NOT NULL,
    decision TEXT NOT NULL CHECK (decision IN ('approved', 'rejected', 'changes')),
    reason TEXT NOT NULL DEFAULT '',
    comments JSONB NOT NULL DEFAULT '[]'::jsonb,
    answered_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (request_id, person_id),
    CHECK (decision = 'approved' OR btrim(reason) <> '')
  );
  CREATE TABLE {{schema}}.person_sessions (
    token_hash TEXT PRIMARY KEY,
    person_id UUID NOT NULL REFERENCES {{schema}}.people(id) ON DELETE CASCADE,
    expires_at TIMESTAMPTZ NOT NULL
  );
  CREATE TABLE {{schema}}.login_failures (
    email TEXT PRIMARY KEY,
    failures INTEGER NOT NULL,
    blocked_until TIMESTAMPTZ,
    last_at TIMESTAMPTZ NOT NULL DEFAULT now()
  );
  CREATE TABLE {{schema}}.people_events (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    at TIMESTAMPTZ NOT NULL DEFAULT now(),
    db_user TEXT NOT NULL DEFAULT session_user,
    person_id UUID REFERENCES {{schema}}.people(id) ON DELETE SET NULL,
    kind TEXT NOT NULL CHECK (kind IN ('invited', 'invited_again', 'registered'))
  );
  CREATE TABLE {{schema}}.approval_secret (
    only_row BOOLEAN PRIMARY KEY DEFAULT TRUE CHECK (only_row),
    value TEXT NOT NULL DEFAULT gen_random_uuid()::text || gen_random_uuid()::text
  );
  INSERT INTO {{schema}}.approval_secret DEFAULT VALUES;
END
$mig$
