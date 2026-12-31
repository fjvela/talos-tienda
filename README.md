# talos-tienda

El repositorio del clúster de *Talos Linux: el sistema operativo del clúster*: los parches, las versiones fijadas y el
guion que genera el machine config de cada máquina. Nace en el capítulo *Parches y documentos* y crece con el libro.

## Varios clústeres

Desde *Talos como código y flotas*, el repositorio es de varios clústeres. `base/` es lo que comparten todos, y cada
uno tiene su carpeta en `clusters/`: `sala` es la tienda de todo el libro; `nube` y `proxmox`, sus copias de *Nube y
máquinas virtuales*; `planta`, el clúster sin internet de *Sin internet*, con `copiar.sh`, el guion que llena su
registro.

| Fichero | Qué lleva |
|---|---|
| `base/comun.yaml` | Los parámetros del kernel |
| `base/controlplane.yaml` | El API server, Cilium en lugar de Flannel y `kube-proxy`, y quién pide certificados de Talos desde un Pod |
| `base/worker.yaml` | El `kubelet` de los workers |
| `clusters/<c>/cluster.env` | El nombre del clúster, su endpoint y sus máquinas: nombre, rol, dirección, imagen y parches de más |
| `clusters/<c>/versiones.env` | Las versiones y las imágenes de ese clúster, que no se actualiza a la vez que los demás |
| `clusters/<c>/patches/` | Lo que depende de dónde está la máquina: `comun.yaml`, `controlplane.yaml` y `worker.yaml` de ese clúster, y uno por máquina |
| `clusters/<c>/BOOTSTRAP.md` | Cuándo, contra cuál y quién hizo el `bootstrap` |
| `generar.sh CLÚSTER` | Un machine config por máquina, en `cluster/CLÚSTER/`, de lo general a lo particular: `base/`, el clúster, el rol, la máquina |
| `deriva.sh [CLÚSTER…]` | El `--dry-run` de cada máquina contra lo generado; sale con 1 si algún `diff` no sale vacío |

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

`generar.sh` descifra el `secrets.sops.yaml` de cada clúster, y ese fichero **no está aquí**: con los secretos del autor
cualquiera podría emitir un `talosconfig` de administrador de su clúster. Antes de generar nada, crea los tuyos, uno
por clúster, y cífralos con tu clave de `age`:

```sh
age-keygen -o ~/.config/sops/age/keys.txt
talosctl gen secrets -o secrets.yaml
sops --encrypt \
  --age "$(age-keygen -y ~/.config/sops/age/keys.txt)" \
  secrets.yaml > clusters/sala/secrets.sops.yaml
rm secrets.yaml
```

Con eso, `./generar.sh sala` deja en `cluster/sala/` un fichero por máquina, validado. `cluster/` está en `.gitignore`:
lleva los secretos en claro. Dos clústeres con el mismo paquete de secretos se ven como uno en el servicio de
descubrimiento: cada uno lleva el suyo.

## Lo que no es de Talos

`k8s/` guarda lo que se instala sobre el clúster y no es de Talos: `k8s/local-path/`, el aprovisionador de discos de
*Almacenamiento para la tienda* (`kubectl apply -k k8s/local-path`), y `k8s/longhorn/values.yaml`, los valores de Helm
de Longhorn, con los comandos para instalarlo en la cabecera. `k8s/gpu-operator/values.yaml` son los del operador de
NVIDIA de *Bare metal*, para `node-1`, con el driver apagado porque ya va en su imagen. Y
`k8s/cloud-provider-azure/values.yaml`, los del chart de Azure, para la copia de la nube.

`k8s/etcd-snapshot.yaml` es el snapshot de `etcd` de cada noche de *Copias de seguridad y recuperación*: el PVC
`copias-etcd` en Longhorn y el CronJob `etcd-snapshot` en `plataforma`, ya pasados por `talosctl inject serviceaccount
--roles os:etcd:backup`. Funciona con el documento `KubeTalosAPIAccessConfig` de `base/controlplane.yaml` y la subred
de Pods en la regla `apid` del cortafuegos, en `clusters/sala/patches/controlplane.yaml`. Sin esa subred, el CronJob
falla solo algunas veces: cuando el Service `talos` lo lleva al `apid` de su propio nodo, la conexión sale con la IP
del Pod y el cortafuegos la descarta; hacia los otros dos nodos, Cilium la enmascara con la IP del nodo y pasa.

## Lo que se aparta del libro

- **`generar.sh` llevó `--install-disk /dev/vda` hasta *Arranque e instalación*.** El guion impreso en *Parches y
  documentos* no lo lleva, y sin él `gen config` instala en `/dev/sda`, que en una máquina virtual con discos VirtIO no
  existe. Desde *Arranque e instalación*, el disco se elige por número de serie en el parche de cada máquina.
- **Las direcciones físicas de `cp-2` y `cp-3` no salen en el libro.** *La red del nodo* imprime el alias de `cp-1`,
  con `52:54:00:a1:b2:c3`, y dice que los de las otras dos solo cambian en la dirección física y en la IP. Aquí son
  `52:54:00:a1:b2:c4` y `52:54:00:a1:b2:c5`: en tus máquinas, las que diga `talosctl get links`.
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
- **El volumen `datos` va sin cifrar, y en las tres VM KUBELET y CRI siguen dentro de EPHEMERAL.** El capítulo imprime
  la variante cifrada con `nodeID` como «el mínimo razonable» sin decir si el repositorio la lleva. `KUBELET` y `CRI`
  van en particiones propias solo en las físicas, como dice el capítulo.
- **Longhorn se instala con un fichero de valores.** *Almacenamiento para la tienda* pasa `defaultDataPath` con
  `--set`; aquí está en `k8s/longhorn/values.yaml`, como dice el Apéndice B, y el `helm install` lleva
  `-f k8s/longhorn/values.yaml`.
- **El schematic está en `schematics/base.yaml` desde el principio.** *Imágenes, extensiones e Image Factory* lo sube
  como `schematic.yaml`; aquí vive donde lo deja el Apéndice B, y se sube con
  `curl -X POST --data-binary @schematics/base.yaml https://factory.talos.dev/schematics`. Los comentarios del
  fichero no cambian el identificador.
- **La lista de firmas es la de todo lo que corre.** *Seguridad de la máquina* imprime cuatro reglas, y con ellas no
  arranca casi nada de este clúster. `ImageVerificationConfig`, en `clusters/sala/patches/comun.yaml`, lleva una regla por cada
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
  la red, en `TimeSyncConfig`, y no imprime el documento. Aquí está en `clusters/sala/patches/comun.yaml`, como dice
  el Apéndice B,
  con el nombre que el capítulo usa en `talosctl time --check`. Si tu red no lo resuelve, pon la dirección de tu
  servidor.
- **El receptor de logs es `logs.tienda.local:5044`.** *Ver lo que pasa en el nodo* manda los logs de los servicios y
  los del kernel a ese nombre, en `clusters/sala/patches/comun.yaml`. Si tu red no lo resuelve, pon la dirección de la máquina que
  escucha. Cada máquina abre dos conexiones, una para los servicios y otra para el kernel, y el receptor tiene que
  atender las dos a la vez: `socat -u TCP-LISTEN:5044,reuseaddr,fork STDOUT` sirve, y `nc -k -l 5044` solo muestra la
  primera.
- **El watchdog es el de las VM y el de las placas.** `WatchdogTimerConfig` va en
  `clusters/sala/patches/controlplane.yaml` porque las tres VM de control plane llevan un `i6300esb`, añadido con
  `virt-xml cp-1 --add-device --watchdog i6300esb` en cada una, y en `fisicas.yaml` por el de las placas de las
  físicas. En una máquina sin dispositivo (sin `/sys/class/watchdog/`), Talos acepta el documento y deja un error en
  `talosctl logs controller-runtime` cada vez que reintenta abrir `/dev/watchdog0`; quítalo de su parche.
- **Las tres físicas llevan Secure Boot y el TPM; las tres VM, en este repositorio, no.** *Bare metal* instala
  `node-1` a `node-3` con la imagen `metal-installer-secureboot` y cifra sus volúmenes `KUBELET` y `CRI` con la clave
  del TPM, y así está en `clusters/sala/versiones.env` y en `clusters/sala/patches/fisicas.yaml`. *Seguridad de la
  máquina* hace lo mismo con las tres VM (la imagen de Secure Boot, y STATE, EPHEMERAL, `datos` y `ETCD` cifrados) y
  este repositorio no lo lleva: sus laboratorios corren en máquinas sin Secure Boot ni TPM. En tus VM, si el
  hipervisor los da, son tres cambios. Cambia `metal-installer` por `metal-installer-secureboot` en `IMAGEN_BASE`, que
  también es la imagen de `node-4`. Añade el documento de STATE a `clusters/sala/patches/comun.yaml` y el bloque
  `encryption` a EPHEMERAL y a `datos`, en ese fichero, y a `ETCD`, en `controlplane.yaml`. Y reinstala cada VM desde
  la ISO de Secure Boot, con el firmware en modo de configuración: con `libvirt` son las tres órdenes de `virt-xml` y
  `virsh` que imprime ese capítulo.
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
  servidor de `config.tienda.local` que sirve `cluster/sala/node-N.yaml` por su identificador son de la red, y el libro
  los deja en el `dnsmasq` del router o en `matchbox`. La red mínima de META de cada física (`red-node-N.yaml`) se
  escribe una vez con `talosctl meta write` y tampoco está: no se vuelve a aplicar. Se escribe con el talosconfig,
  sobre la máquina ya instalada, y se aplica en caliente: en modo mantenimiento, `meta write … --insecure` responde
  `PermissionDenied` en la versión de referencia. Un guion de iPXE propio empieza por `imgfree`; sin él, el kernel
  arranca y el initramfs no llega.
- **El operador de NVIDIA pasa sin firma.** `ImageVerificationConfig` deniega lo que no nombra, y *Bare metal* instala
  el operador sin tocar la lista. `nvcr.io/nvidia/*` entra con `skip: true` en la lista de la sala.
- **El parche de `node-4` no sale en el libro.** *Multisitio y KubeSpan* dice que `node-4` es una máquina virtual de
  una nube con `worker.yaml`, y que necesita el 50000 abierto hacia el portátil. `patches/node-4.yaml` lleva su nombre,
  el único disco de la nube (`/dev/vda`), la regla `apid-portatil` y ninguna dirección: la que le dé su red por DHCP.
  Su imagen es la de las VM, `SCHEMATIC_BASE`, como dice el Apéndice B: lleva el agente de QEMU, y sin su canal el
  arranque no termina y la máquina se reinicia cada setenta minutos. Si quien da la máquina no lo pone, la imagen es
  la de `schematics/nube.yaml` con el installer `metal-installer`.
- **La regla del 51820 se abre a todo internet.** El capítulo dice «desde donde toque»: `node-4` llega desde una
  dirección pública que no se conoce de antemano. La regla `kubespan` va con `KubeSpanConfig`, en
  `clusters/sala/patches/comun.yaml`.
- **El certificado de servicio del `kubelet` de `node-4` hay que aprobarlo.** `worker.yaml` lleva
  `serverTLSBootstrap: true` desde *Kubernetes dentro del config*, y *Multisitio y KubeSpan* no lo dice: hasta que
  alguien aprueba su CSR `kubelet-serving` (`kubectl certificate approve`), `kubectl logs` de un Pod de `node-4`
  falla con `remote error: tls: internal error`.
- **La VIP sale como dirección de KubeSpan.** El control plane que tiene la VIP la anuncia entre sus direcciones, y los
  demás nodos pueden abrir su túnel hacia `192.168.10.10:51820`. Cuando la VIP cambia de máquina, el túnel pasa a la
  dirección propia de esa máquina y sigue arriba.
- **No hay etiqueta de *Nube y máquinas virtuales*.** El capítulo monta sus dos copias al lado de la sala y no cambia
  el repositorio de la sala; sus parches entran en `clusters/nube` y `clusters/proxmox` con *Talos como código y
  flotas*, que es donde el libro los ordena. El fichero de Terraform del capítulo no está: el Apéndice B no lo lista, y
  lee los mismos parches que `generar.sh`.
- **`cluster.env` no sale en el libro.** El Apéndice B lista `versiones.env`, `patches/` y `BOOTSTRAP.md` en cada
  clúster, y `generar.sh` con el clúster como argumento. El guion necesita saber qué máquinas tiene cada clúster, con
  qué rol, por qué dirección se le habla y con qué imagen se instala: `cluster.env` lo dice, y `deriva.sh` lo lee para
  preguntar a cada máquina. Las imágenes van en `versiones.env` como `IMAGEN_BASE`, `IMAGEN_METAL` e
  `IMAGEN_METAL_GPU`, sin la versión, y las usa `generar.sh`. Al actualizar van los identificadores, con
  `--schematic-id "$SCHEMATIC_BASE" --talos-version "$INSTALLER_VERSION"`; solo la planta, con su registro, nombra la
  imagen entera con `--image`.
- **El cortafuegos, la VIP y el `EtcdMemberConfig` son de cada clúster**, como en el Apéndice B: nombran la red de la
  sala (`192.168.10.0/24`) y están en `clusters/sala/patches/`.
- **El volumen `datos` y los logs fuera también son de la sala**, en `clusters/sala/patches/comun.yaml`. El volumen
  pide un disco de datos, que no todas las máquinas tienen: en una sin él, `u-datos` se queda en `failed` con
  `no disks matched selector for volume`. Los logs van a `logs.tienda.local`, un receptor de la red de la sala. En
  `base/comun.yaml` quedan los parámetros del kernel.
- **`nube` y `proxmox` llevan lo que el libro les da y nada más.** `nube`: el endpoint y el certificado con el nombre
  del balanceador, los control plane sin su taint, la hora del reloj del anfitrión y `externalCloudProvider` (el chart
  de Azure se instala aparte, con `k8s/cloud-provider-azure/values.yaml`); `proxmox`: los control plane sin su taint, la VIP de su red y la hora de la
  sala.
  Sin cortafuegos, sin lista de firmas y sin KubeSpan, que el libro no les pone, y sin el volumen `datos` ni los logs
  fuera, que son de la sala. Las direcciones de sus máquinas, el
  nombre del balanceador y la red de Proxmox (`192.168.30.0/24`) no salen en el libro: son de ejemplo. El installer es
  el de su plataforma, `azure-installer` y `nocloud-installer`. El schematic de `proxmox` es el de las VM; el de
  `nube`, `schematics/nube.yaml`, es el mismo sin el agente de QEMU, que en Azure no tiene canal.
- **`BOOTSTRAP.md` llega con los clústeres.** El Apéndice H lo pide desde *Control plane y etcd*, y ningún capítulo lo
  crea; aquí entra con *Talos como código y flotas*, uno por clúster.
- **La planta no sale entera en el libro.** *Sin internet* da los documentos y la red (`10.20.0.0/24`, con la máquina
  `10.20.0.11`), y no los nombres ni el resto de direcciones. Aquí son `planta-1` a `planta-3` (`.11` a `.13`), la VIP
  `.10`, el router de la planta `.1` y su DNS `.2`; los discos y las direcciones físicas, de ejemplo, como en la sala.
  Son tres control plane sin workers, así que la tienda corre en ellos: `clusters/planta/patches/controlplane.yaml`
  les quita el taint.
- **`copiar.sh` copia menos de lo que lista el capítulo.** *Sin internet* añade a la lista `talosctl image
  talos-bundle` y se queda con sus extensiones. La installer de Image Factory ya las lleva dentro, y la planta no pide
  ninguna otra imagen de esa lista. El guion copia `talosctl image k8s-bundle` sin `kube-proxy`, Flannel ni
  `kube-network-policies`, que Cilium sustituye, las cuatro imágenes de `manifiestos/cilium.yaml` y la installer, que
  no está en ninguna de las dos listas. Las de Cilium van por digest, con el índice entero, y las demás solo para
  `linux/amd64`. Las imágenes de la tienda no van: son de cada sitio.
- **Las firmas de la planta, con una clave de ejemplo.** El capítulo pide `publicKey` en cada regla para lo que se
  firma con clave, y `skip: true` para lo que no. Kubernetes, Talos y Cilium firman sin clave, con un servicio de
  fuera que la planta no alcanza, así que van con `skip: true`, como la installer copiada y lo que tampoco se firma
  en la sala. Con clave solo van las imágenes de la tienda, `registro.tienda.local/*`: las reglas miran el nombre que
  pide el Pod, antes del espejo. La clave de `clusters/planta/patches/comun.yaml` es de ejemplo: pon la tuya.
- **La CA del registro de la planta, también de ejemplo.** El espejo apunta a `https://registro.planta.local`, como el
  libro. Su certificado lo firma una CA de la planta, y las máquinas la necesitan en un `RegistryTLSConfig` con el
  nombre del registro sin puerto, que el libro no imprime. La de `clusters/planta/patches/comun.yaml` es de ejemplo.
- **`talosctl health` en la planta necesita `--control-plane-nodes`.** Sin servicio de descubrimiento, `health` no
  sabe qué máquinas hay y falla al instante: `talosctl health --control-plane-nodes
  10.20.0.11,10.20.0.12,10.20.0.13`.

