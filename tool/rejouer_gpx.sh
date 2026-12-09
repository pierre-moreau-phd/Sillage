#!/usr/bin/env bash
# Rejoue un fichier GPX sur l'émulateur Android : chaque point est envoyé par la commande
# `geo fix <lon> <lat> <ele> <satellites> <vitesse>` de la console de l'émulateur, au rythme
# de ses horodatages.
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
# La vitesse (en nœuds, celle du segment qui mène au point) accompagne chaque point. Sans
# elle, le GPS simulé annonce 0 m/s et le fournisseur « fused » d'Android, que geolocator
# écoute, retient la position : elle n'avançait que par sauts toutes les 7 à 14 s, puis
# glissait vers le point visé, et la pause automatique coupait le chrono (essai S2). À la fin
# (ou sur Ctrl-C), le dernier point repart à vitesse nulle : sinon l'appareil continue d'avancer.
# Une seule connexion à la console pour tout le rejeu (port = numéro de l'émulateur, jeton de
# ~/.emulator_console_auth_token). Un point sans altitude part sans vitesse (la commande
# exige l'altitude avant la vitesse).
#
# Dépendances : adb, nc, awk, perl (horloge à la milliseconde), présents sur macOS et Linux.
set -euo pipefail

speed=1
serial=emulator-5554

usage() {
  sed -n '2,29p' "$0" | sed 's/^# \{0,1\}//'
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

# Ajoute la vitesse du segment qui mène à chaque point (le premier prend celle du suivant),
# en nœuds, multipliée par le facteur d'accélération ; « - » pour une altitude absente.
with_speed() {
  awk -v v="$speed" 'function rad(d) { return d * 3.141592653589793 / 180 }
    { t[NR] = $1; lon[NR] = $2; lat[NR] = $3; ele[NR] = ($4 == "" ? "-" : $4) }
    END {
      for (i = 1; i <= NR; i++) {
        a = (i > 1) ? i - 1 : 1; b = (i > 1) ? i : (NR > 1 ? 2 : 1)
        dt = t[b] - t[a]; kn = 0
        if (dt > 0) {
          p1 = rad(lat[a]); p2 = rad(lat[b]); dl = rad(lon[b] - lon[a])
          h = sin((p2 - p1) / 2) ^ 2 + cos(p1) * cos(p2) * sin(dl / 2) ^ 2
          m = 2 * 6371008.8 * atan2(sqrt(h), sqrt(1 - h))
          kn = m / dt * v * 3600 / 1852
        }
        printf "%s %s %s %s %.2f\n", t[i], lon[i], lat[i], ele[i], kn
      }
    }'
}

now() { perl -MTime::HiRes=time -e 'printf "%.3f\n", time'; }

points=$(extract "$file" | with_speed)
total=$(printf '%s\n' "$points" | grep -c . || true)
[[ $total -gt 0 ]] || { echo "Aucun point horodaté dans $file" >&2; exit 1; }
duration=$(printf '%s\n' "$points" | awk -v v="$speed" 'NR == 1 { a = $1 } { b = $1 } END { printf "%d", (b - a) / v }')
echo "Rejoue $total points de $file sur $serial (vitesse ×$speed, environ ${duration} s)."
[[ $speed == 1 ]] || echo "Attention : vitesse ×$speed, la vitesse mesurée par l'application sera faussée."

port=${serial#emulator-}
token_file=$HOME/.emulator_console_auth_token
# Connexion unique : nc lit les commandes sur le descripteur 3 ; ses réponses sont jetées.
exec 3> >(nc localhost "$port" >/dev/null)
if [[ -s $token_file ]]; then printf 'auth %s\n' "$(cat "$token_file")" >&3; fi

# Dernière position, vitesse nulle : sinon le GPS simulé répète la dernière vitesse et le
# fournisseur « fused » fait encore avancer l'appareil après la fin du rejeu (essai S2).
last=""
halt() {
  if [[ -z $last ]]; then return; fi
  read -r hlon hlat hele <<<"$last"
  if [[ $hele == - ]]; then
    printf 'geo fix %s %s\n' "$hlon" "$hlat" >&3
  else
    printf 'geo fix %s %s %s 12 0\n' "$hlon" "$hlat" "$hele" >&3
  fi
}

sent=0
trap 'echo; echo "Arrêté après $sent points sur $total."; halt; exec 3>&-; exit 130' INT TERM
start=$(now)
first=""
while read -r t lon lat ele knots; do
  [[ -n $first ]] || first=$t
  # Attend l'instant du point (horloge absolue : le temps passé dans adb ne s'accumule pas).
  wait_s=$(awk -v t="$t" -v f="$first" -v v="$speed" -v s="$start" -v n="$(now)" \
    'BEGIN { d = (t - f) / v - (n - s); printf "%.3f", (d > 0 ? d : 0) }')
  [[ $wait_s == 0.000 ]] || sleep "$wait_s"
  if [[ $ele == - ]]; then
    printf 'geo fix %s %s\n' "$lon" "$lat" >&3
  else
    printf 'geo fix %s %s %s 12 %s\n' "$lon" "$lat" "$ele" "$knots" >&3
  fi
  last="$lon $lat $ele"
  sent=$((sent + 1))
  if ((sent % 60 == 0)); then echo "  $sent / $total points"; fi
done <<<"$points"
halt
printf 'quit\n' >&3
exec 3>&-
echo "Fini : $sent points envoyés en $(awk -v a="$start" -v b="$(now)" 'BEGIN { printf "%.0f", b - a }') s."
