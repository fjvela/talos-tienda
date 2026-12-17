#!/bin/sh
set -e
. ./versiones.env
umask 077
SECRETS=$(mktemp)
trap 'rm -f "$SECRETS"' EXIT
sops --decrypt secrets.sops.yaml > "$SECRETS"
for n in cp-1 cp-2 cp-3; do
  talosctl gen config tienda https://192.168.10.10:6443 \
    --with-secrets "$SECRETS" \
    --talos-version "$TALOS_VERSION" \
    --kubernetes-version "$KUBERNETES_VERSION" \
    --install-disk /dev/vda \
    --config-patch @patches/comun.yaml \
    --config-patch-control-plane @patches/controlplane.yaml \
    --config-patch-control-plane @patches/$n.yaml \
    --with-docs=false --with-examples=false \
    --output-types controlplane -o cluster/$n.yaml --force
  talosctl validate -c cluster/$n.yaml -m metal
done
