#!/usr/bin/env bash
# Vérifie que le dossier de l'application Windows contient toutes les
# bibliothèques Visual C++ que citent notium.exe et ses DLL (bug du 24/12/2026).
#
#   tool/check_windows_runtime.sh build/windows/x64/runner/Release
set -euo pipefail

dir=${1:?dossier de l\'application Windows attendu}
if [ ! -f "$dir/notium.exe" ]; then
  echo "notium.exe absent de $dir" >&2
  exit 1
fi

present=$(cd "$dir" && ls | tr '[:upper:]' '[:lower:]')
needed=$(find "$dir" -maxdepth 1 -type f \( -iname '*.exe' -o -iname '*.dll' \) -print0 |
  xargs -0 env LC_ALL=C grep -aohiE '(vcruntime|msvcp|concrt|vccorlib|vcomp)140[a-z0-9_]*\.dll' |
  tr '[:upper:]' '[:lower:]' | sort -u) || true
if [ -z "$needed" ]; then
  echo "Aucune bibliothèque Visual C++ citée : contrôle à revoir." >&2
  exit 1
fi

status=0
for dll in $needed; do
  if grep -Fxq -- "$dll" <<<"$present"; then
    echo "$dll : présente"
  else
    echo "$dll : MANQUANTE" >&2
    status=1
  fi
done
exit $status
