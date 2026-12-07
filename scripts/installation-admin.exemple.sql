-- =====================================================================
--  L'Institut Digital — donner les droits admin à un compte déjà créé
--  1. Supabase → Authentication → Users → Add user (e-mail + mot de passe,
--     « Auto Confirm User » coché). Le mot de passe ne passe jamais ici.
--  2. Remplacer l'adresse ci-dessous, coller dans le SQL Editor → Run.
--  Rejouable. Copie de travail : scripts/installation-admin.sql (ignorée par git).
-- =====================================================================
insert into public.staff (user_id, first_name, role, equipe, equipes, actif)
select id, 'Martin', 'admin', 'starter', array['starter'], true
from auth.users where email = '[À FOURNIR : adresse de l''admin]'
on conflict (user_id) do update set role = 'admin', equipe = 'starter', equipes = array['starter'], actif = true;

select coalesce((select string_agg(first_name || ' (' || role || ')', ', ') from public.staff),
                'AUCUN ADMIN : crée le compte dans Authentication, corrige l''adresse, puis relance') as equipe;
