#!/bin/bash
# Fabrique scripts/installation-a-coller.sql : toute la base (INSTALLATION.sql)
# suivie des droits admin (installation-admin.exemple.sql), en un seul fichier
# à coller dans le SQL Editor de Supabase. Aucun mot de passe dedans.
# Le fichier produit est ignoré par git (scripts/installation-*.sql).
#   bash scripts/generer-a-coller.sh
set -euo pipefail
ICI="$(cd "$(dirname "$0")" && pwd)"
SORTIE="$ICI/installation-a-coller.sql"
{
  echo "-- L'Institut Digital — base complète + droits admin, à coller dans Supabase → SQL Editor → Run."
  echo "-- Généré par scripts/generer-a-coller.sh le $(date '+%d/%m/%Y %H:%M'). Ne pas modifier à la main."
  echo "-- Avant de lancer : créer le compte admin dans Authentication et remplacer l'adresse"
  echo "-- [À FOURNIR : adresse de l'admin] tout en bas."
  echo
  cat "$ICI/../supabase/INSTALLATION.sql"
  echo
  echo
  cat "$ICI/installation-admin.exemple.sql"
} > "$SORTIE"
grep -qi "on commit drop" "$SORTIE" && { echo "ERREUR : table temporaire « on commit drop » (le SQL Editor valide chaque instruction seule)"; exit 1; }
echo "Écrit : $SORTIE ($(wc -l < "$SORTIE" | tr -d ' ') lignes)"
