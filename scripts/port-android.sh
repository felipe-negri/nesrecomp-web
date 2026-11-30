#!/usr/bin/env bash
# Alvo Android do Recompendium: scripts/port-android.sh <nome> <rom.nes>
# Roda DEPOIS do scripts/port.sh do mesmo <nome>: reusa games/<nome> (ROM, game.toml e seeds.txt do perfil).
# Gera build/android-<nome>/<nome>.apk (ARM64 nativo, ROM dentro): só da instância do dono, nunca publicar.
# Requer: ANDROID_HOME (SDK com NDK 27.1.12297006), JAVA_HOME (JDK 17+), gradle 8.11+ no PATH.
# RC_ANDROID_WORK: outro disco para objetos e staging.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
name="$1"
work="$root/games/$name"
out="$root/build/android-$name"
host="$root/build/host/NESRecomp"
[ -f "$work/seeds.txt" ] || { echo "erro: rode scripts/port.sh $name antes" >&2; exit 1; }
aw="${RC_ANDROID_WORK:-$work}"
shell="$(bash "$root/scripts/android-shell.sh")"
NDK="$ANDROID_HOME/ndk/27.1.12297006"

echo "== [1/3] compilando para ARM64 (libmain.so)"
b="$aw/android-$name"
rm -rf "$b"
cmake -S "$root/runner/cyc/project" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake" \
  -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-29 -DANDROID_STL=c++_shared \
  -DCMAKE_PROJECT_INCLUDE="$shell/cmake/rc-android.cmake" -DRC_ANDROID_TARGET=nes_game \
  -DRC_SDL2_SOURCE="$shell/sdl2" -DSDL2_DIR="$shell/cmake/sdl2" -DRC_RENAME_MAIN=ON \
  -DNESRECOMP_ROM="$work/game.nes" -DNESRECOMP_GAME_CONFIG="$work/game.toml" \
  -DNESRECOMP_HOST_COMPILER="$host" > "$work/android.log" 2>&1 || { tail -20 "$work/android.log" >&2; exit 1; }
cmake --build "$b" --target nes_game SDL2 >> "$work/android.log" 2>&1 \
  || { grep -m5 error "$work/android.log" >&2; exit 1; }

echo "== [2/3] arquivos do jogo"
st="$aw/android-stage-$name"
rm -rf "$st"; mkdir -p "$st/jni/arm64-v8a" "$st/assets/game"
llvm="$NDK/toolchains/llvm/prebuilt/linux-x86_64"
"$llvm/bin/llvm-strip" -o "$st/jni/arm64-v8a/libmain.so" "$b/libmain.so"
"$llvm/bin/llvm-strip" -o "$st/jni/arm64-v8a/libSDL2.so" "$b/rc-sdl2/libSDL2.so"
cp "$llvm/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" "$st/jni/arm64-v8a/"
cp "$work/game.nes" "$st/assets/game/"

echo "== [3/3] APK"
bash "$shell/build-apk.sh" --out "$out/$name.apk" --app-id "dev.recompendium.nes.$name" \
  --title "$(basename "${2:-$name}" | sed -E 's/\.[^.]+$//; s/ *[([].*$//')" \
  --sdl 2 --sdl-java "$shell/sdl2/android-project/app/src/main/java" --libs "SDL2,main" \
  --jni "$st/jni" --assets "$st/assets" --args "game.nes" --pad nes --log "$work/android-gradle.log"
rm -rf "$st" "$b"   # objetos e staging saem de novo a cada build
echo "== pronto: $out/$name.apk"
