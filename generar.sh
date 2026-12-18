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
    --install-image "factory.talos.dev/metal-installer/$SCHEMATIC:$INSTALLER_VERSION" \
    --config-patch @patches/comun.yaml \
    --config-patch-control-plane @patches/controlplane.yaml \
    --config-patch-control-plane @patches/$n.yaml \
    --config-patch-control-plane @"$CILIUM" \
    --with-docs=false --with-examples=false \
    --output-types controlplane -o cluster/$n.yaml --force
  talosctl validate -c cluster/$n.yaml -m metal
done
