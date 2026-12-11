# NSF de prueba del FDS

`fds_prueba.s` es un NSF propio para probar el 109.RBF (el reproductor NSF con el chip del FDS): una onda triangular
en el FDS, una nota distinta en cada una de sus 3 pistas, y un contador de fotogramas que el NSF escribe en su propio
código (`BASE + $1000` y `BASE + $3000`). Si el reproductor no repusiera el NSF al cambiar de pista, INIT encontraría
los contadores a mitad de cuenta (los guarda en `$11/$12`).

```sh
# sin bancos, carga en $6000 (PLAY en $6xxx: la pantalla en vivo con la ventana de $6000)
ca65 -D BASE='$6000' -D B0=0 -D B1=0 -D B2=0 -D B3=0 -D B4=0 -D B5=0 -D B6=0 -D B7=0 fds_prueba.s -o a.o
ld65 -C fds_prueba.cfg a.o -o fds_6000.nsf
# sin bancos, carga en $8000 (el lanzador pone los datos desde 0x02000 y la RAM de $6000-$7FFF a cero)
ca65 -D BASE='$8000' -D B0=0 -D B1=0 -D B2=0 -D B3=0 -D B4=0 -D B5=0 -D B6=0 -D B7=0 fds_prueba.s -o b.o
ld65 -C fds_prueba.cfg b.o -o fds_8000.nsf
# con bancos ($8000-$FFFF = 2-7, 0, 1; $6000/$7000 = $76/$77 = 0 y 1)
ca65 -D BASE='$6000' -D B0=2 -D B1=3 -D B2=4 -D B3=5 -D B4=6 -D B5=7 -D B6=0 -D B7=1 fds_prueba.s -o c.o
ld65 -C fds_prueba.cfg c.o -o fds_bancos.nsf
```

En la consola (Famicom, que es donde se oye el sonido de expansión) las tres pistas tienen que sonar con la misma
onda y notas cada vez más agudas, con la barra «FD» llena, y cambiar de pista tarda un tercio de segundo (lo que
tarda en reponer el NSF).
