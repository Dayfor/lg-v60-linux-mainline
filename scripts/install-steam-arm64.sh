#!/usr/bin/env bash
set -euo pipefail

mkdir -p "$HOME/.local/share/Steam/package" "$HOME/.steam"
ln -sfn "$HOME/.local/share/Steam" "$HOME/.steam/steam"
ln -sfn "$HOME/.local/share/Steam" "$HOME/.steam/root"
echo "publicbeta" > "$HOME/.local/share/Steam/package/beta"

python3 - << 'EOF'
import urllib.request, re
host = "https://client-update.steamstatic.com"
manifest = urllib.request.urlopen(host + "/steam_client_linuxarm64").read().decode("utf-8", "ignore")
m = re.search(r"bins_linuxarm64_linuxarm64\.zip\.[0-9a-f]+", manifest)
assert m, "No se encontro bins_linuxarm64 en el manifiesto"
zip_name = m.group(0)
print("Descargando:", zip_name)
urllib.request.urlretrieve(host + "/" + zip_name, "/tmp/linuxarm64.zip")
EOF

unzip -o /tmp/linuxarm64.zip -d "$HOME/.local/share/Steam/"
chmod +x "$HOME/.local/share/Steam/steamrtarm64/steam"
curl -fL "https://repo.steampowered.com/steamrt3c/images/latest-public-beta/steam-runtime-steamrt-arm64.tar.xz" -o /tmp/steamrt-arm64.tar.xz
tar -xJf /tmp/steamrt-arm64.tar.xz -C "$HOME/.local/share/Steam/steamrtarm64/"
rm -f /tmp/linuxarm64.zip /tmp/steamrt-arm64.tar.xz

echo "Cliente base Steam ARM64 instalado. Ejecuta steam para completar la descarga inicial."
