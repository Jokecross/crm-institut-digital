# Contrat de base — L'Institut Digital

Une seule base Supabase pour la page de vente de L'Institut Digital, le CRM (ce dossier)
et l'espace membre. Elle s'installe avec un seul fichier : `supabase/INSTALLATION.sql`
(rejouable, testé : `docs/TESTS.md`).

Base de départ : la base de nos CRM précédents (template Mexed / Marcuus), **plus** la
mécanique Whop de nos pages payantes, adaptée à l'accès payé de 14,99 € (section L) : vivier opt-in,
`paye_at`, registre `whop_paiements`, `whop_paiement_recu`, `paiement_confirme`, et une
formule `acces`. Les prix des abonnements vivent dans la table `tarifs_offres` (à zéro,
[À FOURNIR]). Le workshop garde sa mécanique (jour 0 + 7 jours) avec des titres
d'attente « Jour N [À FOURNIR] ».

## Ce qui change par rapport au template

| Point | Ce qu'il en est |
|---|---|
| Vivier `optin` | **nouveau** : tout lead inséré avec la clé anon y entre (déclencheur `trg_lead_public_en_optin`), quoi que la page envoie |
| `leads.paye_at`, `leads.whop_payment_id` | **nouveaux**, posés seulement par `whop_paiement_recu` (le CRM et la page ne peuvent pas les écrire : RLS + déclencheur `trg_proteger_paiement`) |
| `whop_paiements` | **nouveau** : registre des webhooks reçus, lisible par les admins |
| `whop_paiement_recu(p jsonb)` | **nouveau**, service_role seulement (fonction `whop-webhook`) |
| `paiement_confirme(p_lead uuid) → boolean` | **nouveau**, anon : pour la page merci |
| Formule `acces` (« Accès 14,99 € », modules 1 à 20, [À VALIDER]) | **nouvelle** : `creer_acces_espace` la donne à un lead payé sans abonnement |
| `tarifs_offres` (statut, libelle, prix, taux) | **nouvelle** : `forcer_tarif` y lit prix et taux ; tout à 0 par défaut |
| `leads.last_name` | une chaîne vide envoyée par la page devient `null` |
| Titres du workshop | « Jour 1 [À FOURNIR] » … « Jour 7 [À FOURNIR] », à remplacer dans le back-office |

## Tables utilisées par l'espace membre

| Table | Colonnes |
|---|---|
| `members` | id, lead_id, email, first_name, last_name, role (`member` \| `setter` \| `admin`), activated_at, plan_code, workshop_debut_at, workshop_dispense, fuseau, guide_etape, guide_fait_at, prompt_recu, tour_fait_at |
| `plans` | code, label, rank, dernier_module |
| `plan_modules` | plan_code, module_id |
| `invites` | token, plan_code, label, created_by, created_at, expires_at (+14 j), used_at, used_by |
| `modules` | id, position, title, description, is_intro, is_bonus |
| `lessons` | id, module_id, position, title, video_path, duration_seconds, vimeo_url, document_path, document_name, avertissement, sous_video (jsonb) |
| `lesson_progress` | member_id, lesson_id, completed_at |
| `workshop_jours` | jour (1..7), titre, resume, video_url, prompt, prompt_2, prompt_2_titre, consignes, etapes (jsonb), updated_at |
| `workshop_reglages` | id = 1, modules_avant_j3 (1), jour_deblocage (3), fuseau (Europe/Paris), bandeau_actif, bandeau_texte, bandeau_lien_texte, prompt_j0, video_systeme_url, prompt_secours, prompts_sos, updated_at |
| `workshop_captures` | member_id, jour (0..7), file_path, file_name, taille, created_at |
| `preuves` | member_id, file_path, file_name, taille, statut, motif, created_at, updated_at |
| `prochaines_etapes` | id = 1, actif, eyebrow, titre, texte, cta_libelle, cta_url, note, updated_at |
| `resources` | id, position, kind (`fichier` \| `prompt`), title, description, file_path, file_name, prompt_text, created_at |
| `tools` | id, position, name, description, promo_code, url, created_at |
| `visionnages` | member_id, lesson_id, duree, vues, pourcentage, maj |
| vue `suivi_workshop` | id, prenom, email, plan_code, activated_at, jour, captures, dernier_jour_depose, derniere_capture_at, jours_de_retard |

Seaux de stockage (privés) : `videos` (vidéos et PDF des leçons, ressources), `preuves`
(preuves et captures du workshop), plus `factures` et `appels` côté CRM.

## Fonctions (RPC) de l'espace membre

`my_modules()`, `is_module_unlocked(p_member, p_module)`, `has_module`, `module_completion`,
`plan_matrix()`, `etat_portes()`, `mon_guide()`, `guide_avancer(p_etape, p_prompt_recu)`,
`guide_termine()`, `tour_termine()`, `workshop_demarrer(p_fuseau)`, `workshop_jour(p_member)`,
`mon_workshop()`, `mon_etat_workshop()`, `visionnage_noter(p_lesson, p_duree, p_secondes)`,
`is_equipe(p_user)`, `is_admin(p_user)`. Mêmes signatures et mêmes colonnes de retour que la
base du template.

## Formules

| Code | Libellé | Modules | Offre vendue dans le CRM |
|---|---|---|---|
| `acces` | Accès 14,99 € | 1 à 20 [À VALIDER] | aucune : le lead a payé l'accès sur la page (`paye_at`) |
| `mensuel` | Mensuel Builder | 1 à 8 | `monthly` (prix et taux dans `tarifs_offres`, [À FOURNIR]) |
| `annuel` | Annuel Starter | 1 à 14 | `yearly` (idem) |
| `annuel_builder` | Annuel Builder | 1 à 20 | `yearly_builder` (idem) |

Les numéros comptent les modules du programme dans l'ordre de `position`, sans les
introductions (`is_intro`) ni les bonus (`is_bonus`). Un module inséré est coché tout seul
dans les formules dont `dernier_module` ≥ son numéro (déclencheur
`trg_module_dans_les_formules`). **Pour le script de données des 20 modules** : insère-les
dans l'ordre des positions, ou termine par

```sql
select * from public.formules_recalculer();   -- SQL Editor (service_role) seulement
```

qui renumérote tout d'un coup (attendu : acces 20, mensuel 8, annuel 14, annuel_builder 20). Les
introductions sont ouvertes à toutes les formules sans ligne dans `plan_modules` ; un bonus
doit être coché à la main dans les formules qui le contiennent.

## Règles d'ouverture (celles du template)

- Jour 1 du workshop ouvert dès l'inscription (`activated_at`, ou `workshop_debut_at` posé
  à la main), un jour de plus à chaque minuit dans le fuseau de l'élève, jusqu'au jour 7.
  L'équipe et les élèves `workshop_dispense` ont les 7 jours. Le jour 0 n'est pas une ligne
  de `workshop_jours` : il est ouvert à tous, son prompt est `workshop_reglages.prompt_j0`
  (lu aussi par le CRM, sous le lien d'accès, et par l'onglet Invitations de l'espace).
- Le programme : l'introduction d'abord (la fin du guide la coche), puis
  `modules_avant_j3` module(s) (1) avant le jour `jour_deblocage` (3), et tous les modules
  de la formule à partir du jour 3. Les bonus s'ouvrent dès l'arrivée.
- Les sept jours en base portent des titres d'attente « Jour N [À FOURNIR] » ; titres,
  résumés et prompts se saisissent dans le back-office de l'espace membre (onglet Workshop).
  Un nouveau passage d'`INSTALLATION.sql` ne les réécrit jamais.

## L'invitation, de la vente à l'inscription

1. Le lead a payé l'accès (14,99 €, `paye_at` posé par le webhook Whop), ou le sales le
   passe en `monthly`, `yearly` ou `yearly_builder` dans le CRM.
2. Le CRM appelle `rpc/creer_acces_espace { p_lead }` → `{ token, plan_code, plan_label,
   expires_at, deja_inscrit }`. La base choisit la formule d'après l'offre vendue, sinon
   `acces` pour un lead payé (refus pour un opt-in non payé), crée l'invitation
   (14 jours, usage unique) et l'écrit dans `leads.invite_token`. Si l'offre change avant
   l'inscription, l'ancien lien est supprimé et un nouveau part ; après l'inscription, la
   formule de l'élève suit l'offre.
3. Le lien envoyé est `${ESPACE_URL}/bienvenue/<token>`.
4. `api/invite-accept` de l'espace membre (celui du template, clé service_role) :
   lit `invites` (token, plan_code, used_at, expires_at), crée le compte Auth, `upsert`
   `members` { id, email, first_name, last_name, plan_code }, puis met `used_at` et `used_by`
   sur l'invitation. Le déclencheur `trg_invitation_acceptee` relie alors `members.lead_id`
   au lead.

## Ce que la page de vente utilise

1. Au clic « Obtenir l'accès » : `POST /rest/v1/leads` avec la clé anon et
   `Prefer: return=minimal` (la clé anon ne peut pas relire), corps :
   `{ id (uuid généré par la page), first_name, last_name: '', email, phone (E.164),
   page_url, source: 'institut-digital', ref, utm_source, utm_medium, utm_campaign,
   utm_content, utm_term }`. Les colonnes `ref` et `utm_*` font 120 caractères au plus.
   La base range le lead dans le vivier `optin` ; la règle d'insertion refuse tout lead
   attribué, vendu, déjà payé ou avec un accès.
2. Checkout Whop intégré (plan de 14,99 € [À FOURNIR]) avec
   `metadata { lead_id, prenom, whatsapp, email }` et `returnUrl = merci.html?lead=<id>`.
3. Le webhook Whop (`supabase/functions/whop-webhook`, événement `payment.succeeded`)
   appelle `whop_paiement_recu` : rattachement par `metadata.lead_id`, sinon par l'e-mail
   sur l'opt-in le plus récent ; le lead passe dans `formulaire` (Leads du jour, 10 minutes
   qui partent du paiement), `paye_at` est posé, l'heure du formulaire reste dans
   `formulaire_at`. Un webhook rejoué ne compte qu'une fois.
4. La page merci appelle `POST /rest/v1/rpc/paiement_confirme { p_lead }` → `true` /
   `false` (anon), et n'apprend rien d'autre.
5. `rpc/visite_compter { p_visiteur uuid, p_origine text }` (anon), pour l'onglet Sources.

Les chiffres (Leads du jour, Sources, rapport) ne comptent que le vivier `formulaire`,
donc les leads **payés** ; les opt-in non payés ont leur onglet dans le CRM.
