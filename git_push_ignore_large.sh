#!/bin/bash
# ============================================================
# Git 自动提交脚本 — 自动忽略大文件 (>100MB) 后 push
# 用法: ./git_push_ignore_large.sh [commit message]
# ============================================================

set -e  # 遇到错误立即退出

# -------------------------------
# 配置
# -------------------------------
SIZE_THRESHOLD_MB=100              # 大文件阈值 (MB)
SIZE_THRESHOLD=$((SIZE_THRESHOLD_MB * 1024 * 1024))  # 转换为字节
COMMIT_MSG="${1:-Auto commit: $(date '+%Y-%m-%d %H:%M:%S')}"
GITIGNORE_FILE=".gitignore"
SCRIPT_NAME=$(basename "$0")

echo "=============================================="
echo "  Git 自动提交脚本 (忽略大文件)"
echo "=============================================="
echo ""
echo "  大文件阈值: ${SIZE_THRESHOLD_MB} MB"
echo "  Commit 信息: ${COMMIT_MSG}"
echo ""

# -------------------------------
# 1. 扫描大文件
# -------------------------------
echo "[1/5] 正在扫描大于 ${SIZE_THRESHOLD_MB}MB 的文件..."
echo ""

# 查找所有大于阈值的文件 (排除 .git 目录和脚本自身)
LARGE_FILES=$(find . -type f -size +${SIZE_THRESHOLD_MB}c -not -path './.git/*' -not -path "./${SCRIPT_NAME}" 2>/dev/null)

if [ -z "$LARGE_FILES" ]; then
    echo "  ✅ 没有发现超过 ${SIZE_THRESHOLD_MB}MB 的大文件。"
else
    echo "  ⚠️  发现以下大文件:"
    echo "----------------------------------------------"
    while IFS= read -r file; do
        size=$(du -h "$file" 2>/dev/null | cut -f1)
        echo "  $file  ($size)"
    done <<< "$LARGE_FILES"
    echo "----------------------------------------------"
    echo ""

    # -------------------------------
    # 2. 将大文件路径写入 .gitignore
    # -------------------------------
    echo "[2/5] 正在将大文件路径添加到 ${GITIGNORE_FILE}..."
    echo ""

    NEW_ENTRIES=0
    while IFS= read -r file; do
        # 去掉开头的 ./ 得到相对路径
        rel_path="${file#./}"

        # 检查是否已在 .gitignore 中被忽略
        if git check-ignore -q "$rel_path" 2>/dev/null; then
            echo "  ⏭️  跳过 (已被忽略): $rel_path"
            continue
        fi

        # 检查是否已在 .gitignore 中逐字存在
        if grep -qFx "$rel_path" "$GITIGNORE_FILE" 2>/dev/null; then
            echo "  ⏭️  跳过 (已在 .gitignore 中): $rel_path"
            continue
        fi

        # 添加到 .gitignore
        echo "$rel_path" >> "$GITIGNORE_FILE"
        echo "  ➕ 已添加: $rel_path"
        NEW_ENTRIES=$((NEW_ENTRIES + 1))
    done <<< "$LARGE_FILES"

    if [ $NEW_ENTRIES -gt 0 ]; then
        echo ""
        echo "  ✅ 共添加 $NEW_ENTRIES 个条目到 ${GITIGNORE_FILE}"
    else
        echo ""
        echo "  ✅ 所有大文件已在 ${GITIGNORE_FILE} 中"
    fi

    # -------------------------------
    # 3. 如果大文件已被 git 追踪，取消追踪
    # -------------------------------
    echo ""
    echo "[3/5] 检查是否有大文件已被 Git 追踪..."
    echo ""

    UNTRACK_COUNT=0
    while IFS= read -r file; do
        rel_path="${file#./}"
        if git ls-files --error-unmatch "$rel_path" >/dev/null 2>&1; then
            echo "  🔧 取消追踪: $rel_path"
            git rm --cached "$rel_path" 2>/dev/null || true
            UNTRACK_COUNT=$((UNTRACK_COUNT + 1))
        fi
    done <<< "$LARGE_FILES"

    if [ $UNTRACK_COUNT -eq 0 ]; then
        echo "  ✅ 大文件均未被 Git 追踪，无需操作。"
    else
        echo "  ✅ 已取消追踪 $UNTRACK_COUNT 个文件。"
    fi
fi

# -------------------------------
# 4. Git add + commit
# -------------------------------
echo ""
echo "[4/5] 正在执行 git add 和 git commit..."
echo ""

git add .

# 检查是否有需要提交的内容
if git diff --cached --quiet; then
    echo "  ✅ 没有新的变更需要提交。"
else
    git commit -m "$COMMIT_MSG"
    echo "  ✅ 提交成功。"
fi

# -------------------------------
# 5. Git push
# -------------------------------
echo ""
echo "[5/5] 正在推送到远程仓库..."
echo ""

# 获取当前分支名
CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD)

git push origin "$CURRENT_BRANCH"

echo ""
echo "=============================================="
echo "  ✅ 全部完成!"
echo "  分支: $CURRENT_BRANCH"
echo "  远程: $(git remote get-url origin)"
echo "=============================================="
