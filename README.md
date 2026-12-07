# CRM des setters — L'Institut Digital

Back-office des setters de L'Institut Digital (académie du e-commerce et du digital).
Le parcours : page de vente → formulaire → paiement unique de **14,99 €** sur Whop (accès +
appel de lancement) → un setter passe l'appel de lancement dans les 10 minutes → accès à
l'espace membre, et éventuellement vente d'un abonnement.

Un seul fichier (`index.html`), sans build : Vercel le sert tel quel. Il lit et écrit dans
**la base Supabase de L'Institut Digital**, la même que la page de vente et l'espace membre.
Charte : celle de la page de vente (noir #0a0a0a, dégradé violet → magenta #a855f7 →
#e935e3, Space Grotesk pour les titres, Inter pour le texte, polices servies en local).

**État : tout est en local.** Le projet Supabase n'existe pas encore ; rien n'est en ligne.
Ce qui reste à brancher : `A-COMPLETER.md`.

```
index.html                       le CRM (HTML, CSS, JS)
rapport.html                     le rapport sans connexion (rapport.html#<clé>)
img/, fonts/                     favicon, Space Grotesk et Inter (servis avec le site)
supabase/INSTALLATION.sql        toute la base : leads, CRM, paiement Whop, espace membre (unique, rejouable)
supabase/functions/whop-webhook  la fonction qui reçoit les paiements Whop
supabase/remise-a-zero.sql       vide les données de test
scripts/creer-comptes.mjs        crée le premier admin et les comptes de l'équipe
scripts/equipe.exemple.json      modèle de la liste de l'équipe (la vraie : scripts/equipe.json, hors git)
scripts/installation-admin.exemple.sql  droits admin d'un compte créé à la main
scripts/generer-a-coller.sh      fabrique scripts/installation-a-coller.sql (base + admin, hors git)
scripts/cle-rapport.mjs          tire la clé du rapport
docs/CONTRAT-BASE.md             ce que l'espace membre et la page attendent de la base
docs/TESTS.md, docs/tests/       les tests de la base sur un Postgres local
A-COMPLETER.md                   ce qu'il reste à fournir ou à décider
```

## Le parcours d'un lead

1. **Opt-in.** Le formulaire de la page de vente insère le lead (clé anon, `id` généré par la
   page, `source = 'institut-digital'`). La base le range dans le vivier `optin` : formulaire
   rempli, accès pas encore payé. Il apparaît dans l'onglet **Opt-in** du CRM, pastille
   « Non payé », sans sonnerie. Toute l'équipe voit les opt-in libres et peut en prendre un
   pour le relancer.
2. **Paiement.** La page ouvre le paiement Whop de 14,99 € avec `metadata.lead_id`. Quand
   Whop confirme, la fonction `whop-webhook` appelle `whop_paiement_recu` : `paye_at` est
   posé et le lead passe dans **Leads du jour**, pastille « Payé 14,99 € », sonnerie, compte à
   rebours de 10 minutes qui part du paiement. La page merci vérifie le paiement avec
   `paiement_confirme`.
3. **Appel de lancement.** La fiche affiche « Appel de lancement à passer » (puis « passé »
   dès qu'un appel est compté). Le premier setter qui prend le lead l'a pour lui.
4. **Accès.** Dans la fiche, **Créer l'accès** : invitation à usage unique (14 jours),
   formule « Accès 14,99 € » pour un lead payé, ou celle de l'abonnement s'il en vend un.
   Lien `ESPACE_URL/bienvenue/<jeton>` à copier ou à envoyer par WhatsApp ou e-mail.
5. **Abonnement (facultatif).** Le setter peut vendre une offre d'abonnement (Mensuel
   Builder, Annuel Starter, Annuel Builder). C'est la base qui fixe montant et commission,
   d'après la table `tarifs_offres` — **à zéro tant que les prix ne sont pas fournis**.

Onglets : Leads du jour, Opt-in, Pipeline, Relances, Archive, Dashboard, Classement,
Factures, Rapport, Sources, Présence. Les comptes avec `staff.vues` n'ont que les onglets
listés.

## Installer (quand le projet Supabase existera)

1. Projet Supabase de L'Institut Digital → **SQL Editor** → coller
   `supabase/INSTALLATION.sql` (ou `scripts/installation-a-coller.sql`, qui ajoute les droits
   admin) → **Run**. Rejouable : testé deux fois de suite, et en une seule transaction
   (`docs/TESTS.md`).
2. Authentication → Sign In / Providers → désactiver **Allow new users to sign up**.
3. Renseigner `SUPABASE_URL` et `SUPABASE_ANON` en haut du script d'`index.html` (tant
   qu'ils sont vides, la connexion affiche « Configuration Supabase manquante »), les mêmes
   dans `rapport.html`, dans la page de vente et dans le `.env` de l'espace membre. Puis
   `ESPACE_URL` dans `index.html`, une fois l'espace membre en ligne.
4. Le paiement : déployer `supabase/functions/whop-webhook` avec **Verify JWT désactivé**,
   secret `WHOP_WEBHOOK_SECRET` (donné par Whop), puis dans Whop un webhook
   `payment.succeeded` vers `https://<projet>.supabase.co/functions/v1/whop-webhook`.
5. Le premier compte admin et l'équipe : copier `scripts/equipe.exemple.json` en
   `scripts/equipe.json`, le remplir (`"role": "admin"` ou `"setter"`), puis :

   ```
   SUPABASE_URL="https://xxxx.supabase.co" SUPABASE_SERVICE_ROLE_KEY="…" node scripts/creer-comptes.mjs
   ```

   Chaque compte reçoit un mot de passe de 20 caractères tiré au hasard, jamais dérivé du
   prénom, écrit dans `scripts/comptes.csv` (ignoré par git, jamais mis en ligne) : les
   distribuer, puis supprimer le fichier. La clé service_role se passe dans la commande et
   ne s'écrit nulle part.
6. Le rapport : `node scripts/cle-rapport.mjs`, puis la ligne SQL affichée. Le lien est
   `https://<adresse du CRM>/rapport.html#<clé>`.
7. Avant d'ouvrir au public : `supabase/remise-a-zero.sql` efface les leads et paiements
   de test.

Mise en ligne : Vercel, sans build. `.vercelignore` exclut `scripts/`, `supabase/`, `docs/`,
`captures/`, `README.md` et `A-COMPLETER.md` : seuls `index.html`, `rapport.html`, `img/` et
`fonts/` sont servis.

## Aperçu local

```
python3 -m http.server 8261 --bind 127.0.0.1
```

puis http://127.0.0.1:8261 (écran de connexion ; sans projet Supabase, la connexion
affiche « Configuration Supabase manquante »).
