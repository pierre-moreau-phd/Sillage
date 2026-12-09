#!/usr/bin/env bash
# Rejoue un fichier GPX sur l'émulateur Android : chaque point est envoyé par
# `adb -s <émulateur> emu geo fix <lon> <lat> <ele>` au rythme de ses horodatages.
#
#   tool/rejouer_gpx.sh [-v VITESSE] [-s ÉMULATEUR] fichier.gpx
#
#   -v VITESSE    facteur d'accélération, 1 par défaut (temps réel). Exemple : -v 10.
#                 Attention : au-delà de 1, l'application mesure une vitesse multipliée d'autant
#                 (allure, pause automatique faussées) et peut écarter des points comme sauts
#                 « impossibles » pour le sport. Elle ne reçoit aussi qu'environ une position par
#                 seconde (intervalle de geolocator) : à ×10, un point sur dix, d'où une distance
#                 raccourcie dans les virages. Pour vérifier une distance ou un chrono : temps réel.
#   -s ÉMULATEUR  numéro de série adb, emulator-5554 par défaut (jamais un téléphone).
#
# L'émulateur ne publie une position que si une application écoute le GPS. L'altitude envoyée
# est ellipsoïdale : Android 14+ en déduit une altitude au-dessus du niveau de la mer (environ
# 44 m de moins à Paris), que geolocator rend ; le dénivelé n'en est pas changé.
#
# Dépendances : adb, awk, perl (horloge à la milliseconde), présents sur macOS et Linux.
set -euo pipefail

speed=1
serial=emulator-5554

usage() {
  sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'
  exit "${1:-0}"
}

while getopts "v:s:h" opt; do
  case $opt in
    v) speed=$OPTARG ;;
    s) serial=$OPTARG ;;
    h) usage 0 ;;
    *) usage 1 ;;
  esac
done
shift $((OPTIND - 1))
[[ $# -eq 1 ]] || usage 1
file=$1
[[ -r $file ]] || { echo "Fichier illisible : $file" >&2; exit 1; }

case $serial in
  emulator-*) ;;
  *) echo "Refusé : $serial n'est pas un émulateur." >&2; exit 1 ;;
esac
if ! awk -v v="$speed" 'BEGIN { exit !(v + 0 > 0) }'; then
  echo "Vitesse invalide : $speed" >&2
  exit 1
fi
adb -s "$serial" get-state >/dev/null

# Une ligne « secondes_epoch lon lat ele » par trkpt. RS="<" : un enregistrement par balise,
# ce qui marche que le GPX soit sur une ou plusieurs lignes, avec n'importe quel awk.
extract() {
  awk 'BEGIN { RS = "<" }
    function attr(s, name,   r) {
      if (match(s, name "=\"[^\"]*\"")) return substr(s, RSTART + length(name) + 2, RLENGTH - length(name) - 3)
      if (match(s, name "='\''[^'\'']*'\''")) return substr(s, RSTART + length(name) + 2, RLENGTH - length(name) - 3)
      return ""
    }
    function days(y, m, d) {  # jours depuis le 01-01-1970 (calendrier grégorien)
      y -= (m <= 2); era = int(y / 400); yoe = y - era * 400
      doy = int((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5) + d - 1
      return era * 146097 + yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy - 719468
    }
    function epoch(s,   sec, off) {  # 2026-11-07T08:00:01Z, fractions et décalages ±hh:mm admis
      sec = days(substr(s, 1, 4) + 0, substr(s, 6, 2) + 0, substr(s, 9, 2) + 0) * 86400 \
        + substr(s, 12, 2) * 3600 + substr(s, 15, 2) * 60 + substr(s, 18)
      if (match(s, /[+-][0-9][0-9]:[0-9][0-9]$/)) {
        off = substr(s, RSTART + 1, 2) * 3600 + substr(s, RSTART + 4, 2) * 60
        sec += (substr(s, RSTART, 1) == "+") ? -off : off
      }
      return sec
    }
    /^trkpt[ \t\r\n]/ { inpt = 1; lat = attr($0, "lat"); lon = attr($0, "lon"); ele = ""; t = "" }
    inpt && /^ele>/ { ele = substr($0, 5); gsub(/[ \t\r\n]/, "", ele) }
    inpt && /^time>/ { t = substr($0, 6); gsub(/[ \t\r\n]/, "", t) }
    /^\/trkpt>/ {
      if (t != "") printf "%.3f %s %s %s\n", epoch(t), lon, lat, ele
      inpt = 0
    }' "$1"
}

now() { perl -MTime::HiRes=time -e 'printf "%.3f\n", time'; }

points=$(extract "$file")
total=$(printf '%s\n' "$points" | grep -c . || true)
[[ $total -gt 0 ]] || { echo "Aucun point horodaté dans $file" >&2; exit 1; }
duration=$(printf '%s\n' "$points" | awk -v v="$speed" 'NR == 1 { a = $1 } { b = $1 } END { printf "%d", (b - a) / v }')
echo "Rejoue $total points de $file sur $serial (vitesse ×$speed, environ ${duration} s)."
[[ $speed == 1 ]] || echo "Attention : vitesse ×$speed, la vitesse mesurée par l'application sera faussée."

sent=0
trap 'echo; echo "Arrêté après $sent points sur $total."; exit 130' INT
start=$(now)
first=""
while read -r t lon lat ele; do
  [[ -n $first ]] || first=$t
  # Attend l'instant du point (horloge absolue : le temps passé dans adb ne s'accumule pas).
  wait_s=$(awk -v t="$t" -v f="$first" -v v="$speed" -v s="$start" -v n="$(now)" \
    'BEGIN { d = (t - f) / v - (n - s); printf "%.3f", (d > 0 ? d : 0) }')
  [[ $wait_s == 0.000 ]] || sleep "$wait_s"
  adb -s "$serial" emu geo fix "$lon" "$lat" ${ele:+"$ele"} >/dev/null
  sent=$((sent + 1))
  if ((sent % 60 == 0)); then echo "  $sent / $total points"; fi
done <<<"$points"
echo "Fini : $sent points envoyés en $(awk -v a="$start" -v b="$(now)" 'BEGIN { printf "%.0f", b - a }') s."
