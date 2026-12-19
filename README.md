# talos-tienda

El repositorio del clúster de *Talos Linux: el sistema operativo del clúster*: los parches, las versiones fijadas y el
guion que genera el machine config de cada máquina. Nace en el capítulo *Parches y documentos* y crece con el libro.

## Una etiqueta por capítulo

Cada capítulo que cambia el repositorio deja una etiqueta con el estado en que lo termina: `cap/06-parches-y-documentos`,
`cap/07-kubernetes-dentro-del-config`, y así. Para leer el repositorio como lo deja un capítulo:

```sh
git clone https://github.com/fjvela/talos-tienda
cd talos-tienda
git switch --detach cap/09-arranque-e-instalacion
```

`git log --oneline` cuenta qué cambió en cada capítulo, y `git diff cap/06-parches-y-documentos cap/07-kubernetes-dentro-del-config`
lo enseña. Los laboratorios del curso del libro, en iximiuz Labs, arrancan cada lección desde la etiqueta del capítulo
anterior.

## Los secretos son tuyos

`generar.sh` descifra `secrets.sops.yaml`, y ese fichero **no está aquí**: con los secretos del autor cualquiera podría
emitir un `talosconfig` de administrador de su clúster. Antes de generar nada, crea los tuyos y cífralos con tu clave
de `age`:

```sh
age-keygen -o ~/.config/sops/age/keys.txt
talosctl gen secrets -o secrets.yaml
sops --encrypt \
  --age "$(age-keygen -y ~/.config/sops/age/keys.txt)" \
  secrets.yaml > secrets.sops.yaml
rm secrets.yaml
```

Con eso, `./generar.sh` deja en `cluster/` un fichero por máquina, validado. `cluster/` está en `.gitignore`: lleva los
secretos en claro.

## Lo que no es de Talos

`k8s/` guarda lo que se instala sobre el clúster y no es de Talos: `k8s/local-path/`, el aprovisionador de discos de
*Almacenamiento para la tienda* (`kubectl apply -k k8s/local-path`), y `k8s/longhorn/values.yaml`, los valores de Helm
de Longhorn, con los comandos para instalarlo en la cabecera. `k8s/gpu-operator/values.yaml` son los del operador de
NVIDIA de *Bare metal*, para `node-1`, con el driver y las herramientas apagados porque ya van en su imagen.

`k8s/etcd-snapshot.yaml` es el snapshot de `etcd` de cada noche de *Copias de seguridad y recuperación*: el PVC
`copias-etcd` en Longhorn y el CronJob `etcd-snapshot` en `plataforma`, ya pasados por `talosctl inject serviceaccount
--roles os:etcd:backup`. Funciona con lo que esa etiqueta pone en `patches/controlplane.yaml`: el documento
`KubeTalosAPIAccessConfig` y la subred de Pods en la regla `apid` del cortafuegos. Sin esa subred, el CronJob
falla solo algunas veces: cuando el Service `talos` lo lleva al `apid` de su propio nodo, la conexión sale con la IP
del Pod y el cortafuegos la descarta; hacia los otros dos nodos, Cilium la enmascara con la IP del nodo y pasa.

## Lo que se aparta del libro

- **`generar.sh` llevó `--install-disk /dev/vda` hasta *Arranque e instalación*.** El guion impreso en *Parches y
  documentos* no lo lleva, y sin él `gen config` instala en `/dev/sda`, que en una máquina virtual con discos VirtIO no
  existe. Desde *Arranque e instalación*, el disco se elige por número de serie en el parche de cada máquina.
- **Las direcciones físicas de `cp-2` y `cp-3` no salen en el libro.** *La red del nodo* imprime el alias de `cp-1`,
  con `52:54:00:a1:b2:c3`, y dice que los de las otras dos solo cambian en la dirección física y en la IP. Aquí son
  `52:54:00:a1:b2:c4` y `52:54:00:a1:b2:c5`: en tus máquinas, las que diga `talosctl get links`.
- **Cilium es la 1.21.0-pre.5.** *CNI y kube-proxy* fija la 1.21.0, la primera serie que admite Kubernetes 1.37, y
  esa versión aún no se ha publicado: `helm template` no la encuentra. `manifiestos/cilium.yaml` sale de la última
  pre-release de la serie, y se regenera con la 1.21.0 en cuanto salga.
- **`manifiestos/cilium.yaml` no lleva claves privadas.** El `helm template` del libro genera en tu máquina la CA de
  Cilium y el certificado del servidor de Hubble, con sus claves, y los escribe en el manifiesto, que aquí es público.
  Con `--set hubble.tls.auto.method=cronJob` los genera dentro del clúster un Job de `certgen`, y el fichero sale igual
  cada vez que se regenera:

  ```sh
  helm template cilium cilium/cilium --version 1.21.0-pre.5 \
    --namespace kube-system \
    --set ipam.mode=kubernetes \
    --set kubeProxyReplacement=true \
    --set k8sServiceHost=localhost \
    --set k8sServicePort=7445 \
    --set securityContext.capabilities.ciliumAgent=\
  "{CHOWN,KILL,NET_ADMIN,NET_RAW,IPC_LOCK,SYS_ADMIN,\
  SYS_RESOURCE,DAC_OVERRIDE,FOWNER,SETGID,SETUID}" \
    --set securityContext.capabilities.cleanCiliumState=\
  "{NET_ADMIN,SYS_ADMIN,SYS_RESOURCE}" \
    --set cgroup.autoMount.enabled=false \
    --set cgroup.hostRoot=/sys/fs/cgroup \
    --set hubble.tls.auto.method=cronJob \
    > manifiestos/cilium.yaml
  ```
- **`VolumeConfig` de EPHEMERAL entra con *Discos y volúmenes*.** El capítulo dice que está en `patches/comun.yaml`
  «desde el primer día», y ningún capítulo anterior lo pone. Aquí entra en ese capítulo, y como solo hace efecto al
  instalar, las máquinas instaladas desde etiquetas anteriores siguen con EPHEMERAL ocupando todo el disco.
- **El volumen `datos` va sin cifrar, y KUBELET y CRI siguen dentro de EPHEMERAL.** El capítulo imprime la variante
  cifrada con `nodeID` como «el mínimo razonable» sin decir si el repositorio la lleva, y nombra la línea de `KUBELET`
  y `CRI` para las máquinas físicas sin imprimirla.
- **Longhorn se instala con un fichero de valores.** *Almacenamiento para la tienda* pasa `defaultDataPath` con
  `--set`; aquí está en `k8s/longhorn/values.yaml`, como dice el Apéndice B, y el `helm install` lleva
  `-f k8s/longhorn/values.yaml`.
- **El schematic está en `schematics/base.yaml` desde el principio.** *Imágenes, extensiones e Image Factory* lo sube
  como `schematic.yaml`; aquí vive donde lo deja el Apéndice B, y se sube con
  `curl -X POST --data-binary @schematics/base.yaml https://factory.talos.dev/schematics`. Los comentarios del
  fichero no cambian el identificador.
- **La lista de firmas es la de todo lo que corre.** *Seguridad de la máquina* imprime cuatro reglas, y con ellas no
  arranca casi nada de este clúster. `ImageVerificationConfig`, en `patches/comun.yaml`, lleva una regla por cada
  origen de la lista de `kubectl get pods -A`, con las identidades medidas al comprobar cada imagen:
  - `registry.k8s.io` firma con dos cuentas. `krel-trust`, la del libro, firma CoreDNS, `etcd` y `pause`, y
    `kube-apiserver`, `kube-controller-manager` y `kube-scheduler` van firmadas por `krel-staging`.
  - El instalador de Image Factory (`factory.talos.dev`) va firmado por
    `image-factory-signing@talos-production.iam.gserviceaccount.com`. Talos comprueba también lo que baja él, y sin
    esa regla `talosctl upgrade` no puede bajar el instalador.
  - Cilium firma desde GitHub Actions (`https://github.com/cilium/…`), salvo `certgen`.
  - Longhorn solo firma alguna imagen de CSI, y PostgreSQL, Redis, Fluent Bit y el Local Path Provisioner no firman:
    van con `skip: true`. PostgreSQL y Redis, por su nombre: `docker.io/library/*` dejaría pasar cualquier imagen
    oficial de Docker Hub.
  - `busybox` no sale en `kubectl get pods -A`: la descarga el Pod con el que local-path crea y borra cada volumen,
    que dura segundos. La lista completa de lo que ha bajado cada máquina es `talosctl image ls`.
- **El servidor de hora es `ntp.tienda.local`.** *Certificados, secretos y tiempo* pide un servidor de hora dentro de
  la red, en `TimeSyncConfig`, y no imprime el documento. Aquí está en `patches/comun.yaml`, como dice el Apéndice B,
  con el nombre que el capítulo usa en `talosctl time --check`. Si tu red no lo resuelve, pon la dirección de tu
  servidor.
- **El receptor de logs es `logs.tienda.local:5044`.** *Ver lo que pasa en el nodo* manda los logs de los servicios y
  los del kernel a ese nombre, en `patches/comun.yaml`. Si tu red no lo resuelve, pon la dirección de la máquina que
  escucha. Cada máquina abre dos conexiones, una para los servicios y otra para el kernel, y el receptor tiene que
  atender las dos a la vez: `socat -u TCP-LISTEN:5044,reuseaddr,fork STDOUT` sirve, y `nc -k -l 5044` solo muestra la
  primera.
- **El watchdog es el de las VM.** `WatchdogTimerConfig` va en `patches/controlplane.yaml` porque las tres VM de control
  plane llevan un `i6300esb` (`virt-install --watchdog i6300esb`), y en `patches/fisicas.yaml` por el de las placas. En una máquina sin dispositivo
  (sin `/sys/class/watchdog/`), Talos acepta el documento y deja un error en `talosctl logs controller-runtime` cada
  vez que reintenta abrir `/dev/watchdog0`; quítalo de su parche.
- **Las tres físicas llevan Secure Boot y el TPM; las tres VM, no.** *Bare metal* instala `node-1` a `node-3` con la
  imagen `metal-installer-secureboot` y cifra sus volúmenes `KUBELET` y `CRI` con la clave del TPM, y así está en
  `generar.sh` y en `patches/fisicas.yaml`. *Seguridad de la máquina* hace lo mismo con las tres VM (STATE y EPHEMERAL
  cifrados, la imagen de Secure Boot) y este repositorio no lo lleva: sus laboratorios corren en máquinas sin
  Secure Boot ni TPM. En tus VM, si el hipervisor los da, añade el documento de STATE y el bloque `encryption` de
  EPHEMERAL a `patches/comun.yaml`, y cambia `metal-installer` por `metal-installer-secureboot` en `generar.sh`.
- **Los tamaños de `KUBELET` y `CRI` no salen en el libro.** *Discos y volúmenes* dice que las físicas los traen en
  `patches/fisicas.yaml` «con la misma forma que el de `ETCD` y su propio `maxSize`», sin cifras. Aquí son 20 y 40 GiB,
  en el disco del sistema, que en las físicas es un NVMe de 1 TB: el de datos es para el volumen `datos` de Longhorn.
- **Los discos de `node-2` y `node-3` no salen en el libro.** *Bare metal* imprime el enlace estable de `node-1`
  (`nvme-Samsung_SSD_980_PRO_1TB_S5GXNL0T`) y dice que las otras dos llevan «el disco de siempre». Aquí son `…_S5GXNL0R`
  y `…_S5GXNL0W`: en tus máquinas, los que diga `talosctl get disks` en la columna de los enlaces.
- **Los puertos de las físicas se nombran por su nombre.** El capítulo habla de un alias para no escribir `enp2s0f0` en
  ningún sitio más y no lo imprime. Dos puertos por máquina con dirección física distinta en cada una piden un alias
  por puerto y por máquina; `patches/fisicas.yaml` nombra `enp2s0f0` y `enp2s0f1`, los de las tres placas.
- **Lo del arranque por red no está aquí.** El servidor DHCP con la URL de iPXE, el guion de iPXE de cada imagen y el
  servidor de `config.tienda.local` que sirve `cluster/node-N.yaml` por su identificador son de la red, y el libro
  los deja en el `dnsmasq` del router o en `matchbox`. La red mínima de META de cada física (`red-node-N.yaml`) se
  escribe una vez con `talosctl meta write` y tampoco está: no se vuelve a aplicar. Se escribe con el talosconfig,
  sobre la máquina ya instalada, y se aplica en caliente: en modo mantenimiento, `meta write … --insecure` responde
  `PermissionDenied` en la versión de referencia. Un guion de iPXE propio empieza por `imgfree`; sin él, el kernel
  arranca y el initramfs no llega.
- **El operador de NVIDIA pasa sin firma.** `ImageVerificationConfig` deniega lo que no nombra, y *Bare metal* instala
  el operador sin tocar la lista. `nvcr.io/nvidia/*` entra con `skip: true` en `patches/comun.yaml`.
- **El parche de `node-4` no sale en el libro.** *Multisitio y KubeSpan* dice que `node-4` es una máquina virtual de
  una nube con `worker.yaml`, y que necesita el 50000 abierto hacia el portátil. `patches/node-4.yaml` lleva su nombre,
  el único disco de la nube (`/dev/vda`), la regla `apid-portatil` y ninguna dirección: la que le dé su red por DHCP.
  Su imagen es la de las VM, `SCHEMATIC_BASE`, como dice el Apéndice B.
- **La regla del 51820 se abre a todo internet.** El capítulo dice «desde donde toque»: `node-4` llega desde una
  dirección pública que no se conoce de antemano. La regla `kubespan` va en `controlplane.yaml` y en `worker.yaml`.
- **El certificado de servicio del `kubelet` de `node-4` hay que aprobarlo.** `worker.yaml` lleva
  `serverTLSBootstrap: true` desde *Kubernetes dentro del config*, y *Multisitio y KubeSpan* no lo dice: hasta que
  alguien aprueba su CSR `kubelet-serving` (`kubectl certificate approve`), `kubectl logs` de un Pod de `node-4`
  falla con `remote error: tls: internal error`.
- **La VIP sale como dirección de KubeSpan.** El control plane que tiene la VIP la anuncia entre sus direcciones, y los
  demás nodos pueden abrir su túnel hacia `192.168.10.10:51820`. Cuando la VIP cambia de máquina, el túnel pasa a la
  dirección propia de esa máquina y sigue arriba.
