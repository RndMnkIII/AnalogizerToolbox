"""La cancion entera, 62 segundos, con la pestana de sonido abierta."""
print("wait 20")
print("key 200")
for n, name in ((430, "c1_entrada"), (850, "c2_subida"), (100, "c3_caida"), (900, "c4_tema"), (900, "c5_calma"), (500, "c6_bucle")):
    print("wait", n)
    print("shot", name)
print("dump profiles.bin")
