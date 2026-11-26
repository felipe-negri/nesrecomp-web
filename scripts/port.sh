#!/usr/bin/env bash
# Contrato "web-recomp" do Recompendium: scripts/port.sh <nome> <rom.nes>
# Gera a página em build/web-<nome>/ (index.html + nes_game.js/.wasm/.data).
# Qualquer cartucho de mapper suportado: uma rodada de perfil (headless, entrada aleatória)
# descobre o código que o jogo executa, e esse código vira C recompilado no WASM.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
name="$1"; rom="$(realpath "$2")"
EMSDK="${EMSDK:-$root/tools/emsdk}"
FRAMES="${NESWEB_PROFILE_FRAMES:-12000}"   # 3 min 20 s de jogo por rodada
work="$root/games/$name"
out="$root/build/web-$name"
host="$root/build/host/NESRecomp"
[ -x "$host" ] || { echo "erro: rode scripts/setup.sh antes" >&2; exit 1; }
if [ "$(head -c 4 "$rom" | od -An -c | tr -d ' ')" != 'NES032' ]; then
  echo "erro: $rom não é uma ROM .nes (cabeçalho iNES); disco do Famicom ainda não é suportado" >&2; exit 2
fi
rm -rf "$work"; mkdir -p "$work"
cp "$rom" "$work/game.nes"

echo "== [1/4] recompilando sem perfil (build nativo de análise)"
if ! cmake -S "$root/runner/cyc/project" -B "$work/profile" -DCMAKE_BUILD_TYPE=Release -DNESRECOMP_HEADLESS=ON \
     -DNESRECOMP_ROM="$work/game.nes" -DNESRECOMP_HOST_COMPILER="$host" > "$work/profile.log" 2>&1; then
  echo "erro: jogo não suportado pelo nesrecomp (mapper ou formato); detalhe:" >&2
  grep -iE 'error|unsupported|mapper' "$work/profile.log" | head -5 >&2; exit 2
fi
cmake --build "$work/profile" --parallel >> "$work/profile.log" 2>&1

echo "== [2/4] perfil: rodando o jogo com entrada aleatória pra achar o código"
printf '[game]\ncycle_accurate = true\ncycle_seed_file = "seeds.txt"\n' > "$work/game.toml"
# três partidas em paralelo, cada uma com o próprio log; o recompilador lê a 1ª coluna
for s in 1 2 3; do
  python3 "$root/tools/web/random_input.py" "$FRAMES" "$s" > "$work/input-$s.txt"
  "$work/profile/nes_game" "$work/game.nes" --headless --no-save --frames "$FRAMES" \
    --input "$work/input-$s.txt" --miss-log "$work/miss-$s.txt" > "$work/run-$s.log" 2>&1 &
done
wait
grep -hv '^#' "$work"/miss-*.txt | awk '!seen[$1]++' > "$work/seeds.txt"
echo "   $(grep -vc '^#' "$work/seeds.txt") endereços de código descobertos"

echo "== [3/4] compilando WASM"
# shellcheck disable=SC1091
source "$EMSDK/emsdk_env.sh" > /dev/null 2>&1
emcmake cmake -S "$root/runner/cyc/project" -B "$work/web" -DCMAKE_BUILD_TYPE=Release \
  -DNESRECOMP_ROM="$work/game.nes" -DNESRECOMP_GAME_CONFIG="$work/game.toml" \
  -DNESRECOMP_HOST_COMPILER="$host" > "$work/web.log" 2>&1
cmake --build "$work/web" --parallel >> "$work/web.log" 2>&1 || { tail -20 "$work/web.log" >&2; exit 1; }

echo "== [4/4] publicando"
rm -rf "$out"; mkdir -p "$out"
cp "$work/web/nes_game.js" "$work/web/nes_game.wasm" "$work/web/nes_game.data" "$out/"
cp "$work/web/nes_game.html" "$out/index.html"
# o C gerado e os builds intermediários são grandes e saem de novo a cada build
rm -rf "$work/profile" "$work/web"
