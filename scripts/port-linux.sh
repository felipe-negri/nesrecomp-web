#!/usr/bin/env bash
# Alvo Linux do Recompendium: scripts/port-linux.sh <nome> <rom.nes>
# Roda DEPOIS do scripts/port.sh do mesmo <nome>: reusa games/<nome> (ROM, game.toml e seeds.txt do perfil).
# Gera build/linux-<nome>/<nome>.tar.gz (x86_64 nativo, ROM dentro): só da instância do dono, nunca publicar.
# RC_LINUX_WORK: outro disco para os objetos.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
name="$1"
work="$root/games/$name"
out="$root/build/linux-$name"
host="$root/build/host/NESRecomp"
[ -f "$work/seeds.txt" ] || { echo "erro: rode scripts/port.sh $name antes" >&2; exit 1; }
b="${RC_LINUX_WORK:-$work}/linux-$name"

echo "== [1/2] compilando para x86_64"
rm -rf "$b"
cmake -S "$root/runner/cyc/project" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DNESRECOMP_ROM="$work/game.nes" -DNESRECOMP_GAME_CONFIG="$work/game.toml" \
  -DNESRECOMP_HOST_COMPILER="$host" > "$work/linux.log" 2>&1 || { tail -20 "$work/linux.log" >&2; exit 1; }
cmake --build "$b" --target nes_game >> "$work/linux.log" 2>&1 || { grep -m5 error "$work/linux.log" >&2; exit 1; }

echo "== [2/2] pacote"
rm -rf "$out"; mkdir -p "$out/$name"
strip -o "$out/$name/nes_game" "$b/nes_game"
cp "$work/game.nes" "$out/$name/"
printf '#!/bin/sh\ncd "$(dirname "$0")" && exec ./nes_game game.nes "$@"\n' > "$out/$name/$name"
chmod +x "$out/$name/$name"
tar -C "$out" -czf "$out/$name.tar.gz" "$name"
rm -rf "$b" "$out/$name"
echo "== pronto: $out/$name.tar.gz"
