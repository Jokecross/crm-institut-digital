-- ============================================================
-- RÉSERVATION D'APPEL — opération de Noël (25, 26, 27 décembre 2026)
-- Page publique /reserver de la page de vente. Les leads choisissent
-- leur créneau ; chaque réservation va au sales libre à cette heure
-- qui a le moins d'appels ce jour-là (égalité entre les sales).
-- Système à part : les dispos habituelles des sales (table dispos)
-- ne sont ni lues ni modifiées.
-- ============================================================

create table if not exists public.resa_plages (
  id         bigserial primary key,
  campagne   text        not null,
  setter_id  uuid        not null references public.staff(user_id) on delete cascade,
  debut_at   timestamptz not null,            -- premier appel
  fin_at     timestamptz not null,            -- fin du dernier appel
  created_at timestamptz not null default now(),
  check (fin_at > debut_at),
  unique (campagne, setter_id, debut_at)
);
alter table public.resa_plages enable row level security;
revoke all on public.resa_plages from anon, authenticated;

-- Les sales libres à un créneau : dans une plage de la campagne, créneau
-- aligné sur la demi-heure de la plage, et pas déjà pris par un appel.
create or replace function public.resa_setters_libres(p_campagne text, p_debut timestamptz)
returns setof uuid
language sql stable security definer set search_path = public
as $$
  select distinct p.setter_id
  from public.resa_plages p
  join public.staff s on s.user_id = p.setter_id and s.actif
  where p.campagne = p_campagne
    and p_debut >= p.debut_at
    and p_debut + interval '30 minutes' <= p.fin_at
    and (extract(epoch from (p_debut - p.debut_at))::bigint % 1800) = 0
    and not exists (
      select 1 from public.leads l
      where l.setter_id = p.setter_id
        and l.rdv_at is not null and l.rdv_annule_at is null
        and l.rdv_at < p_debut + interval '30 minutes'
        and coalesce(l.rdv_fin_at, l.rdv_at + interval '30 minutes') > p_debut);
$$;
revoke execute on function public.resa_setters_libres(text, timestamptz) from public, anon, authenticated;

-- Le calendrier affiché sur la page : chaque créneau à venir, libre ou complet.
create or replace function public.resa_creneaux(p_campagne text default 'noel')
returns jsonb
language sql stable security definer set search_path = public
as $$
  with pas as (
    select distinct g as debut
    from public.resa_plages p,
         generate_series(p.debut_at, p.fin_at - interval '30 minutes', interval '30 minutes') g
    where p.campagne = p_campagne
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'debut', pas.debut,
           'libre', exists (select 1 from public.resa_setters_libres(p_campagne, pas.debut)))
         order by pas.debut), '[]'::jsonb)
  from pas
  where pas.debut > now() + interval '10 minutes';
$$;
revoke execute on function public.resa_creneaux(text) from public;
grant execute on function public.resa_creneaux(text) to anon, authenticated;

-- La réservation. Le lead est retrouvé par son numéro (9 derniers chiffres),
-- sinon par son e-mail ; s'il n'existe pas, il est créé.
create or replace function public.resa_reserver(
  p_prenom text, p_nom text, p_tel text, p_email text, p_debut timestamptz,
  p_campagne text default 'noel')
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_tel   text := regexp_replace(coalesce(p_tel, ''), '\D', '', 'g');
  v_email text := lower(nullif(trim(coalesce(p_email, '')), ''));
  v_lead  public.leads%rowtype;
  qui     uuid;
  j0      timestamptz := date_trunc('day', p_debut at time zone 'Europe/Paris') at time zone 'Europe/Paris';
  c0      timestamptz;
  c1      timestamptz;
begin
  if char_length(trim(coalesce(p_prenom, ''))) not between 1 and 80 then
    raise exception 'Indique ton prénom.' using errcode = 'P0001';
  end if;
  if char_length(v_tel) not between 9 and 15 then
    raise exception 'Ton numéro de téléphone semble incomplet.' using errcode = 'P0001';
  end if;
  if v_email is not null and (v_email !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]{2,}$' or char_length(v_email) > 160) then
    v_email := null;
  end if;
  if p_debut <= now() + interval '10 minutes' then
    return jsonb_build_object('ok', false, 'raison', 'pris');
  end if;

  perform pg_advisory_xact_lock(hashtext('resa:' || p_campagne));

  select * into v_lead from public.leads l
  where right(regexp_replace(l.phone, '\D', '', 'g'), 9) = right(v_tel, 9)
  order by (l.paye_at is not null) desc, (l.equipe = 'starter') desc, l.created_at desc
  limit 1 for update;
  if v_lead.id is null and v_email is not null then
    select * into v_lead from public.leads l
    where lower(l.email) = v_email
    order by (l.paye_at is not null) desc, (l.equipe = 'starter') desc, l.created_at desc
    limit 1 for update;
  end if;

  -- Un appel déjà prévu : on ne le déplace pas en silence.
  if v_lead.id is not null and v_lead.rdv_at > now() and v_lead.rdv_annule_at is null then
    return jsonb_build_object('ok', false, 'raison', 'deja', 'debut', v_lead.rdv_at,
      'prenom', (select first_name from public.staff where user_id = v_lead.setter_id));
  end if;

  select min(debut_at), max(fin_at) into c0, c1 from public.resa_plages where campagne = p_campagne;

  select x.sid into qui
  from public.resa_setters_libres(p_campagne, p_debut) as x(sid)
  order by
    (select count(*) from public.leads l
      where l.setter_id = x.sid and l.rdv_annule_at is null
        and l.rdv_at >= j0 and l.rdv_at < j0 + interval '1 day'),
    (select count(*) from public.leads l
      where l.setter_id = x.sid and l.rdv_annule_at is null
        and l.rdv_at >= c0 and l.rdv_at < c1),
    random()
  limit 1;

  if qui is null then
    return jsonb_build_object('ok', false, 'raison', 'pris');
  end if;

  if v_lead.id is null then
    insert into public.leads (first_name, last_name, phone, email, source, page_url, vivier, equipe,
                              setter_id, rdv_at, rdv_fin_at, rdv_reserve_at)
    values (left(trim(p_prenom), 80), left(nullif(trim(coalesce(p_nom, '')), ''), 80),
            left(trim(p_tel), 40), v_email, 'reservation-' || p_campagne, 'reserver', 'formulaire', 'starter',
            qui, p_debut, p_debut + interval '30 minutes', now());
  else
    update public.leads set
      setter_id      = qui,
      rdv_at         = p_debut,
      rdv_fin_at     = p_debut + interval '30 minutes',
      rdv_reserve_at = now(),
      rdv_annule_at  = null,
      email          = coalesce(email, v_email)
    where id = v_lead.id;
  end if;

  return jsonb_build_object('ok', true, 'debut', p_debut,
    'prenom', (select first_name from public.staff where user_id = qui));
end;
$$;
revoke execute on function public.resa_reserver(text, text, text, text, timestamptz, text) from public;
grant execute on function public.resa_reserver(text, text, text, text, timestamptz, text) to anon, authenticated;

-- Les plages, heure de Paris (fin = fin du dernier appel ; 21:30 = dernier appel à 21 h).
-- Mises à jour le 24/12 d'après les dispos de l'équipe :
--   25 : Steven toute la journée, Valentin à partir de 17 h.
--   26 et 27 : Steven, Valentin, Arthur B., Alexandre toute la journée ;
--              Giuliano le matin seulement (9 h – 12 h).
-- Rejouable : un compte créé plus tard est ajouté, rien n'est doublé.
delete from public.resa_plages where campagne = 'noel'
  and not exists (select 1 from public.leads where rdv_at > now() and rdv_annule_at is null);
insert into public.resa_plages (campagne, setter_id, debut_at, fin_at)
select 'noel', s.user_id,
       (j.d + j.de) at time zone 'Europe/Paris',
       (j.d + j.a)  at time zone 'Europe/Paris'
from (values
  (date '2026-12-25', time '09:00', time '21:30', 'Steven'),
  (date '2026-12-25', time '17:00', time '21:30', 'Valentin'),
  (date '2026-12-26', time '09:00', time '21:30', 'Steven'),
  (date '2026-12-26', time '09:00', time '21:30', 'Valentin'),
  (date '2026-12-26', time '09:00', time '21:30', 'Arthur'),
  (date '2026-12-26', time '09:00', time '21:30', 'Alexandre'),
  (date '2026-12-26', time '09:00', time '12:00', 'Giuliano'),
  (date '2026-12-27', time '09:00', time '21:30', 'Steven'),
  (date '2026-12-27', time '09:00', time '21:30', 'Valentin'),
  (date '2026-12-27', time '09:00', time '21:30', 'Arthur'),
  (date '2026-12-27', time '09:00', time '21:30', 'Alexandre'),
  (date '2026-12-27', time '09:00', time '12:00', 'Giuliano')
) as j(d, de, a, qui)
join public.staff s on s.first_name = j.qui and s.role = 'setter' and s.actif
on conflict (campagne, setter_id, debut_at) do nothing;
