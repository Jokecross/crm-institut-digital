# À compléter — CRM de L'Institut Digital

## Branchements (rien n'est en ligne, aucun projet Supabase créé : accord de Martin requis)
- [ ] **Projet Supabase de L'Institut Digital** à créer, puis `supabase/INSTALLATION.sql`
      (ou `scripts/installation-a-coller.sql`, régénéré par `bash scripts/generer-a-coller.sh`)
      dans le SQL Editor. Désactiver « Allow new users to sign up ».
- [ ] `SUPABASE_URL` et `SUPABASE_ANON` en haut du script d'`index.html` `[À FOURNIR]` (vides).
- [ ] `SUPABASE_URL` et `SUPABASE_ANON_KEY` dans `rapport.html` `[À FOURNIR]` (vides).
- [ ] Les mêmes dans la page de vente et dans le `.env` de l'espace membre.
- [ ] `ESPACE_URL` dans `index.html` : l'adresse de l'espace membre une fois en ligne `[À FOURNIR]`.
      Tant qu'elle est vide, le CRM ne fabrique pas de lien d'accès.
- [ ] Adresse du CRM (domaine Vercel) `[À FOURNIR]`, pour le lien du rapport.
- [ ] Clé du rapport : `node scripts/cle-rapport.mjs`, puis la ligne SQL affichée.
- [ ] Après les essais : `supabase/remise-a-zero.sql`.

## Paiement Whop (14,99 €)
- [ ] Plan Whop à 14,99 € `[À FOURNIR : plan_…]` (côté page de vente).
- [ ] Déployer `supabase/functions/whop-webhook` (Verify JWT **désactivé**), secret
      `WHOP_WEBHOOK_SECRET` `[À FOURNIR : ws_… donné par Whop]`.
- [ ] Dans Whop : webhook `payment.succeeded` → `https://<projet>.supabase.co/functions/v1/whop-webhook`.
- [ ] Facultatif : `META_PIXEL_ID` + `META_CAPI_TOKEN` pour envoyer l'achat à Meta côté serveur
      (même identifiant d'événement `paye-<lead>` que le pixel de la page).
- [ ] Un vrai paiement de test : le lead doit passer d'Opt-in aux Leads du jour, pastille
      « Payé 14,99 € », et la page merci afficher « Paiement confirmé ».
- [ ] Les remboursements Whop ne sont pas suivis par le CRM (le lead reste « payé »).

## L'offre
- [ ] **Prix et commissions des abonnements** `[À FOURNIR]` : table `tarifs_offres`, à zéro.
      Le modèle d'origine vendait Mensuel Builder / Annuel Starter / Annuel Builder ; montants
      retirés. Une fois connus, dans le SQL Editor (exemple, valeurs à remplacer) :
      ```sql
      update public.tarifs_offres set prix = 200, taux = 0.10 where statut = 'monthly';
      update public.tarifs_offres set prix = 250, taux = 0.125 where statut = 'yearly';
      update public.tarifs_offres set prix = 475, taux = 0.15 where statut = 'yearly_builder';
      update public.leads set cash_collecte = cash_collecte where status::text in ('monthly','yearly','yearly_builder');
      ```
      Le CRM relit ces valeurs à la connexion. Si les noms des offres changent, les libellés
      sont dans `STATUTS` (index.html) et `tarifs_offres.libelle`.
- [ ] **À VALIDER** : la formule « Accès 14,99 € » (`acces`) ouvre les modules 1 à 20 de
      l'espace membre. Si l'accès payé doit ouvrir moins : `update public.plans set
      dernier_module = … where code = 'acces'; select * from public.formules_recalculer();`
- [ ] À VALIDER : formules des abonnements dans l'espace membre (Mensuel Builder 1-8, Annuel
      Starter 1-14, Annuel Builder 1-20) et le rythme (1 module avant le jour 3, tout au jour 3).
- [ ] Workshop : titres « Jour N [À FOURNIR] », résumés et prompts à saisir dans le
      back-office de l'espace membre (le parcours d'origine portait sur un autre métier).
- [ ] Offre d'accompagnement de fin de programme (`prochaines_etapes`, éteinte) `[À COMPLÉTER]`.
- [ ] Devise : les abonnements s'affichent en $ (comme le modèle), l'accès en €. À confirmer.

## L'équipe
- [ ] Setters `[À FOURNIR : prénoms et adresses e-mail]` → `scripts/equipe.json` (copie de
      `equipe.exemple.json`, hors git).
- [ ] Administrateurs `[À FOURNIR]` (l'adresse admin de Martin à confirmer).
- [ ] Horaires des setters `[À FOURNIR]` (la page merci annonce « un coach t'appelle »).
- [ ] Un compte en vue réduite pour le client (onglets choisis) ? → `staff.vues`.

## Réglages du CRM (index.html)
- [ ] Récompenses du classement `[À FOURNIR]` → `RECOMPENSES` (vide = le bloc ne s'affiche pas).
- [ ] Seuils des cartes de taux (55 % de closing, 65 % de connection rate, repris tels quels) à confirmer.

## À décider
- [ ] Les chiffres (Leads du jour, Sources, rapport) ne comptent que les leads **payés**
      (vivier `formulaire`) ; les opt-in non payés n'ont que leur onglet. Faut-il un taux
      « formulaire → paiement » dans Sources ?
- [ ] Les opt-in ne sont pas répartis automatiquement : chacun prend ceux qu'il relance.
- [ ] **Alertes Slack** : laquelle veut-on (lead payé non pris au bout de 10 min ?) `[À FOURNIR]`.
- [ ] Durée de conservation des leads et des enregistrements d'appels (page légale), région
      du projet Supabase.
