"""La cancion entera, 65 segundos, con la pestana de sonido abierta."""
print("wait 20")
print("key 200")
for n, name in ((430, "c1_entrada"), (900, "c2_subida"), (150, "c3_voces"), (950, "c4_calma"), (600, "c5_tema"), (850, "c6_bucle")):
    print("wait", n)
    print("shot", name)
print("dump profiles.bin")
