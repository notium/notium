#!/bin/sh
# Installe Notium dans le menu des applications de l'utilisateur, pour que le
# dock et le lanceur affichent son logo (spec §5.3).
#
# Sous GNOME Wayland, le dock n'utilise pas l'icône de la fenêtre : il cherche
# le fichier org.notium.notium.desktop qui porte l'identifiant de l'application.
# Ce script, livré à la racine du bundle Linux, copie ce fichier et les icônes
# dans le dossier de données de l'utilisateur ($XDG_DATA_HOME, par défaut
# ~/.local/share). Rien n'est écrit hors de ce dossier ; aucun droit
# d'administrateur n'est nécessaire.
#
#   ./install-desktop-entry.sh             installe (ou met à jour le chemin)
#   ./install-desktop-entry.sh --uninstall retire ce que le script a installé
set -eu

app_id=org.notium.notium
bundle=$(cd "$(dirname "$0")" && pwd -P)
data=${XDG_DATA_HOME:-$HOME/.local/share}
applications=$data/applications
icons=$data/icons/hicolor
sizes="16 24 32 48 64 128 256 512"

refresh() {
  # Facultatif : les bureaux relisent aussi ces dossiers d'eux-mêmes.
  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q "$applications" 2>/dev/null || true
  fi
  if command -v gtk-update-icon-cache >/dev/null 2>&1 && [ -f "$icons/index.theme" ]; then
    gtk-update-icon-cache -q -t "$icons" 2>/dev/null || true
  fi
}

if [ "${1:-}" = "--uninstall" ]; then
  rm -f "$applications/$app_id.desktop" "$icons/scalable/apps/$app_id.svg"
  for size in $sizes; do
    rm -f "$icons/${size}x${size}/apps/$app_id.png"
  done
  refresh
  echo "Notium retiré du menu des applications."
  exit 0
fi

if [ ! -x "$bundle/notium" ] || [ ! -f "$bundle/data/$app_id.desktop" ]; then
  echo "Lancez ce script depuis le dossier de Notium (bundle Linux)." >&2
  exit 1
fi

# Exec : chemin absolu entre guillemets. Les caractères que la spécification
# freedesktop oblige à échapper (\ " ` $) sont refusés plutôt qu'échappés ;
# % devient %% (codes de champ) ; | et & sont protégés pour sed.
case $bundle in
  *[\\\"\`\$]*)
    echo "Chemin non pris en charge (caractère \\, \", \` ou \$) : $bundle" >&2
    exit 1
    ;;
esac

for size in $sizes; do
  mkdir -p "$icons/${size}x${size}/apps"
  cp "$bundle/data/icons/linux-app-icon_${size}x${size}.png" \
    "$icons/${size}x${size}/apps/$app_id.png"
done
mkdir -p "$icons/scalable/apps"
cp "$bundle/data/icons/linux-app-icon_scalable.svg" "$icons/scalable/apps/$app_id.svg"

exec_path=$(printf '%s' "$bundle/notium" | sed -e 's/%/%%/g' -e 's/[|&]/\\&/g')
mkdir -p "$applications"
sed -e "s|^Exec=.*|Exec=\"$exec_path\"|" -e '/^# /d' \
  "$bundle/data/$app_id.desktop" >"$applications/$app_id.desktop.tmp"
mv "$applications/$app_id.desktop.tmp" "$applications/$app_id.desktop"
refresh
echo "Notium est installé dans le menu des applications ($applications)."
