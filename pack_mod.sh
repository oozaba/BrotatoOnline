#!/bin/bash
# pack_mod.sh - 将 Mod 打包为 Godot Mod Loader 兼容的 .zip 文件
# 使用方法: ./pack_mod.sh

MOD_NAME="BrotatoOnline"
AUTHOR="YourName"
VERSION="0.1.0"
OUTPUT="${AUTHOR}-${MOD_NAME}-v${VERSION}.zip"

echo "=== 打包 ${MOD_NAME} v${VERSION} ==="

# 确保在正确的目录
cd "$(dirname "$0")"

# 删除旧包
if [ -f "${OUTPUT}" ]; then
    rm "${OUTPUT}"
    echo "已删除旧包: ${OUTPUT}"
fi

# 打包 (排除不需要的文件)
zip -r "${OUTPUT}" \
    mod_main.gd \
    mod_manifest.json \
    network/ \
    ui/ \
    content_data/ \
    assets/ \
    README.md \
    LICENSE \
    -x "*.DS_Store" \
    -x "*__pycache__*" \
    -x "*.tmp" \
    -x ".git/*" \
    -x ".gitignore"

if [ $? -eq 0 ]; then
    echo "=== 打包完成: ${OUTPUT} ==="
    echo "文件大小: $(ls -lh "${OUTPUT}" | awk '{print $5}')"
    echo ""
    echo "下一步:"
    echo "  1. 复制到 Brotato mods/ 目录测试"
    echo "  2. 通过 Godot Workshop Utility 上传到 Steam Workshop"
else
    echo "打包失败！"
    exit 1
fi
