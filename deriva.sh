#!/bin/sh
# deriva.sh [CLÚSTER...]: la comprobación de deriva. El --dry-run de cada
# máquina con el fichero que generar.sh dejó en cluster/, contra la
# máquina, por su dirección de cluster.env. Sin argumentos, todos los
# clústeres que tengan algo en cluster/. Sale con 1 si algún diff no sale
# vacío: es lo que mira la integración continua cada noche.
set -e
[ $# -gt 0 ] || set -- $(ls cluster)
DERIVA=0
for c in "$@"; do
  . "clusters/$c/cluster.env"
  while read -r n rol ip resto; do
    case "$n" in ''|\#*) continue ;; esac
    echo "== $c/$n"
    if ! out=$(talosctl --context "$NOMBRE" -n "$ip" apply-config \
        -f "cluster/$c/$n.yaml" --dry-run 2>&1); then
      echo "$out"
      DERIVA=1
      continue
    fi
    echo "$out"
    case "$out" in *"No changes."*) ;; *) DERIVA=1 ;; esac
  done <<FIN
$MAQUINAS
FIN
done
exit $DERIVA
