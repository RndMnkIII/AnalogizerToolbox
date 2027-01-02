"""Guion corto: recorrer cores no estropea el perfil. Parte de World Rally, N64, YPbPr 480i."""
print("wait 20")
for k in ("10", "2", "4", "4", "4"):        # editar, campo Core, tres a la izquierda: SpaceFish
    print("key", k)
print("shot a_spacefish")
for k in ("8", "8", "8"):                   # y vuelta a World Rally
    print("key", k)
print("shot b_worldrally")
print("dump profiles.bin")
