#!/bin/bash

cd "$(dirname "$0")" || exit 1

LOG=build.log
start_ts=$(date +%s)
echo "===== 开始编译: $(date '+%F %T') =====" | tee "$LOG"

make -j4 2>&1 | tee -a "$LOG"
status=${PIPESTATUS[0]}

end_ts=$(date +%s)
elapsed=$((end_ts - start_ts))
echo "===== 结束编译: $(date '+%F %T') =====" | tee -a "$LOG"
printf '===== 编译耗时: %02d:%02d:%02d，退出码 %d =====\n' \
	$((elapsed / 3600)) $(((elapsed % 3600) / 60)) $((elapsed % 60)) "$status" | tee -a "$LOG"

exit "$status"
