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

## Lo que se aparta del libro

- **`generar.sh` llevó `--install-disk /dev/vda` hasta *Arranque e instalación*.** El guion impreso en *Parches y
  documentos* no lo lleva, y sin él `gen config` instala en `/dev/sda`, que en una máquina virtual con discos VirtIO no
  existe. Desde *Arranque e instalación*, el disco se elige por número de serie en el parche de cada máquina.
- **Las direcciones físicas de `cp-2` y `cp-3` no salen en el libro.** *La red del nodo* imprime el alias de `cp-1`,
  con `52:54:00:a1:b2:c3`, y dice que los de las otras dos solo cambian en la dirección física y en la IP. Aquí son
  `52:54:00:a1:b2:c4` y `52:54:00:a1:b2:c5`: en tus máquinas, las que diga `talosctl get links`.
