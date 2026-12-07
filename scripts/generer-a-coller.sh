#!/bin/bash
# Fabrique scripts/installation-a-coller.sql : toute la base (INSTALLATION.sql)
# en un seul fichier à coller dans le SQL Editor de Supabase. Aucun compte,
# aucun mot de passe dedans : les comptes admin viennent plus tard
# (scripts/installation-admin.exemple.sql ou scripts/creer-comptes.mjs).
# Le fichier produit est ignoré par git (scripts/installation-*.sql).
#   bash scripts/generer-a-coller.sh
set -euo pipefail
ICI="$(cd "$(dirname "$0")" && pwd)"
SORTIE="$ICI/installation-a-coller.sql"
{
  echo "-- L'Institut Digital — base complète, à coller dans Supabase → SQL Editor → Run."
  echo "-- Généré par scripts/generer-a-coller.sh le $(date '+%d/%m/%Y %H:%M'). Ne pas modifier à la main."
  echo "-- Aucun compte ni mot de passe : les admins s'ajoutent ensuite."
  echo
  cat "$ICI/../supabase/INSTALLATION.sql"
} > "$SORTIE"
grep -qi "on commit drop" "$SORTIE" && { echo "ERREUR : table temporaire « on commit drop » (le SQL Editor valide chaque instruction seule)"; exit 1; }
echo "Écrit : $SORTIE ($(wc -l < "$SORTIE" | tr -d ' ') lignes)"
