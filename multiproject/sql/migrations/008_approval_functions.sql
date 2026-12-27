DO $mig$
DECLARE
  F TEXT;
BEGIN
  -- Toda regra mora aqui. Quem aprova tem no banco so o direito de chamar as funcoes approver_*.
  CREATE FUNCTION {{schema}}.approval_hash(p TEXT) RETURNS TEXT LANGUAGE sql IMMUTABLE
    AS $f$ SELECT encode(sha256(convert_to(p, 'UTF8')), 'hex') $f$;

  -- tentativas: vale igual para e-mail que nao existe, para nao dizer quem tem cadastro
  CREATE FUNCTION {{schema}}.approval_wait(p_email TEXT) RETURNS INTEGER LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$ SELECT coalesce((SELECT greatest(0, ceil(extract(epoch FROM blocked_until - now())))::int
                            FROM login_failures WHERE email = lower(btrim(p_email))), 0) $f$;

  CREATE FUNCTION {{schema}}.approval_failed(p_email TEXT) RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$
  BEGIN
    DELETE FROM login_failures WHERE last_at < now() - interval '2 days';
    INSERT INTO login_failures AS t (email, failures) VALUES (lower(btrim(p_email)), 1)
      ON CONFLICT (email) DO UPDATE SET failures = t.failures + 1, last_at = now(),
        blocked_until = CASE WHEN t.failures + 1 >= 5
          THEN now() + least(interval '1 minute' * power(2, least(t.failures - 4, 11)), interval '1 day') END;
  END $f$;

  CREATE FUNCTION {{schema}}.approval_open_session(p_person UUID) RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$
  DECLARE k TEXT := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  BEGIN
    DELETE FROM person_sessions WHERE expires_at < now();
    INSERT INTO person_sessions VALUES (approval_hash(k), p_person, now() + interval '12 hours');
    RETURN (SELECT jsonb_build_object('status', 'ok', 'token', k, 'name', name, 'email', email) FROM people WHERE id = p_person);
  END $f$;

  CREATE FUNCTION {{schema}}.approval_person(p_token TEXT) RETURNS UUID LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$ SELECT person_id FROM person_sessions WHERE token_hash = approval_hash(p_token) AND expires_at > now() $f$;

  CREATE FUNCTION {{schema}}.approver_salt(p_email TEXT) RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$
  DECLARE r RECORD;
  BEGIN
    SELECT salt, rounds INTO r FROM people WHERE email = lower(btrim(p_email)) AND verifier IS NOT NULL;
    IF FOUND THEN RETURN jsonb_build_object('status', 'ok', 'salt', r.salt, 'rounds', r.rounds); END IF;
    -- um sal que parece de verdade, e sempre o mesmo para o mesmo e-mail
    RETURN jsonb_build_object('status', 'ok', 'rounds', 600000, 'salt',
      left(approval_hash((SELECT value FROM approval_secret) || lower(btrim(p_email))), 32));
  END $f$;

  CREATE FUNCTION {{schema}}.approver_login(p_email TEXT, p_key TEXT) RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$
  DECLARE who UUID;
  BEGIN
    PERFORM pg_advisory_xact_lock(hashtext('login' || lower(btrim(p_email))));
    IF approval_wait(p_email) > 0 THEN RETURN jsonb_build_object('status', 'blocked', 'seconds', approval_wait(p_email)); END IF;
    SELECT id INTO who FROM people WHERE email = lower(btrim(p_email)) AND verifier = approval_hash(p_key);
    IF who IS NULL THEN
      PERFORM approval_failed(p_email);
      IF approval_wait(p_email) > 0 THEN RETURN jsonb_build_object('status', 'blocked', 'seconds', approval_wait(p_email)); END IF;
      RETURN jsonb_build_object('status', 'wrong');
    END IF;
    DELETE FROM login_failures WHERE email = lower(btrim(p_email));
    RETURN approval_open_session(who);
  END $f$;

  -- primeira vez: o codigo do convite vale uma vez so
  CREATE FUNCTION {{schema}}.approver_join(p_email TEXT, p_code TEXT, p_salt TEXT, p_rounds INTEGER, p_key TEXT) RETURNS JSONB
    LANGUAGE plpgsql SECURITY DEFINER SET search_path = {{schema}}, pg_temp
    AS $f$
  DECLARE r people%ROWTYPE;
  BEGIN
    IF p_salt !~ '^[0-9a-f]{32}$' OR p_key !~ '^[0-9a-f]{64}$' OR p_rounds < 600000 THEN
      RETURN jsonb_build_object('status', 'refused');
    END IF;
    PERFORM pg_advisory_xact_lock(hashtext('login' || lower(btrim(p_email))));
    IF approval_wait(p_email) > 0 THEN RETURN jsonb_build_object('status', 'blocked', 'seconds', approval_wait(p_email)); END IF;
    SELECT * INTO r FROM people WHERE email = lower(btrim(p_email)) AND invite_hash = approval_hash(p_code) FOR UPDATE;
    IF NOT FOUND THEN
      PERFORM approval_failed(p_email);
      RETURN jsonb_build_object('status', 'wrong');
    END IF;
    IF r.invite_expires < now() THEN RETURN jsonb_build_object('status', 'expired'); END IF;
    UPDATE people SET salt = p_salt, rounds = p_rounds, verifier = approval_hash(p_key), registered_at = now(),
      invite_hash = NULL, invite_expires = NULL WHERE id = r.id;
    DELETE FROM person_sessions WHERE person_id = r.id;
    DELETE FROM login_failures WHERE email = r.email;
    INSERT INTO people_events (person_id, kind) VALUES (r.id, 'registered');
    RETURN approval_open_session(r.id);
  END $f$;

  CREATE FUNCTION {{schema}}.approver_leave(p_token TEXT) RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$
  BEGIN
    DELETE FROM person_sessions WHERE token_hash = approval_hash(p_token);
    RETURN jsonb_build_object('status', 'ok');
  END $f$;

  -- a situacao de um pedido para uma pessoa; NULL = ela nao tem papel nesse projeto
  CREATE FUNCTION {{schema}}.approval_request_state(p_person UUID, p_request UUID) RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$
    SELECT jsonb_build_object('id', q.id, 'project', q.project_name, 'version', q.version, 'print', q.print, 'by', q.sent_by,
      'sent_at', extract(epoch FROM q.sent_at)::bigint, 'now', extract(epoch FROM now())::bigint,
      'state', CASE WHEN a.id IS NOT NULL THEN 'answered' WHEN q.closed_reason = 'version' THEN 'replaced'
                    WHEN q.closed_at IS NOT NULL THEN 'cancelled' ELSE 'open' END,
      'decision', a.decision, 'answered_at', extract(epoch FROM a.answered_at)::bigint,
      'newer', (SELECT jsonb_build_object('id', n.id, 'version', n.version) FROM approval_requests n
                WHERE n.project_id = q.project_id AND n.closed_at IS NULL AND n.id <> q.id))
    FROM approval_requests q
    JOIN project_roles r ON r.project_id = q.project_id AND r.person_id = p_person AND r.role = 'approver'
    LEFT JOIN approval_answers a ON a.request_id = q.id AND a.person_id = p_person
    WHERE q.id = p_request $f$;

  CREATE FUNCTION {{schema}}.approver_list(p_token TEXT) RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$
  DECLARE who UUID := approval_person(p_token);
  BEGIN
    IF who IS NULL THEN RETURN jsonb_build_object('status', 'session'); END IF;
    RETURN jsonb_build_object('status', 'ok', 'items', coalesce((SELECT jsonb_agg(x.s) FROM (
      SELECT approval_request_state(who, q.id) AS s FROM approval_requests q
      JOIN project_roles r ON r.project_id = q.project_id AND r.person_id = who
      ORDER BY (q.closed_at IS NULL) DESC, q.sent_at DESC LIMIT 50) x), '[]'::jsonb));
  END $f$;

  CREATE FUNCTION {{schema}}.approver_read(p_token TEXT, p_request UUID) RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$
  DECLARE who UUID := approval_person(p_token); s JSONB;
  BEGIN
    IF who IS NULL THEN RETURN jsonb_build_object('status', 'session'); END IF;
    s := approval_request_state(who, p_request);
    IF s IS NULL THEN RETURN jsonb_build_object('status', 'role'); END IF;
    RETURN jsonb_build_object('status', 'ok', 'item', s, 'document', (SELECT document FROM approval_requests WHERE id = p_request));
  END $f$;

  CREATE FUNCTION {{schema}}.approver_answer(p_token TEXT, p_request UUID, p_version INTEGER, p_print TEXT, p_decision TEXT,
    p_reason TEXT, p_comments JSONB) RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = {{schema}}, pg_temp
    AS $f$
  DECLARE who UUID := approval_person(p_token); q approval_requests%ROWTYPE; s JSONB;
  BEGIN
    IF who IS NULL THEN RETURN jsonb_build_object('status', 'session'); END IF;
    -- a trava do projeto poe em fila duas respostas, ou uma resposta e uma versao nova
    PERFORM 1 FROM projects WHERE id = (SELECT project_id FROM approval_requests WHERE id = p_request) FOR SHARE;
    SELECT * INTO q FROM approval_requests WHERE id = p_request FOR UPDATE;
    s := approval_request_state(who, p_request);
    IF s IS NULL THEN RETURN jsonb_build_object('status', 'role'); END IF;
    IF s->>'state' <> 'open' THEN RETURN jsonb_build_object('status', s->>'state', 'item', s); END IF;
    IF q.version <> p_version OR q.print <> p_print THEN RETURN jsonb_build_object('status', 'replaced', 'item', s); END IF;
    IF p_decision NOT IN ('approved', 'rejected', 'changes') THEN RETURN jsonb_build_object('status', 'refused'); END IF;
    IF p_decision <> 'approved' AND btrim(coalesce(p_reason, '')) = '' THEN RETURN jsonb_build_object('status', 'reason'); END IF;
    INSERT INTO approval_answers (request_id, person_id, person_name, decision, reason, comments)
      SELECT p_request, who, name, p_decision, btrim(coalesce(p_reason, '')), coalesce(p_comments, '[]'::jsonb) FROM people WHERE id = who;
    RETURN jsonb_build_object('status', 'ok', 'item', approval_request_state(who, p_request));
  END $f$;

  -- lado de quem conduz o projeto
  CREATE FUNCTION {{schema}}.owner_people(p_project UUID) RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$
    SELECT jsonb_build_object('status', 'ok', 'items', coalesce(jsonb_agg(jsonb_build_object('name', p.name, 'email', p.email,
      'state', CASE WHEN p.verifier IS NOT NULL THEN 'registered' WHEN p.invite_expires < now() THEN 'expired' ELSE 'invited' END)
      ORDER BY p.name), '[]'::jsonb))
    FROM project_roles r JOIN people p ON p.id = r.person_id WHERE r.project_id = p_project $f$;

  -- p_again: a pessoa perdeu a senha ou o convite. A senha antiga deixa de valer
  CREATE FUNCTION {{schema}}.owner_invite(p_project UUID, p_name TEXT, p_email TEXT, p_code TEXT, p_days INTEGER, p_again BOOLEAN) RETURNS JSONB
    LANGUAGE plpgsql SECURITY DEFINER SET search_path = {{schema}}, pg_temp
    AS $f$
  DECLARE r people%ROWTYPE; had BOOLEAN;
  BEGIN
    IF btrim(p_name) = '' OR lower(btrim(p_email)) !~ '^[^@[:space:]]+@[^@[:space:]]+$' OR length(p_code) < 12 THEN
      RETURN jsonb_build_object('status', 'refused');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM projects WHERE id = p_project) THEN RETURN jsonb_build_object('status', 'project'); END IF;
    INSERT INTO people (name, email) VALUES (btrim(p_name), lower(btrim(p_email))) ON CONFLICT (email) DO NOTHING;
    SELECT * INTO r FROM people WHERE email = lower(btrim(p_email)) FOR UPDATE;
    had := r.verifier IS NOT NULL;
    -- trocar a senha de alguem por aqui daria acesso aos outros projetos dessa pessoa
    IF r.verifier IS NOT NULL AND p_again AND EXISTS (SELECT 1 FROM project_roles WHERE person_id = r.id AND project_id <> p_project) THEN
      RETURN jsonb_build_object('status', 'shared', 'name', r.name);
    END IF;
    INSERT INTO project_roles VALUES (p_project, r.id, 'approver') ON CONFLICT DO NOTHING;
    IF r.verifier IS NOT NULL AND NOT p_again THEN RETURN jsonb_build_object('status', 'registered', 'name', r.name); END IF;
    UPDATE people SET invite_hash = approval_hash(p_code), invite_expires = now() + make_interval(days => greatest(1, least(p_days, 30))),
      verifier = NULL, salt = NULL, rounds = NULL WHERE id = r.id;
    DELETE FROM person_sessions WHERE person_id = r.id;
    INSERT INTO people_events (person_id, kind) VALUES (r.id, CASE WHEN had THEN 'invited_again' ELSE 'invited' END);
    RETURN jsonb_build_object('status', 'invited', 'name', r.name);
  END $f$;

  -- o pedido leva a lista de quem aprova: quem saiu dela perde o papel
  CREATE FUNCTION {{schema}}.owner_send(p_project UUID, p_name TEXT, p_version INTEGER, p_print TEXT, p_by TEXT, p_document JSONB,
    p_emails JSONB) RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = {{schema}}, pg_temp
    AS $f$
  DECLARE k UUID;
  BEGIN
    PERFORM 1 FROM projects WHERE id = p_project FOR UPDATE;
    IF NOT FOUND THEN RETURN jsonb_build_object('status', 'project'); END IF;
    DELETE FROM project_roles r USING people p WHERE r.project_id = p_project AND p.id = r.person_id
      AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements_text(p_emails) e WHERE lower(btrim(e)) = p.email);
    IF NOT EXISTS (SELECT 1 FROM project_roles WHERE project_id = p_project) THEN RETURN jsonb_build_object('status', 'people'); END IF;
    SELECT id INTO k FROM approval_requests WHERE project_id = p_project AND closed_at IS NULL AND version = p_version AND print = p_print;
    IF k IS NOT NULL THEN RETURN jsonb_build_object('status', 'ok', 'id', k); END IF;
    UPDATE approval_requests SET closed_at = now(), closed_reason = 'version' WHERE project_id = p_project AND closed_at IS NULL;
    INSERT INTO approval_requests (project_id, project_name, version, print, sent_by, document)
      VALUES (p_project, p_name, p_version, p_print, p_by, p_document) RETURNING id INTO k;
    RETURN jsonb_build_object('status', 'ok', 'id', k);
  END $f$;

  CREATE FUNCTION {{schema}}.owner_cancel(p_project UUID) RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$
  BEGIN
    PERFORM 1 FROM projects WHERE id = p_project FOR UPDATE;
    UPDATE approval_requests SET closed_at = now(), closed_reason = 'cancelled' WHERE project_id = p_project AND closed_at IS NULL;
    RETURN jsonb_build_object('status', 'ok');
  END $f$;

  CREATE FUNCTION {{schema}}.owner_answers(p_project UUID) RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path = {{schema}}, pg_temp
    AS $f$
    SELECT jsonb_build_object('status', 'ok', 'items', coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'version', q.version, 'print', q.print,
      'name', a.person_name, 'email', p.email, 'decision', a.decision, 'reason', a.reason, 'comments', a.comments,
      -- a pessoa ja tinha senha e quem conduz o projeto pediu outra: fica dito junto da resposta
      'again', (SELECT extract(epoch FROM max(e.at))::bigint FROM people_events e WHERE e.person_id = a.person_id AND e.kind = 'invited_again' AND e.at < a.answered_at),
      'at', extract(epoch FROM a.answered_at)::bigint) ORDER BY a.id), '[]'::jsonb))
    FROM approval_answers a JOIN approval_requests q ON q.id = a.request_id JOIN people p ON p.id = a.person_id
    WHERE q.project_id = p_project $f$;

  -- por padrao o PostgreSQL deixa qualquer um chamar uma funcao nova
  FOR F IN SELECT p.oid::regprocedure::text FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = (parse_ident('{{schema}}'))[1] AND p.proname ~ '^(approval|approver|owner)_' LOOP
    EXECUTE 'REVOKE ALL ON FUNCTION ' || F || ' FROM PUBLIC';
  END LOOP;
END
$mig$
