#!/bin/sh
set -e
. ./versiones.env
umask 077
SECRETS=$(mktemp)
CILIUM=$(mktemp)
trap 'rm -f "$SECRETS" "$CILIUM"' EXIT
sops --decrypt secrets.sops.yaml > "$SECRETS"
yq -n '.apiVersion = "v1alpha1"
  | .kind = "KubeInlineManifestConfig"
  | .name = "cilium"
  | .manifest = load_str("manifiestos/cilium.yaml")' \
  > "$CILIUM"
for n in cp-1 cp-2 cp-3; do
  talosctl gen config tienda https://192.168.10.10:6443 \
    --with-secrets "$SECRETS" \
    --talos-version "$TALOS_VERSION" \
    --kubernetes-version "$KUBERNETES_VERSION" \
    --install-image "factory.talos.dev/metal-installer/$SCHEMATIC_BASE:$INSTALLER_VERSION" \
    --config-patch @patches/comun.yaml \
    --config-patch-control-plane @patches/controlplane.yaml \
    --config-patch-control-plane @patches/$n.yaml \
    --config-patch-control-plane @"$CILIUM" \
    --with-docs=false --with-examples=false \
    --output-types controlplane -o cluster/$n.yaml --force
  talosctl validate -c cluster/$n.yaml -m metal
done
# Las físicas: workers con Secure Boot, la imagen metal, y la de la GPU
# en node-1.
for n in node-1 node-2 node-3; do
  s=$SCHEMATIC_METAL
  [ "$n" = node-1 ] && s=$SCHEMATIC_METAL_GPU
  talosctl gen config tienda https://192.168.10.10:6443 \
    --with-secrets "$SECRETS" \
    --talos-version "$TALOS_VERSION" \
    --kubernetes-version "$KUBERNETES_VERSION" \
    --install-image "factory.talos.dev/metal-installer-secureboot/$s:$INSTALLER_VERSION" \
    --config-patch @patches/comun.yaml \
    --config-patch-worker @patches/worker.yaml \
    --config-patch-worker @patches/fisicas.yaml \
    --config-patch-worker @patches/$n.yaml \
    --with-docs=false --with-examples=false \
    --output-types worker -o cluster/$n.yaml --force
  talosctl validate -c cluster/$n.yaml -m metal
done
# El worker de otro sitio, con la imagen de las VM.
talosctl gen config tienda https://192.168.10.10:6443 \
  --with-secrets "$SECRETS" \
  --talos-version "$TALOS_VERSION" \
  --kubernetes-version "$KUBERNETES_VERSION" \
  --install-image "factory.talos.dev/metal-installer/$SCHEMATIC_BASE:$INSTALLER_VERSION" \
  --config-patch @patches/comun.yaml \
  --config-patch-worker @patches/worker.yaml \
  --config-patch-worker @patches/node-4.yaml \
  --with-docs=false --with-examples=false \
  --output-types worker -o cluster/node-4.yaml --force
talosctl validate -c cluster/node-4.yaml -m metal
