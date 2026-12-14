#!/usr/bin/env bash
# 推送重试：GitHub 的 SSH 通道在国内会被间歇性切断
# （表现为 "Connection closed by 198.18.x.x" 或 "unexpected disconnect"）。
# 用法：bash scripts/push.sh [次数]
set -u

ATTEMPTS="${1:-6}"
BRANCH="main"

for i in $(seq 1 "$ATTEMPTS"); do
  echo "--- push 第 $i/$ATTEMPTS 次 ---"
  if git push origin "HEAD:$BRANCH"; then
    # 推完立刻回读校验，push 返回 0 不代表服务端真的收到了
    if timeout 30 git ls-remote --heads origin "$BRANCH" 2>/dev/null | grep -q "refs/heads/$BRANCH"; then
      local_head="$(git rev-parse HEAD)"
      remote_head="$(timeout 30 git ls-remote --heads origin "$BRANCH" 2>/dev/null | cut -f1)"
      if [ "$local_head" = "$remote_head" ]; then
        echo "✅ 已推送并校验一致：$local_head"
        exit 0
      fi
      echo "远端 HEAD 与本机不一致：$remote_head != $local_head"
    fi
  fi
  sleep 2
done

echo "❌ 连续 $ATTEMPTS 次失败。检查网络，或改用 git@github-travel-443（ssh.github.com:443）。"
exit 1
