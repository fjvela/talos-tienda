#!/bin/sh
# generar.sh CLÚSTER: un machine config por máquina de
# clusters/CLÚSTER/cluster.env, en cluster/CLÚSTER/, validado. Lo que
# comparten todos los clústeres está en base/; lo de cada uno, en su
# patches/.
set -e
C=${1:?"uso: ./generar.sh CLÚSTER (los de clusters/)"}
D=clusters/$C
. "$D/versiones.env"
. "$D/cluster.env"
umask 077
mkdir -p "cluster/$C"
SECRETS=$(mktemp)
CILIUM=$(mktemp)
trap 'rm -f "$SECRETS" "$CILIUM"' EXIT
sops --decrypt "$D/secrets.sops.yaml" > "$SECRETS"
yq -n '.apiVersion = "v1alpha1"
  | .kind = "KubeInlineManifestConfig"
  | .name = "cilium"
  | .manifest = load_str("manifiestos/cilium.yaml")' \
  > "$CILIUM"
while read -r n rol ip imagen extra; do
  case "$n" in ''|\#*) continue ;; esac
  eval "img=\$$imagen"
  # Los parches del rol solo van al fichero de ese rol: gen config
  # aplica --config-patch a los dos.
  r=--config-patch-worker
  [ "$rol" != controlplane ] || r=--config-patch-control-plane
  # De lo general a lo particular: base, el clúster, el rol, la máquina.
  set -- --config-patch @base/comun.yaml
  [ ! -f "$D/patches/comun.yaml" ] \
    || set -- "$@" --config-patch "@$D/patches/comun.yaml"
  set -- "$@" "$r" "@base/$rol.yaml"
  [ ! -f "$D/patches/$rol.yaml" ] \
    || set -- "$@" "$r" "@$D/patches/$rol.yaml"
  for p in $extra; do
    set -- "$@" "$r" "@$D/patches/$p.yaml"
  done
  [ ! -f "$D/patches/$n.yaml" ] \
    || set -- "$@" "$r" "@$D/patches/$n.yaml"
  [ "$rol" != controlplane ] || set -- "$@" "$r" "@$CILIUM"
  talosctl gen config "$NOMBRE" "$ENDPOINT" \
    --with-secrets "$SECRETS" \
    --talos-version "$TALOS_VERSION" \
    --kubernetes-version "$KUBERNETES_VERSION" \
    --install-image "$img:$INSTALLER_VERSION" \
    "$@" \
    --with-docs=false --with-examples=false \
    --output-types "$rol" -o "cluster/$C/$n.yaml" --force
  talosctl validate -c "cluster/$C/$n.yaml" -m "$MODO"
done <<FIN
$MAQUINAS
FIN
