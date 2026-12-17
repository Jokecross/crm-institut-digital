-- =====================================================================
--  Scénario de test de la base de L'Institut Digital, sur un Postgres LOCAL seulement
--  (voir docs/TESTS.md, lancé depuis docs/tests/). Jamais sur le projet Supabase en service : il
--  crée des comptes, des leads et des modules de démonstration.
--
--  Chaque vérification est un `assert` : la première qui échoue arrête
--  tout (psql -v ON_ERROR_STOP=1).
-- =====================================================================

\set ON_ERROR_STOP 1
\pset footer off

-- Les personnes du test (identifiants fixes pour s'y retrouver).
\set admin   '''00000000-0000-4000-a000-000000000001'''
\set setter  '''00000000-0000-4000-a000-000000000002'''
\set setter2 '''00000000-0000-4000-a000-000000000003'''
\set eleve   '''00000000-0000-4000-a000-000000000004'''
-- L'identifiant que la page de vente génère elle-même pour le lead.
\set lead1   '''11111111-0000-4000-a000-0000000000c1'''

-- Les jours du CRM sont ceux de Paris, quel que soit le fuseau de la machine.
\set auj '(now() at time zone ''Europe/Paris'')::date'

-- Se mettre dans la peau de quelqu'un, comme le ferait PostgREST.
create or replace function pg_temp.etre(p_role text, p_sub uuid default null) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('role', p_role, 'sub', p_sub)::text, false);
  execute format('set role %I', p_role);
end $$;

\echo '--- 0. L''équipe : un admin, deux setters (comme scripts/creer-comptes.mjs)'
insert into auth.users (id, email) values
  (:admin,   'admin@test.local'),
  (:setter,  'setter1@test.local'),
  (:setter2, 'setter2@test.local');
insert into public.staff (user_id, first_name, role, equipe, equipes) values
  (:admin,   'Admin',   'admin',  'starter', '{starter}'),
  (:setter,  'Setter',  'setter', 'starter', '{starter}'),
  (:setter2, 'Setter2', 'setter', 'starter', '{starter}');
-- Le déclencheur staff_vers_membre leur ouvre aussi l'espace membre.
do $$ begin
  assert (select count(*) from public.members where role in ('admin','setter')) = 3,
    'les comptes du CRM doivent avoir une fiche members';
end $$;

\echo '--- 0 bis. Le contenu de démonstration : une intro et 20 modules d''une leçon'
insert into public.modules (position, title, is_intro) values (0, 'Bienvenue (démo)', true);
insert into public.modules (position, title)
select n, 'Module ' || n || ' (démo)' from generate_series(1, 20) n;
insert into public.lessons (module_id, position, title)
select id, 1, 'Leçon de ' || title from public.modules;
select p.code, p.label, count(pm.module_id) as modules,
       min(m.position) as du, max(m.position) as au
  from public.plans p
  left join public.plan_modules pm on pm.plan_code = p.code
  left join public.modules m on m.id = pm.module_id
 group by p.code, p.label, p.rank order by p.rank;
do $$ begin
  assert (select count(*) from public.plan_modules where plan_code = 'mensuel') = 8, 'Mensuel Builder = modules 1 à 8';
  assert (select count(*) from public.plan_modules where plan_code = 'annuel') = 14, 'Annuel Starter = modules 1 à 14';
  assert (select count(*) from public.plan_modules where plan_code = 'annuel_builder') = 20, 'Annuel Builder = modules 1 à 20';
  assert (select count(*) from public.plans) = 3, 'trois formules seulement';
  assert (select string_agg(statut || '=' || prix || '/' || taux, ' ' order by statut) from public.tarifs_offres)
         = 'monthly=200.00/0.0900 yearly=250.00/0.1200 yearly_builder=475.00/0.1400', 'tarifs par défaut 200 / 250 / 475';
  assert (select count(*) from public.workshop_jours) = 7, 'le workshop a 7 jours (le jour 0 n''est pas une ligne)';
  assert (select min(jour) || '-' || max(jour) from public.workshop_jours) = '1-7', 'les jours 1 à 7';
end $$;

\echo '--- 1. La page de vente dépose un lead (clé anon), avec son propre id'
select pg_temp.etre('anon');
-- Exactement ce que la page envoie (Prefer: return=minimal : aucune lecture).
insert into public.leads (id, first_name, last_name, email, phone, page_url, source,
                          ref, utm_source, utm_medium, utm_campaign, utm_content, utm_term)
values (:lead1, 'Camille', '', 'camille@test.local', '+33612345678',
        'https://exemple.test/?utm_source=tiktok&utm_campaign=c1', 'institut-digital',
        null, 'tiktok', null, 'c1', null, null);
select public.visite_compter('11111111-1111-4111-a111-111111111111', 'tiktok');
select public.visite_compter('11111111-1111-4111-a111-111111111111', 'tiktok');
do $$ begin
  begin
    perform count(*) from public.suivi_workshop;
    raise exception 'anon ne doit pas pouvoir lire le suivi des élèves';
  exception when insufficient_privilege then null;
  end;
end $$;
-- Interdit : lire les leads, ou en déposer un déjà attribué.
do $$ begin
  begin
    perform count(*) from public.leads;
    raise exception 'anon ne doit pas pouvoir lire leads';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.leads (first_name, last_name, email, phone, source, setter_id)
    values ('X', 'Y', 'x@test.local', '+33600000000', 'institut-digital', '00000000-0000-4000-a000-000000000002');
    raise exception 'anon ne doit pas pouvoir attribuer un lead';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.leads (first_name, last_name, email, phone, source, status)
    values ('X', 'Y', 'x@test.local', '+33600000000', 'institut-digital', 'yearly_builder');
    raise exception 'anon ne doit pas pouvoir déposer une vente';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.leads (first_name, last_name, email, phone, source, paye_at)
    values ('X', 'Y', 'x@test.local', '+33600000000', 'institut-digital', now());
    raise exception 'anon ne doit pas pouvoir se déclarer payé';
  exception when insufficient_privilege then null;
  end;
  assert public.paiement_confirme('11111111-0000-4000-a000-0000000000c1') = false, 'pas encore payé';
end $$;
reset role;

\echo '--- 1 bis. Pas encore payé : le lead attend en opt-in, visible de toute l''équipe'
select pg_temp.etre('authenticated', :setter2);
do $$ begin
  assert (select vivier from public.leads where email = 'camille@test.local') = 'optin', 'formulaire rempli = opt-in';
  assert (select count(*) from public.leads where vivier = 'formulaire' and setter_id is null) = 0,
    'rien dans les Leads du jour avant le paiement';
  -- Le CRM ne peut pas déclarer un paiement.
  update public.leads set paye_at = now(), whop_payment_id = 'faux' where email = 'camille@test.local';
  assert (select paye_at is null and whop_payment_id is null from public.leads where email = 'camille@test.local'),
    'le CRM ne pose jamais paye_at';
end $$;
reset role;

\echo '--- 1 ter. Whop confirme le paiement (fonction whop-webhook, clé service_role)'
select pg_temp.etre('service_role');
select public.whop_paiement_recu(jsonb_build_object(
  'id', 'pay_test_1', 'status', 'paid', 'total', 19.99, 'currency', 'eur',
  'user', jsonb_build_object('email', 'camille@test.local'),
  'metadata', jsonb_build_object('lead_id', '11111111-0000-4000-a000-0000000000c1',
                                 'prenom', 'Camille', 'whatsapp', '+33612345678',
                                 'email', 'camille@test.local'))) as webhook_1;
do $$ begin
  assert public.whop_paiement_recu(jsonb_build_object('id', 'pay_test_1')) = 'deja recu', 'un webhook rejoué ne compte qu''une fois';
end $$;
reset role;
select pg_temp.etre('authenticated');
do $$ begin
  begin
    perform public.whop_paiement_recu('{"id":"pay_pirate"}'::jsonb);
    raise exception 'whop_paiement_recu est réservée au serveur';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
select pg_temp.etre('anon');
do $$ begin
  assert public.paiement_confirme('11111111-0000-4000-a000-0000000000c1'), 'la page merci voit le paiement confirmé';
end $$;
reset role;
do $$ begin
  assert (select vivier || ' ' || (paye_at is not null) || ' ' || whop_payment_id || ' ' || (formulaire_at is not null)
            from public.leads where email = 'camille@test.local') = 'formulaire true pay_test_1 true',
    'payé : passe dans les Leads du jour, heure du formulaire gardée';
  assert (select lead_id from public.whop_paiements where id = 'pay_test_1')
         = '11111111-0000-4000-a000-0000000000c1', 'paiement rattaché au lead';
end $$;

\echo '--- 2. Le setter le voit dans les Leads du jour, et le prend'
select pg_temp.etre('authenticated', :setter);
select first_name, source, vivier, equipe, status, setter_id is null as libre, paye_at is not null as paye,
       public.origine_lead(l) as origine
  from public.leads l where vivier = 'formulaire' and setter_id is null;
do $$ begin
  assert (select count(*) from public.leads where vivier = 'formulaire' and setter_id is null
           and paye_at is not null and source = 'institut-digital') = 1, 'le setter doit voir le lead payé libre';
end $$;
-- La prise : le premier qui écrit son nom l'a (même requête que le CRM).
update public.leads set setter_id = auth.uid(), called_at = now()
 where email = 'camille@test.local' and setter_id is null;
do $$ begin
  assert (select dials from public.leads where email = 'camille@test.local') = 1,
    'prendre un lead compte le premier appel';
end $$;
reset role;

\echo '--- 3. Le second setter arrive trop tard'
select pg_temp.etre('authenticated', :setter2);
update public.leads set setter_id = auth.uid()
 where email = 'camille@test.local' and setter_id is null;
do $$ begin
  assert (select setter_id from public.leads where email = 'camille@test.local')
         = '00000000-0000-4000-a000-000000000002', 'le lead reste au premier setter';
end $$;
reset role;

\echo '--- 4. Vente Annuel Builder : tarif et commission posés par la base'
-- Les tarifs se lisent mais ne se changent pas depuis le CRM.
select pg_temp.etre('authenticated', :setter);
do $$ begin
  begin
    update public.tarifs_offres set prix = 1;
    if found then raise exception 'un setter ne doit pas pouvoir changer les tarifs'; end if;
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
select pg_temp.etre('authenticated', :setter);
-- Le navigateur envoie un montant farfelu : la base l'ignore.
update public.leads set status = 'yearly_builder', cash_collecte = 1, commission = 999
 where email = 'camille@test.local';
select first_name, status, cash_collecte, commission, closed_at is not null as vente_datee
  from public.leads where email = 'camille@test.local';
do $$ begin
  assert (select cash_collecte from public.leads where email = 'camille@test.local') = 475, 'Annuel Builder = 475 $';
  assert (select commission from public.leads where email = 'camille@test.local') = 66.50, 'commission 14 % = 66,50 $';
end $$;
select public.crm_stats(null, null, auth.uid(), 'formulaire', 'starter') as mes_chiffres;
select public.classement_setters(:auj, :auj, 'starter') -> 'lignes' -> 0 as premier_du_classement;
do $$ begin
  assert (public.classement_setters((now() at time zone 'Europe/Paris')::date, (now() at time zone 'Europe/Paris')::date, 'starter')
          -> 'lignes' -> 0 ->> 'cash')::numeric = 475, 'le setter est premier du classement avec 475 $';
end $$;
reset role;

\echo '--- 5. Le setter crée l''accès espace membre'
select pg_temp.etre('authenticated', :setter);
select public.creer_acces_espace((select id from public.leads where email = 'camille@test.local')) as acces \gset
\echo :acces
do $$
declare a json; b json;
begin
  a := public.creer_acces_espace((select id from public.leads where email = 'camille@test.local'));
  assert a->>'plan_code' = 'annuel_builder', 'yearly_builder → formule annuel_builder';
  assert a->>'plan_label' = 'Annuel Builder', 'libellé Annuel Builder';
  b := public.creer_acces_espace((select id from public.leads where email = 'camille@test.local'));
  assert a->>'token' = b->>'token', 'rappeler sans changement renvoie la même invitation';
  assert (select invite_token::text from public.leads where email = 'camille@test.local') = a->>'token',
    'le lead garde son invitation';
end $$;
reset role;

\echo '--- 5 bis. Le second setter ne peut pas créer l''accès d''un lead qui n''est pas le sien'
select pg_temp.etre('authenticated', :setter2);
do $$ begin
  begin
    perform public.creer_acces_espace((select id from public.leads where email = 'camille@test.local'));
    raise exception 'un autre setter ne doit pas pouvoir créer cet accès';
  exception when others then
    if sqlerrm not like '%introuvable%' and sqlerrm not like '%pas le tien%' then raise; end if;
  end;
end $$;
reset role;

\echo '--- 6. L''élève accepte l''invitation (ce que fait api/invite-accept, clé service_role)'
-- 6a. auth.admin.createUser
insert into auth.users (id, email, email_confirmed_at) values (:eleve, 'camille@test.local', now());
-- 6b. lecture de l'invitation, puis fiche members avec sa formule
select pg_temp.etre('service_role');
insert into public.members (id, email, first_name, last_name, plan_code)
select :eleve, 'camille@test.local', 'Camille', 'Test', i.plan_code
  from public.invites i
 where i.token = (select invite_token from public.leads where email = 'camille@test.local')
   and i.used_at is null and i.expires_at > now()
on conflict (id) do update set plan_code = excluded.plan_code;
-- 6c. le jeton est brûlé
update public.invites set used_at = now(), used_by = :eleve
 where token = (select invite_token from public.leads where email = 'camille@test.local');
reset role;
do $$ begin
  assert (select plan_code from public.members where email = 'camille@test.local') = 'annuel_builder', 'formule Annuel Builder';
  assert (select lead_id from public.members where email = 'camille@test.local')
         = (select id from public.leads where email = 'camille@test.local'), 'la fiche élève pointe vers son lead';
end $$;

\echo '--- 7. L''élève, jour 1 : l''intro, puis le module 1 seulement'
-- Des prompts de test (les vrais ne sont jamais dans le dépôt) : la base ne
-- doit renvoyer que ceux des jours ouverts.
update public.workshop_jours set prompt = 'PROMPT TEST J' || jour,
       prompt_2 = case when jour in (1, 7) then 'PROMPT TEST J' || jour || ' BIS' end;
update public.workshop_reglages set prompt_j0 = 'PROMPT TEST J0',
       prompts_sos = '{"SOS_BUG": "PROMPT TEST SOS"}'::jsonb where id = 1;
select pg_temp.etre('authenticated', :eleve);
select public.mon_etat_workshop() as etat;
select jour, titre, ouvert, ouvre_le is not null as compte_a_rebours from public.mon_workshop() where jour <= 3;
do $$ begin
  assert public.workshop_jour(auth.uid()) = 1, 'jour 1 dès l''inscription';
  assert (select ouvert from public.mon_workshop() where jour = 1), 'le jour 1 est ouvert';
  assert (select titre from public.mon_workshop() where jour = 1) = 'Jour 1 [À FOURNIR]', 'titre d''attente du jour 1';
  assert not (select ouvert from public.mon_workshop() where jour = 2), 'le jour 2 attend minuit';
  assert (select prompt || ' / ' || prompt_2 from public.mon_workshop() where jour = 1) = 'PROMPT TEST J1 / PROMPT TEST J1 BIS',
    'les deux prompts du jour 1 sont lisibles';
  assert (select count(*) from public.mon_workshop() where jour > 1 and (prompt is not null or prompt_2 is not null)) = 0,
    'aucun prompt d''un jour fermé ne part dans le navigateur';
  assert (select ouvre_le from public.mon_workshop() where jour = 2) is not null, 'le jour 2 a son compte à rebours';
  assert (select prompt_j0 from public.workshop_reglages where id = 1) = 'PROMPT TEST J0', 'le jour 0 est ouvert à tous';
  assert (select prompts_sos ->> 'SOS_BUG' from public.workshop_reglages where id = 1) = 'PROMPT TEST SOS',
    'les secours sont ouverts à tous';
  -- La capture du jour : de 0 à 7, rien au-delà.
  insert into public.workshop_captures (member_id, jour, file_path) values (auth.uid(), 0, auth.uid() || '/j0.png');
  begin
    insert into public.workshop_captures (member_id, jour, file_path) values (auth.uid(), 8, auth.uid() || '/j8.png');
    raise exception 'une capture du jour 8 doit être refusée';
  exception when check_violation then null;
  end;
  assert (select count(*) from public.my_modules()) = 21, 'l''intro et les 20 modules de sa formule';
  assert (select count(*) from public.my_modules() where unlocked and not is_intro) = 0,
    'tant que le guide n''est pas fini, le programme est fermé';
end $$;
select public.guide_termine();   -- la fin du guide coche l'introduction
select "position", title, unlocked from public.my_modules() order by is_intro desc, "position" limit 4;
do $$ begin
  assert (select count(*) from public.my_modules() where unlocked and not is_intro) = 1,
    'avant le jour 3, un seul module (réglage modules_avant_j3 = 1)';
  assert (select count(*) from public.lessons l join public.modules m on m.id = l.module_id
           where m.position = 15) = 0, 'une leçon fermée ne part pas dans le navigateur';
end $$;
reset role;

\echo '--- 8. Deux nuits plus tard (jour 3) : les 20 modules s''ouvrent'
update public.members set activated_at = activated_at - interval '2 days' where id = :eleve;
select pg_temp.etre('authenticated', :eleve);
do $$ begin
  assert public.workshop_jour(auth.uid()) = 3, 'jour 3 après deux minuits';
  assert (select count(*) from public.my_modules() where unlocked and not is_intro) = 20,
    'Annuel Builder : les modules 1 à 20 ouverts au jour 3';
  assert (select count(*) from public.lessons l join public.modules m on m.id = l.module_id
           where m.position = 15) = 1, 'la leçon du module 15 est lisible';
end $$;
select count(*) filter (where unlocked and not is_intro) as modules_ouverts from public.my_modules();
reset role;

\echo '--- 9. Le jour 7 est le dernier'
update public.members set activated_at = activated_at - interval '20 days' where id = :eleve;
select pg_temp.etre('authenticated', :eleve);
do $$ begin
  assert public.workshop_jour(auth.uid()) = 7, 'le workshop plafonne au jour 7';
  assert (select count(*) from public.mon_workshop() where ouvert) = 7, 'les 7 jours ouverts';
  assert (select prompt_2 from public.mon_workshop() where jour = 7) = 'PROMPT TEST J7 BIS', 'les deux prompts du jour 7';
  assert (select count(*) from public.mon_workshop() where ouvre_le is not null) = 0, 'plus de compte à rebours';
end $$;
reset role;
select pg_temp.etre('authenticated', :setter);
do $$ begin
  assert public.workshop_jour(auth.uid()) = 7, 'l''équipe voit les 7 jours';
  assert (select prompt_j0 from public.workshop_reglages where id = 1) = 'PROMPT TEST J0',
    'le setter lit le prompt du jour 0 (CRM, sous le lien d''accès)';
end $$;
reset role;

\echo '--- 10. L''offre change après l''inscription : la formule suit'
select pg_temp.etre('authenticated', :setter);
update public.leads set status = 'yearly' where email = 'camille@test.local';
do $$
declare a json;
begin
  assert (select commission from public.leads where email = 'camille@test.local') = 30.00, 'Annuel Starter : 30 $';
  a := public.creer_acces_espace((select id from public.leads where email = 'camille@test.local'));
  assert (a->>'deja_inscrit')::boolean, 'l''élève est déjà inscrit';
  assert a->>'plan_code' = 'annuel', 'yearly → annuel';
end $$;
reset role;
select pg_temp.etre('authenticated', :eleve);
do $$ begin
  assert (select count(*) from public.my_modules() where not is_intro) = 14, 'Annuel Starter : 14 modules';
end $$;
reset role;

\echo '--- 11. Un lien pas encore utilisé suit lui aussi l''offre (Mensuel Builder)'
select pg_temp.etre('anon');
insert into public.leads (first_name, last_name, email, phone, page_url, source)
values ('Lou', 'Test', 'lou@test.local', '+33698765432', 'https://exemple.test/?ref=demo', 'institut-digital');
reset role;
-- Paiement sans metadata : rattaché par l'e-mail, sur l'opt-in le plus récent.
select pg_temp.etre('service_role');
do $$ begin
  assert public.whop_paiement_recu(jsonb_build_object('id', 'pay_test_2', 'total', jsonb_build_object('amount', 19.99, 'currency', 'eur'),
           'customer_email', 'LOU@test.local')) = 'rattache', 'rattachement par l''e-mail';
end $$;
reset role;

\echo '--- 11 bis. Un paiement venu d''une autre page : lead retrouvé par le numéro, ou créé'
select pg_temp.etre('anon');
insert into public.leads (first_name, last_name, email, phone, source)
values ('Tel', '', 'autre-adresse@test.local', '+41 79 111 22 33', 'institut-digital');
reset role;
select pg_temp.etre('service_role');
do $$
declare n int := (select count(*) from public.leads);
begin
  -- Même numéro, autre e-mail, pas de lead_id : rattaché par le numéro.
  assert public.whop_paiement_recu('{"id":"pay_tel","status":"paid","metadata":{"prenom":"Tel","whatsapp":"+41791112233","email":"x@test.local"}}'::jsonb) = 'rattache', 'rattachement par le numéro';
  assert (select vivier = 'formulaire' and paye_at is not null from public.leads where email = 'autre-adresse@test.local'), 'le payé passe dans les Leads du jour';
  -- Personne de connu : le lead est créé, payé, dans les Leads du jour.
  assert public.whop_paiement_recu('{"id":"pay_inconnu","status":"paid","total":{"amount":"19.99","currency":"eur"},"metadata":{"prenom":"Assia","whatsapp":"+41790000001","email":"assia@test.local"}}'::jsonb) = 'cree', 'lead créé pour un paiement sans formulaire';
  assert (select count(*) from public.leads) = n + 1, 'un seul lead créé';
  assert (select vivier = 'formulaire' and paye_at is not null and whop_payment_id = 'pay_inconnu' and first_name = 'Assia' and phone = '+41790000001'
            from public.leads where email = 'assia@test.local'), 'le lead créé porte le paiement';
  assert (select lead_id is not null from public.whop_paiements where id = 'pay_inconnu'), 'paiement rattaché au lead créé';
  -- Un paiement échoué ne crée rien.
  assert public.whop_paiement_recu('{"id":"pay_echec","status":"failed","metadata":{"email":"echec@test.local"}}'::jsonb) = 'pas paye', 'un échec ne crée pas de lead';
  delete from public.leads where email in ('autre-adresse@test.local', 'assia@test.local');
end $$;
reset role;
select pg_temp.etre('authenticated', :setter);
update public.leads set setter_id = auth.uid() where email = 'lou@test.local' and setter_id is null;
update public.leads set status = 'yearly' where email = 'lou@test.local';
do $$
declare a json; b json;
begin
  a := public.creer_acces_espace((select id from public.leads where email = 'lou@test.local'));
  assert a->>'plan_code' = 'annuel', 'yearly → annuel';
  update public.leads set status = 'monthly' where email = 'lou@test.local';
  assert (select commission from public.leads where email = 'lou@test.local') = 18.00, 'Mensuel Builder : 18 $';
  b := public.creer_acces_espace((select id from public.leads where email = 'lou@test.local'));
  assert b->>'plan_code' = 'mensuel', 'monthly → mensuel';
  assert a->>'token' <> b->>'token', 'nouveau lien pour la nouvelle formule';
end $$;
reset role;
do $$ begin
  assert (select count(*) from public.invites
           where label like 'Lou Test%' ) = 1, 'l''ancien lien non utilisé est supprimé';
end $$;

\echo '--- 11 bis. Payé sans abonnement : pas encore d''accès (il vient avec l''abonnement)'
select pg_temp.etre('anon');
insert into public.leads (first_name, last_name, email, phone, source)
values ('Sam', '', 'sam@test.local', '+33611111111', 'institut-digital'),
       ('Noa', '', 'noa@test.local', '+33622222222', 'institut-digital');
reset role;
select pg_temp.etre('service_role');
select public.whop_paiement_recu('{"id":"pay_test_3","metadata":{"lead_id":"00000000-0000-0000-0000-000000000000"},"customer_email":"sam@test.local"}'::jsonb) as webhook_3;
reset role;
select pg_temp.etre('authenticated', :setter);
-- Un opt-in libre se prend comme un lead du jour.
update public.leads set setter_id = auth.uid() where email in ('sam@test.local', 'noa@test.local') and setter_id is null;
do $$
declare a json;
begin
  begin
    perform public.creer_acces_espace((select id from public.leads where email = 'sam@test.local'));
    raise exception 'payé sans abonnement : pas d''accès';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.creer_acces_espace((select id from public.leads where email = 'noa@test.local'));
    raise exception 'un opt-in non payé ne doit pas avoir d''accès';
  exception when invalid_parameter_value then null;
  end;
  assert (select vivier from public.leads where email = 'noa@test.local') = 'optin', 'Noa reste en opt-in, pris par le setter';
end $$;
reset role;
select pg_temp.etre('authenticated', :setter2);
do $$ begin
  assert (select count(*) from public.leads where email = 'noa@test.local') = 0,
    'un opt-in pris par un setter ne se voit plus chez les autres';
end $$;
reset role;

\echo '--- 11 ter. The Brand Boss : le lead de sa page va dans son équipe et son espace'
select pg_temp.etre('anon');
insert into public.leads (first_name, last_name, email, phone, source)
values ('Bea', '', 'bea@test.local', '+33633333333', 'brand-boss');
select public.visite_compter('22222222-2222-4222-a222-222222222222', 'insta', 'brandboss');
do $$ begin
  begin
    insert into public.leads (first_name, last_name, email, phone, source, equipe)
    values ('Pirate', '', 'pirate@test.local', '+33644444444', 'institut-digital', 'brandboss');
  exception when others then null;
  end;
end $$;
reset role;
do $$ begin
  assert (select equipe from public.leads where email = 'bea@test.local') = 'brandboss', 'source brand-boss → équipe brandboss';
  assert coalesce((select equipe from public.leads where email = 'pirate@test.local'), 'starter') = 'starter', 'le public ne choisit pas son équipe';
  assert (select equipe from public.visites where visiteur = '22222222-2222-4222-a222-222222222222') = 'brandboss', 'visite comptée chez Brand Boss';
end $$;
select pg_temp.etre('authenticated', :setter);
do $$ begin
  assert (select count(*) from public.leads where email = 'bea@test.local') = 0, 'un setter Institut seul ne voit pas Brand Boss';
end $$;
reset role;
select pg_temp.etre('service_role');
select public.whop_paiement_recu('{"id":"pay_bb","status":"paid","metadata":{"email":"bea@test.local"}}'::jsonb) as webhook_bb;
reset role;
do $$ begin
  assert (select vivier = 'formulaire' and paye_at is not null and equipe = 'brandboss' from public.leads where email = 'bea@test.local'), 'payé : Leads du jour Brand Boss';
end $$;
select pg_temp.etre('authenticated', :admin);
update public.leads set status = 'yearly' where email = 'bea@test.local';
do $$
declare a json; s1 json; s2 json;
begin
  a := public.creer_acces_espace((select id from public.leads where email = 'bea@test.local'));
  assert a->>'espace' = 'brandboss', 'lien d''accès vers l''espace Brand Boss';
  assert (select espace from public.invites where token = (a->>'token')::uuid) = 'brandboss', 'invitation marquée Brand Boss';
  s1 := public.stats_sources((now() at time zone 'Europe/Paris')::date, (now() at time zone 'Europe/Paris')::date, 'brandboss');
  assert (s1->'total'->>'visiteurs')::int = 1, 'Sources Brand Boss : 1 visiteur';
  s2 := public.stats_sources((now() at time zone 'Europe/Paris')::date, (now() at time zone 'Europe/Paris')::date);
  assert not exists (select 1 from json_array_elements(s2->'lignes') x where x->>'origine' = 'insta'), 'Sources Institut sans Brand Boss';
end $$;
reset role;
delete from public.invites where espace = 'brandboss';
delete from public.whop_paiements where id = 'pay_bb';
delete from public.leads where email in ('bea@test.local', 'pirate@test.local');
delete from public.visites where equipe = 'brandboss';

\echo '--- 12. Chiffres de l''administrateur : Sources et rapport'
select pg_temp.etre('authenticated', :admin);
select public.stats_sources(:auj, :auj) as sources;
do $$ declare s json := public.stats_sources((now() at time zone 'Europe/Paris')::date, (now() at time zone 'Europe/Paris')::date);
begin
  assert (s -> 'total' ->> 'visiteurs')::int = 1, 'un visiteur compté (deux vues)';
  assert (s -> 'total' ->> 'vues')::int = 2, 'deux vues';
  assert (s -> 'total' ->> 'formulaires')::int = 3, 'trois formulaires payés (Camille, Lou, Sam)';
  assert (s -> 'total' ->> 'ventes')::int = 2, 'deux ventes';
end $$;
select public.crm_stats(null, null, null, 'formulaire', 'starter') as equipe;
reset role;
-- Le rapport sans connexion : une clé de test, son empreinte seule en base.
insert into public.cles_integration (nom, empreinte)
values ('rapport', encode(extensions.digest('cle-de-test-locale', 'sha256'), 'hex'))
on conflict (nom) do update set empreinte = excluded.empreinte;
select pg_temp.etre('anon');
select public.rapport_pages('cle-de-test-locale', :auj, :auj) -> 'total' as rapport_total;
select public.rapport_pages('cle-de-test-locale', :auj, :auj) -> 'formules' as rapport_formules;
do $$ begin
  begin
    perform public.rapport_pages('mauvaise-cle', (now() at time zone 'Europe/Paris')::date, (now() at time zone 'Europe/Paris')::date);
    raise exception 'une mauvaise clé doit être refusée';
  exception when invalid_authorization_specification then null;
  end;
end $$;
reset role;

\echo '--- 13. formules_recalculer() remet les formules d''aplomb'
delete from public.plan_modules where plan_code = 'annuel';
select * from public.formules_recalculer();
do $$ begin
  assert (select count(*) from public.plan_modules where plan_code = 'annuel') = 14, 'Annuel Starter recalculé';
end $$;

\echo '--- 14. Réservation de l''appel de lancement (page merci)'
\set lead2 '''22222222-0000-4000-a000-0000000000c2'''
\set lead3 '''33333333-0000-4000-a000-0000000000c3'''
\set lead4 '''44444444-0000-4000-a000-0000000000c4'''
-- Demain, 10 h - 12 h pour le premier setter, 10 h - 11 h pour le second (heure de Paris).
select pg_temp.etre('authenticated', :setter);
select public.enregistrer_dispo(null, :auj + 1, '10:00', '12:00', 'Europe/Paris') is not null as dispo_setter1;
reset role;
select pg_temp.etre('authenticated', :setter2);
select public.enregistrer_dispo(null, :auj + 1, '10:00', '11:00', 'Europe/Paris') is not null as dispo_setter2;
reset role;
select pg_temp.etre('anon');
insert into public.leads (id, first_name, last_name, email, phone, source, rdv_at)
values (:lead2, 'Rémi', '', 'remi@test.local', '+33611111112', 'institut-digital', now() + interval '2 days'),
       (:lead3, 'Inès', '', 'ines@test.local', '+33611111113', 'institut-digital', null),
       (:lead4, 'Tom',  '', 'tom@test.local',  '+33611111114', 'institut-digital', null);
do $$
declare c jsonb := public.rdv_calendrier();
        dix timestamptz := (((now() at time zone 'Europe/Paris')::date + 1) + time '10:00') at time zone 'Europe/Paris';
begin
  assert (c ->> 'duree')::int = 30, 'appel de 30 min par défaut';
  assert jsonb_array_length(c -> 'creneaux') = 4, 'quatre créneaux : 10 h, 10 h 30, 11 h, 11 h 30';
  assert (public.rdv_etat('22222222-0000-4000-a000-0000000000c2') ->> 'paye')::boolean = false, 'pas encore payé';
end $$;
reset role;
do $$ begin
  assert (select rdv_at is null from public.leads where email = 'remi@test.local'), 'la page ne pose jamais rdv_at';
end $$;
select public.whop_paiement_recu(jsonb_build_object('id', 'pay_rdv_' || n, 'status', 'paid', 'metadata', jsonb_build_object('lead_id', l)))
from (values (2, :lead2::text), (3, :lead3::text), (4, :lead4::text)) v(n, l);
-- 13/12/2026 : plus de réservation de créneau (décision de Martin), la base la refuse au public.
select pg_temp.etre('anon');
do $$ begin
  begin
    perform public.rdv_reserver('22222222-0000-4000-a000-0000000000c2', now() + interval '1 day');
    raise exception 'la réservation doit être fermée au public';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
do $$ begin
  assert (select count(*) from public.leads where rdv_at is not null) = 0, 'aucun rendez-vous posé';
end $$;

\echo 'SCÉNARIO OK'
