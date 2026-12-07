-- Ce que le 3e passage d'INSTALLATION.sql ne doit pas changer (formules, dispenses, ventes, paiements, tarifs, réglages).
select (select string_agg(code || '=' || n, ' ' order by code) from (select p.code, count(pm.module_id) n from plans p left join plan_modules pm on pm.plan_code = p.code group by p.code) x) as formules,
       (select count(*) from members where workshop_dispense) as dispenses,
       (select count(*) from members where guide_fait_at is not null) as guides_faits,
       (select string_agg(email || ':' || vivier || ':' || (paye_at is not null) || ':' || status || ':' || cash_collecte || ':' || commission, ' ' order by email) from leads) as leads,
       (select string_agg(statut || '=' || prix || '/' || taux, ' ' order by statut) from tarifs_offres) as tarifs,
       (select count(*) from whop_paiements) as paiements,
       (select count(*) from invites) as invitations,
       (select string_agg(jour || ':' || titre || ':' || coalesce(length(prompt), 0), ' ' order by jour) from workshop_jours) as jours,
       (select count(*) || '/' || count(rdv_at) from leads) as rdv, (select count(*) from dispos) as dispos,
       (select modules_avant_j3 || '/' || jour_deblocage from workshop_reglages) as reglage;
