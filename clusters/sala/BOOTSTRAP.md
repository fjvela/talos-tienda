# El bootstrap de la sala

Cuándo se hizo el `bootstrap` de este clúster, contra qué máquina y quién. Se hace una vez en la vida del clúster, y
otra con `--recover-from` si se pierde `etcd` entero (Apéndice F). Un segundo `bootstrap` sin motivo parte `etcd` en
dos clústeres.

| Cuándo | Contra cuál | Quién | Por qué |
|---|---|---|---|
| El día que nació | `cp-1` (`192.168.10.11`) | Quien instaló las tres VM | El primer arranque, *Control plane y etcd* |

El RTO y el RPO medidos en el último ensayo de recuperación, con su fecha, van debajo de la tabla.
