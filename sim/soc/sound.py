"""Todos los efectos, uno tras otro, desde la pestana de sonido. El encendido suena solo al arrancar."""
print("wait 150")
print("key 200")
print("wait 40")
for n in range(12):
    print("key 8")
    print("wait 45")
    if n in (3, 7, 11):
        print(f"shot s{n}")
print("dump profiles.bin")
