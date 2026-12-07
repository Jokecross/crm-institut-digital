# Tests de la base

Tout se teste sur un Postgres 16 **local et jetable**, jamais sur le projet Supabase.

```
bash docs/tests/lancer.sh
```

Le script (`docs/tests/lancer.sh`) crée un serveur temporaire (`initdb` dans `$TMPDIR`,
port 55461, socket Unix désactivée), le teste, puis l'arrête et l'efface. `GARDER=1` le
laisse tourner pour fouiller ; `PGBIN` et `PORT` se changent si besoin.

| Fichier | Rôle |
|---|---|
| `docs/tests/stubs-supabase.sql` | bouchons Supabase minimaux : rôles anon / authenticated / service_role, schémas `auth` (users, `uid()`, `role()`, `jwt()`) et `storage` (buckets, objects, `foldername()`), `pgcrypto` dans `extensions`, publication `supabase_realtime`, droits par défaut du schéma public comme Supabase |
| `docs/tests/scenario.sql` | le parcours complet, chaque vérification est un `assert` |
| `docs/tests/verif-donnees.sql` | ce qu'un nouveau passage d'INSTALLATION.sql ne doit pas changer |

## Ce qui est vérifié

1. `INSTALLATION.sql` passe deux fois de suite sur une base vierge, requête par requête.
2. Pareil en **une seule transaction** (`--single-transaction`), comme le SQL Editor de
   Supabase : la valeur d'enum `yearly_builder`, créée dans le même passage, n'est jamais
   comparée autrement qu'en texte.
3. Le scénario (`scenario.sql`) :
   - un admin et deux setters ; une introduction et 20 modules de démonstration, rangés
     tout seuls : Mensuel Builder 8, Annuel Starter 14, Annuel Builder 20 ;
   - la clé anon dépose un lead exactement comme la page (`id` fourni, `last_name = ''`,
     `source = 'institut-digital'`, UTM) et compte deux visites ; elle ne peut ni lire les
     leads, ni déposer un lead attribué, vendu ou déjà payé ;
   - le lead attend en **opt-in** ; le CRM ne peut pas poser `paye_at` ; `paiement_confirme`
     répond `false` ;
   - le webhook Whop (`whop_paiement_recu`, service_role) le rattache par `metadata.lead_id` :
     vivier `formulaire`, `paye_at`, `formulaire_at` ; un webhook rejoué → « deja recu » ;
     refusé à un compte de l'équipe ; `paiement_confirme` répond `true` ;
   - le setter voit le lead payé libre (origine `tiktok`), le prend (premier appel compté) ;
     le second setter arrive trop tard ;
   - tarifs à zéro par défaut (une vente ne rapporte rien), non modifiables par un setter ;
     avec des tarifs de test, vente `yearly_builder` : 475 $ et **71,25 $** imposés par la
     base ; `crm_stats` et `classement_setters` le reflètent ;
   - `creer_acces_espace` : invitation `annuel_builder` (Annuel Builder), même lien si on
     rappelle ; refusée à l'autre setter ;
   - acceptation comme `api/invite-accept` (compte Auth, `members` avec la formule de
     l'invitation, `used_at` / `used_by`) : la fiche élève pointe vers son lead ;
   - l'élève au jour 1 : jour 1 « Jour 1 [À FOURNIR] » ouvert avec ses deux prompts
     (de test), jour 2 avec compte à rebours et **aucun prompt d'un jour fermé renvoyé** ;
     le jour 0 et les secours lisibles par tous ; une capture du jour 0 acceptée, du jour 8
     refusée ; programme fermé tant que le guide n'est pas fini, puis module 1 seul ; une
     leçon fermée n'est pas renvoyée ;
   - deux minuits plus tard (jour 3) : les modules 1 à 20 ouverts ; plafond au jour 7 (élève
     et équipe), le setter lit le prompt du jour 0 ;
   - l'offre passe en `yearly` après l'inscription : la formule de l'élève suit (14
     modules) ; un lien pas encore utilisé est remplacé quand l'offre change (`monthly` →
     `mensuel`, 20 $) ; un paiement sans metadata est rattaché par l'e-mail ;
   - un lead payé sans abonnement reçoit la formule `acces` ; un opt-in non payé n'a pas
     d'accès ; un opt-in pris par un setter disparaît chez les autres ;
   - `stats_sources` (1 visiteur, 2 vues, 3 formulaires payés, 2 ventes) et `rapport_pages` avec
     une clé de test (mauvaise clé refusée) ; `formules_recalculer()`.
4. Troisième passage d'INSTALLATION.sql sur la base remplie : formules, élèves, viviers,
   paiements, ventes, tarifs, réglages et titres restent identiques.
5. `remise-a-zero.sql` vide les leads (et le registre des paiements Whop).

## Dernière exécution (07/12/2026)

```
1. Base vierge, INSTALLATION.sql deux fois de suite (requête par requête)
  ✓ passage-1
  ✓ passage-2
2. Base vierge, deux fois en une seule transaction (comme le SQL Editor de Supabase)
  ✓ transaction-1
  ✓ transaction-2
3. Scénario : opt-in → paiement Whop → setter → vente → commission → invitation → élève
  … (18 étapes)
  ✓ SCÉNARIO OK
4. Troisième passage sur la base remplie : rien ne doit bouger
  ✓ passage-3-avec-donnees
  ✓ données intactes
5. Remise à zéro
  ✓ plus aucun lead
Tout est passé.
```

## Limites

- Les bouchons ne reproduisent ni PostgREST, ni GoTrue, ni le stockage : les appels HTTP du
  CRM, de la page et de l'espace membre ne sont pas testés ici. Les rôles et la RLS, si :
  le scénario se met dans la peau de chacun (`set role` + `request.jwt.claims`).
- Les fonctions `security definer` appartiennent ici à un superutilisateur ; sur Supabase,
  à `postgres`, qui passe lui aussi outre la RLS.
- La fonction `whop-webhook` (Deno) et la signature Whop ne sont pas testées ici.
- À refaire sur le vrai projet une fois créé : un lead envoyé par la page, un vrai paiement
  Whop de 14,99 € (webhook → Leads du jour, page merci « Paiement confirmé »), sa prise dans
  le CRM, le lien d'accès ouvert dans l'espace membre.
