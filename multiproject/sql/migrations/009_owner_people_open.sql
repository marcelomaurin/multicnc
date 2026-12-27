-- quem conduz tambem ve qual versao esta esperando resposta no banco
CREATE OR REPLACE FUNCTION {{schema}}.owner_people(p_project UUID) RETURNS JSONB LANGUAGE sql STABLE SECURITY DEFINER
  SET search_path = {{schema}}, pg_temp
  AS $f$
  SELECT jsonb_build_object('status', 'ok',
    'open', (SELECT jsonb_build_object('version', q.version, 'print', q.print) FROM approval_requests q WHERE q.project_id = p_project AND q.closed_at IS NULL),
    'items', coalesce((SELECT jsonb_agg(jsonb_build_object('name', p.name, 'email', p.email,
      'state', CASE WHEN p.verifier IS NOT NULL THEN 'registered' WHEN p.invite_expires < now() THEN 'expired' ELSE 'invited' END)
      ORDER BY p.name) FROM project_roles r JOIN people p ON p.id = r.person_id WHERE r.project_id = p_project), '[]'::jsonb))
$f$
