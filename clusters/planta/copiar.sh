#!/bin/sh
# clusters/planta/copiar.sh: lo que la planta necesita de internet, en el
# registro de la planta. Se lanza desde una máquina que tenga internet y
# llegue al registro, y otra vez con cada versión nueva: la planta solo
# tiene lo que se copió.
#
#   ./clusters/planta/copiar.sh            # al registro de versiones.env
#   REGISTRO=10.20.0.2:5000 ./clusters/planta/copiar.sh
#
# Deja la lista en clusters/planta/imagenes.txt. El espejo "*" de la
# planta quita del nombre el registro de origen: registry.k8s.io/pause se
# pide como registro.planta.local/pause, y redis como library/redis. Las
# copias van con esa ruta, sin el host.
set -eu
cd "$(dirname "$0")"
. ./versiones.env
REGISTRO=${REGISTRO:-${IMAGEN_METAL%%/*}}
LISTA=imagenes.txt
{
  # Kubernetes: el control plane, el kubelet, etcd, CoreDNS, la pausa.
  # Sin kube-proxy, Flannel ni kube-network-policies: Cilium los sustituye.
  talosctl image k8s-bundle --k8s-version "$KUBERNETES_VERSION" \
    | grep -v -e kube-proxy -e flannel -e kube-network-policies
  # Cilium, que va dentro del config: sus imágenes salen del manifiesto.
  sed -n 's#^ *image: *"\{0,1\}\([^"]*\)"\{0,1\}$#\1#p' \
    ../../manifiestos/cilium.yaml
} | sort -u > "$LISTA"
while read -r img; do
  # registry.k8s.io/x:v -> x:v ; quay.io/cilium/x:v@sha256:… -> cilium/x:v
  ruta=${img#*/}
  ruta=${ruta%@*}
  echo "$img -> $REGISTRO/$ruta"
  case "$img" in
    # Por digest: el índice entero, o el digest que pide el Pod no está.
    *@sha256:*) crane copy "$img" "$REGISTRO/$ruta" ;;
    *) crane copy --platform linux/amd64 "$img" "$REGISTRO/$ruta" ;;
  esac
done < "$LISTA"
# La installer de la planta, con su versión. Lleva dentro las extensiones
# del schematic: de talos-bundle no hace falta nada.
crane copy --platform linux/amd64 \
  "factory.talos.dev/metal-installer/$SCHEMATIC_METAL:$INSTALLER_VERSION" \
  "$REGISTRO/${IMAGEN_METAL#*/}:$INSTALLER_VERSION"
