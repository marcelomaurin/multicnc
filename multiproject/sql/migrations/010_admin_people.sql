-- Decisao do usuario em 28/12/2026: so um administrador cadastra quem aprova. Quem
-- conduz o projeto pede o cadastro; depois escolhe, entre os cadastrados, quem aprova.
DO $mig$
DECLARE F TEXT;
BEGIN
  DROP FUNCTION {{schema}}.owner_invite(UUID, TEXT, TEXT, TEXT, INTEGER, BOOLEAN);
  DROP FUNCTION {{schema}}.owner_people(UUID);
  ALTER TABLE {{schema}}.people_events DROP CONSTRAINT people_events_kind_check;
  ALTER TABLE {{schema}}.people_events ADD CONSTRAINT people_events_kind_check CHECK (kind IN ('invited', 'invited_again', 'registered', 'removed'));

  CREATE TABLE {{schema}}.people_asks (
    email TEXT PRIMARY KEY CHECK (email = lower(email) AND email <> ''),
    name TEXT NOT NULL CHECK (name <> ''),
    project_id UUID REFERENCES {{schema}}.projects(id) ON DELETE CASCADE,
    project_name TEXT NOT NULL,
    asked_by TEXT NOT NULL,
    asked_at TIMESTAMPTZ NOT NULL DEFAULT now()
  );

  -- '' = nao esta no cadastro. Quem foi retirado continua na tabela por causa das respostas que deu
  CREATE FUNCTION {{schema}}.approval_person_state(p_email TEXT) RETURNS TEXT LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$
    SELECT coalesce((SELECT CASE WHEN p.verifier IS NOT NULL THEN 'registered' WHEN p.invite_hash IS NULL THEN NULL
        WHEN p.invite_expires < now() THEN 'expired' ELSE 'invited' END FROM people p WHERE p.email = lower(btrim(p_email))),
      (SELECT 'asked' FROM people_asks a WHERE a.email = lower(btrim(p_email))), '') $f$;

  ---------------- quem conduz o projeto
  -- responde so pelos e-mails perguntados: a lista inteira e do administrador
  CREATE FUNCTION {{schema}}.owner_people(p_project UUID, p_emails JSONB) RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$
    SELECT jsonb_build_object('status', 'ok',
      'open', (SELECT jsonb_build_object('version', q.version, 'print', q.print) FROM approval_requests q WHERE q.project_id = p_project AND q.closed_at IS NULL),
      'items', coalesce((SELECT jsonb_agg(jsonb_build_object('email', lower(btrim(e)), 'state', approval_person_state(e)))
        FROM jsonb_array_elements_text(p_emails) e WHERE approval_person_state(e) <> ''), '[]'::jsonb)) $f$;

  CREATE FUNCTION {{schema}}.owner_ask(p_project UUID, p_name TEXT, p_email TEXT, p_project_name TEXT, p_by TEXT) RETURNS JSONB LANGUAGE plpgsql
    SECURITY DEFINER SET search_path = {{schema}}, pg_temp
    AS $f$
  BEGIN
    IF btrim(p_name) = '' OR lower(btrim(p_email)) !~ '^[^@[:space:]]+@[^@[:space:]]+$' THEN RETURN jsonb_build_object('status', 'refused'); END IF;
    IF NOT EXISTS (SELECT 1 FROM projects WHERE id = p_project) THEN RETURN jsonb_build_object('status', 'project'); END IF;
    IF approval_person_state(p_email) IN ('', 'asked') THEN
      INSERT INTO people_asks (email, name, project_id, project_name, asked_by) VALUES (lower(btrim(p_email)), btrim(p_name), p_project, p_project_name, p_by)
        ON CONFLICT (email) DO NOTHING;
    END IF;
    RETURN jsonb_build_object('status', 'ok');
  END $f$;

  -- o pedido leva a lista de quem aprova: quem esta nela e no cadastro ganha o papel, quem saiu perde
  CREATE OR REPLACE FUNCTION {{schema}}.owner_send(p_project UUID, p_name TEXT, p_version INTEGER, p_print TEXT, p_by TEXT, p_document JSONB,
    p_emails JSONB) RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = {{schema}}, pg_temp
    AS $f$
  DECLARE k UUID;
  BEGIN
    PERFORM 1 FROM projects WHERE id = p_project FOR UPDATE;
    IF NOT FOUND THEN RETURN jsonb_build_object('status', 'project'); END IF;
    DELETE FROM project_roles r USING people p WHERE r.project_id = p_project AND p.id = r.person_id
      AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements_text(p_emails) e WHERE lower(btrim(e)) = p.email);
    INSERT INTO project_roles SELECT p_project, p.id, 'approver' FROM people p
      WHERE approval_person_state(p.email) IN ('registered', 'invited', 'expired')
        AND EXISTS (SELECT 1 FROM jsonb_array_elements_text(p_emails) e WHERE lower(btrim(e)) = p.email) ON CONFLICT DO NOTHING;
    IF NOT EXISTS (SELECT 1 FROM project_roles WHERE project_id = p_project) THEN RETURN jsonb_build_object('status', 'people'); END IF;
    SELECT id INTO k FROM approval_requests WHERE project_id = p_project AND closed_at IS NULL AND version = p_version AND print = p_print;
    IF k IS NOT NULL THEN RETURN jsonb_build_object('status', 'ok', 'id', k); END IF;
    UPDATE approval_requests SET closed_at = now(), closed_reason = 'version' WHERE project_id = p_project AND closed_at IS NULL;
    INSERT INTO approval_requests (project_id, project_name, version, print, sent_by, document)
      VALUES (p_project, p_name, p_version, p_print, p_by, p_document) RETURNING id INTO k;
    RETURN jsonb_build_object('status', 'ok', 'id', k);
  END $f$;

  ---------------- o administrador
  CREATE FUNCTION {{schema}}.admin_people() RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER SET search_path = {{schema}}, pg_temp
    AS $f$
    SELECT jsonb_build_object('status', 'ok', 'items',
      coalesce((SELECT jsonb_agg(jsonb_build_object('name', a.name, 'email', a.email, 'state', 'asked', 'project', a.project_name, 'by', a.asked_by) ORDER BY a.asked_at)
        FROM people_asks a), '[]'::jsonb) ||
      coalesce((SELECT jsonb_agg(jsonb_build_object('name', p.name, 'email', p.email, 'state', approval_person_state(p.email),
        'projects', (SELECT count(*) FROM project_roles r WHERE r.person_id = p.id)) ORDER BY p.name)
        FROM people p WHERE p.verifier IS NOT NULL OR p.invite_hash IS NOT NULL), '[]'::jsonb)) $f$;

  -- p_again: a pessoa perdeu a senha ou o convite. A senha antiga deixa de valer
  CREATE FUNCTION {{schema}}.admin_invite(p_name TEXT, p_email TEXT, p_code TEXT, p_days INTEGER, p_again BOOLEAN) RETURNS JSONB
    LANGUAGE plpgsql SECURITY DEFINER SET search_path = {{schema}}, pg_temp
    AS $f$
  DECLARE r people%ROWTYPE; had BOOLEAN;
  BEGIN
    IF btrim(p_name) = '' OR lower(btrim(p_email)) !~ '^[^@[:space:]]+@[^@[:space:]]+$' OR length(p_code) < 12 THEN
      RETURN jsonb_build_object('status', 'refused');
    END IF;
    INSERT INTO people (name, email) VALUES (btrim(p_name), lower(btrim(p_email))) ON CONFLICT (email) DO NOTHING;
    SELECT * INTO r FROM people WHERE email = lower(btrim(p_email)) FOR UPDATE;
    DELETE FROM people_asks WHERE email = r.email;
    -- ja esta no cadastro e ninguem pediu para refazer
    IF NOT p_again AND (r.verifier IS NOT NULL OR r.invite_hash IS NOT NULL) THEN RETURN jsonb_build_object('status', 'registered', 'name', r.name); END IF;
    had := r.registered_at IS NOT NULL;
    UPDATE people SET name = btrim(p_name), invite_hash = approval_hash(p_code), invite_expires = now() + make_interval(days => greatest(1, least(p_days, 30))),
      verifier = NULL, salt = NULL, rounds = NULL WHERE id = r.id;
    DELETE FROM person_sessions WHERE person_id = r.id;
    INSERT INTO people_events (person_id, kind) VALUES (r.id, CASE WHEN had THEN 'invited_again' ELSE 'invited' END);
    RETURN jsonb_build_object('status', 'invited', 'name', btrim(p_name));
  END $f$;

  -- tira do cadastro ou dispensa o pedido. As respostas ja dadas continuam
  CREATE FUNCTION {{schema}}.admin_remove(p_email TEXT) RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = {{schema}}, pg_temp
    AS $f$
  DECLARE k UUID;
  BEGIN
    DELETE FROM people_asks WHERE email = lower(btrim(p_email));
    UPDATE people SET verifier = NULL, salt = NULL, rounds = NULL, invite_hash = NULL, invite_expires = NULL
      WHERE email = lower(btrim(p_email)) AND (verifier IS NOT NULL OR invite_hash IS NOT NULL) RETURNING id INTO k;
    IF k IS NOT NULL THEN
      DELETE FROM person_sessions WHERE person_id = k; DELETE FROM project_roles WHERE person_id = k;
      INSERT INTO people_events (person_id, kind) VALUES (k, 'removed');
    END IF;
    RETURN jsonb_build_object('status', 'ok');
  END $f$;

  FOR F IN SELECT p.oid::regprocedure::text FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = (parse_ident('{{schema}}'))[1] AND p.proname ~ '^(approval|approver|owner|admin)_' LOOP
    EXECUTE 'REVOKE ALL ON FUNCTION ' || F || ' FROM PUBLIC';
  END LOOP;
END
$mig$
