#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="$PROJECT_DIR/build"
EXECUTABLE="$BUILD_DIR/a-magia-das-cores.x86_64"
MODEL="$PROJECT_DIR/godot/assets/tts/tiny-voca/tiny-voca-ptbr.bin"

mkdir -p "$BUILD_DIR"

godot --headless \
  --path "$PROJECT_DIR" \
  --export-release Linux \
  "$EXECUTABLE"

cp -- "$MODEL" "$BUILD_DIR/tiny-voca-ptbr.bin"
chmod +x "$EXECUTABLE"

test -x "$EXECUTABLE"
test -s "$BUILD_DIR/tiny-voca-ptbr.bin"

printf 'Exportação concluída. Arquivos principais:\n'
ls -lh \
  "$EXECUTABLE" \
  "$BUILD_DIR/tiny-voca-ptbr.bin" \
  "$BUILD_DIR/libonnx_loader.linux.template_release.x86_64.so" \
  "$BUILD_DIR/libonnxruntime.so.1"

printf '\nPara executar:\n%s\n' "cd \"$BUILD_DIR\" && ./a-magia-das-cores.x86_64"
