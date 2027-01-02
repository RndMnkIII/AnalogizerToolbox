"""Guion corto: solo sonido. Sintonia, efecto y canal izquierdo."""
print("wait 110")
for k in ("200", "2", "10"):                # pestana SOUND, PCM, tocar
    print("key", k)
print("wait 6")
for k in ("2", "10"):                       # canal izquierdo
    print("key", k)
print("wait 30")
print("dump profiles.bin")
