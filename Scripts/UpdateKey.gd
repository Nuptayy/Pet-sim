# UpdateKey.gd
# Clé publique qui vérifie que les mises à jour viennent bien du développeur. Fichier écrit par l'outil de release :
#   Godot --headless --path . -s res://tools/make_release.gd -- --new-key
extends RefCounted

const PUBLIC_KEY = """-----BEGIN PUBLIC KEY-----
MIICIjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEAzNN8mvwb+31tWaJRHTCV
VOoQSSJcApocXyweyB1kcsy2yCmFl9Tt5up97RymaHJBrn2zDnw3gKiqXOjmLlWW
yDBU8Q0mgmnF0gcov+GdJ18ZYihVWyqraPEsArG+r5ZNwRRjpA3d7xzNdeOSNhHQ
pTXlQ+C9QHr7uoB4bLTpIRhOlKZmgogJoQHHgbFKhNG9kvVW9BYXLk6LNJe6kXFI
r8vcOZsnixHqgIzCyGap7Wr7+MKDXXKVl9PjXNBBZN14467Troz2HWxLP3neTtQh
a8plYKYqaO1RIRCEtEDzK/1zHwWVlx9WiMmKAXnI7T2X9FL0sxoBfd6Nf9Qu00Jb
qoBakmEzZuYtBKuanMpa5Fci0tIaF6f0du1o2Ozu2vSA77eiXvLmb4fZ89d7d0jP
1+SQZyAsS0IBJ1BxpXT/GLr8QkXyCL0HI40tjgJqY7t1Diss/mLUVnNWn0NyoNVR
4i/UyiODU1E1wj5ShDBM+M5f5sOQu3DAjdyVIhQyWXLRdWa+ormib41SGUe6AQs+
gNMsFnePp1/R0Pox2UidrD+inVhzdcft9QZH041mVt45pGcpIZ1ghcr5zW41tHJe
3oV43R8aj3ugJlJco1YYaPj1YtazHo8tXYnUzMe3gdZHPN/x2HDfUVOposECW8Eb
bozDxNDcZjJBxv0nhKehX6ECAwEAAQ==
-----END PUBLIC KEY-----
"""
