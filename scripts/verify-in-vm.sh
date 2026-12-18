#!/usr/bin/env bash
# 在 macOS guest（UTM / Virtualization.framework / VMware Fusion）内验证 BlogDesk：
#   xcodebuild -list -> build-for-testing -> 单元测试 -> UI 测试 -> .xcresult 与截图
#
# 用法（在仓库根目录执行）：
#   bash scripts/verify-in-vm.sh
#   SIM_NAME="iPhone 15" bash scripts/verify-in-vm.sh
#   SIM_UDID=<模拟器 UDID> ARTIFACTS_DIR=artifacts/macos-vm bash scripts/verify-in-vm.sh
#
# 所有默认路径均相对仓库根目录。仅支持 macOS + Xcode，Linux 上请只做 bash -n / shellcheck 静态校验。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

PROJECT="BlogDesk.xcodeproj"
SCHEME="BlogDesk"
CONFIGURATION="${CONFIGURATION:-Debug}"
ARTIFACTS_DIR="${ARTIFACTS_DIR:-artifacts/macos-vm}"
LOGS_DIR="${ARTIFACTS_DIR}/logs"
RESULTS_DIR="${ARTIFACTS_DIR}/results"
SCREENSHOT_DIR="${ARTIFACTS_DIR}/screenshots"
DERIVED_DATA="${DERIVED_DATA:-${ARTIFACTS_DIR}/DerivedData}"

SIM_NAME="${SIM_NAME:-}"
SIM_UDID="${SIM_UDID:-}"
CURRENT_STEP="初始化"
CURRENT_LOG=""
DIAGNOSED=0

log() { printf '%s\n' "$*"; }

fail() {
  printf '错误: %s\n' "$*" >&2
  exit 1
}

print_diagnostics() {
  local log_file="${1:-}"
  if [ "${DIAGNOSED}" -eq 1 ]; then
    return 0
  fi
  DIAGNOSED=1
  printf '\n========== 失败诊断 ==========\n' >&2
  printf '失败步骤: %s\n' "${CURRENT_STEP}" >&2
  printf '仓库根: %s\n' "${REPO_ROOT}" >&2
  printf '产物目录: %s\n' "${ARTIFACTS_DIR}" >&2
  printf 'DerivedData: %s\n' "${DERIVED_DATA}" >&2
  if [ -n "${log_file}" ] && [ -f "${log_file}" ]; then
    printf '\n--- 日志末尾 80 行: %s ---\n' "${log_file}" >&2
    tail -n 80 "${log_file}" >&2 || true
    printf '%s\n' '--- 日志结束 ---' >&2
  fi
  printf '\n排查建议:\n' >&2
  printf '  - 模拟器状态: xcrun simctl list devices | grep -F "%s"\n' "${SIM_UDID:-未选定}" >&2
  printf '  - 测试日志目录: %s/Build/Logs/Test\n' "${DERIVED_DATA}" >&2
  printf '  - 崩溃日志目录: ~/Library/Logs/DiagnosticReports\n' >&2
  printf '  - 查看产物: find %s -maxdepth 3 -type f\n' "${ARTIFACTS_DIR}" >&2
  if command -v xcodebuild >/dev/null 2>&1; then
    xcodebuild -version >&2 || true
  fi
  if command -v sw_vers >/dev/null 2>&1; then
    sw_vers >&2 || true
  fi
  printf '%s\n' '==============================' >&2
}

on_exit() {
  local status=$?
  if [ "${status}" -ne 0 ] && [ "${DIAGNOSED}" -eq 0 ]; then
    print_diagnostics "${CURRENT_LOG}"
  fi
}
trap on_exit EXIT

run_logged() {
  local step_name="$1"
  local log_file="$2"
  shift 2
  CURRENT_STEP="${step_name}"
  CURRENT_LOG="${log_file}"
  log "==> ${step_name}"
  if ! "$@" 2>&1 | tee "${log_file}"; then
    print_diagnostics "${log_file}"
    exit 1
  fi
}

run_xcodebuild() {
  local step_name="$1"
  local log_file="$2"
  shift 2
  CURRENT_STEP="${step_name}"
  CURRENT_LOG="${log_file}"
  log "==> ${step_name}"
  if ! xcodebuild "$@" 2>&1 | tee "${log_file}"; then
    print_diagnostics "${log_file}"
    exit 1
  fi
}

# ---------- 前置检查 ----------

if [ "$(uname -s)" != "Darwin" ]; then
  fail "本脚本必须在 macOS guest 内运行（当前系统: $(uname -s)）。Linux 上仅可执行 bash -n / shellcheck 静态校验。"
fi
command -v xcodebuild >/dev/null 2>&1 || fail "未找到 xcodebuild：请安装完整 Xcode（不是仅 Command Line Tools），并执行 sudo xcodebuild -runFirstLaunch。"
command -v xcrun >/dev/null 2>&1 || fail "未找到 xcrun：请安装 Xcode。"
command -v tee >/dev/null 2>&1 || fail "未找到 tee。"
[ -d "${PROJECT}" ] || fail "找不到 ${PROJECT}（当前目录: ${REPO_ROOT}）"
[ -f "${PROJECT}/xcshareddata/xcschemes/${SCHEME}.xcscheme" ] || fail "缺少共享 Scheme: ${PROJECT}/xcshareddata/xcschemes/${SCHEME}.xcscheme"
xcode-select -p >/dev/null 2>&1 || fail "xcode-select 未指向有效 Xcode，请执行: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"

# 每次运行重建固定产物目录，避免旧的 .xcresult 阻止写入
rm -rf "${ARTIFACTS_DIR}"
mkdir -p "${LOGS_DIR}" "${RESULTS_DIR}" "${SCREENSHOT_DIR}"

CURRENT_STEP="记录环境信息"
{
  printf 'date_utc=%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  printf 'repo_root=%s\n' "${REPO_ROOT}"
  printf 'configuration=%s\n' "${CONFIGURATION}"
  uname -m
  sw_vers
  xcodebuild -version
  printf 'xcode_select=%s\n' "$(xcode-select -p)"
  xcrun simctl list runtimes
} > "${LOGS_DIR}/environment.log" 2>&1 || true

# ---------- 1. xcodebuild -list ----------

CURRENT_STEP="xcodebuild -list"
CURRENT_LOG="${LOGS_DIR}/xcodebuild-list.log"
log "==> ${CURRENT_STEP}"
if ! xcodebuild -project "${PROJECT}" -list 2>&1 | tee "${CURRENT_LOG}"; then
  print_diagnostics "${CURRENT_LOG}"
  exit 1
fi
for required in BlogDesk BlogDeskTests BlogDeskUITests; do
  grep -qE "^[[:space:]]*${required}[[:space:]]*$" "${CURRENT_LOG}" || fail "工程缺少 Target/Scheme: ${required}（见 ${CURRENT_LOG}）"
done

# ---------- 2. 选择并启动模拟器 ----------

CURRENT_STEP="选择 iOS 模拟器"
log "==> ${CURRENT_STEP}"
DEVICES_FILE="${LOGS_DIR}/simctl-devices.txt"
if ! xcrun simctl list devices available > "${DEVICES_FILE}" 2>&1; then
  cat "${DEVICES_FILE}" >&2
  fail "xcrun simctl list devices available 执行失败"
fi

if [ -z "${SIM_UDID}" ]; then
  if [ -n "${SIM_NAME}" ]; then
    SIM_UDID="$(grep -E "^[[:space:]]*${SIM_NAME} \(" "${DEVICES_FILE}" 2>/dev/null | sed -E -n 's/.*\(([0-9A-Fa-f-]{36})\).*/\1/p' | head -n 1 || true)"
  else
    SIM_UDID="$(grep -E '^[[:space:]]*iPhone' "${DEVICES_FILE}" 2>/dev/null | sed -E -n 's/.*\(([0-9A-Fa-f-]{36})\).*/\1/p' | head -n 1 || true)"
  fi
fi
if [ -z "${SIM_UDID}" ]; then
  cat "${DEVICES_FILE}" >&2
  fail "没有可用的 iPhone 模拟器。请在 Xcode > Settings > Platforms 安装 iOS Simulator 运行时，或用 SIM_NAME / SIM_UDID 指定可用设备。"
fi
log "    使用模拟器 UDID: ${SIM_UDID}"

run_logged "启动模拟器并等待就绪" "${LOGS_DIR}/simctl-boot.log" \
  xcrun simctl bootstatus "${SIM_UDID}" -b

# ---------- 3. 构建测试目标 ----------

run_xcodebuild "build-for-testing (${CONFIGURATION}, iOS Simulator)" "${LOGS_DIR}/build-for-testing.log" \
  -project "${PROJECT}" \
  -scheme "${SCHEME}" \
  -configuration "${CONFIGURATION}" \
  -destination "platform=iOS Simulator,id=${SIM_UDID}" \
  -derivedDataPath "${DERIVED_DATA}" \
  build-for-testing

# ---------- 4. 单元测试 ----------

run_xcodebuild "单元测试 (BlogDeskTests)" "${LOGS_DIR}/unit-tests.log" \
  -project "${PROJECT}" \
  -scheme "${SCHEME}" \
  -configuration "${CONFIGURATION}" \
  -destination "platform=iOS Simulator,id=${SIM_UDID}" \
  -derivedDataPath "${DERIVED_DATA}" \
  -resultBundlePath "${RESULTS_DIR}/UnitTests.xcresult" \
  -only-testing:BlogDeskTests \
  test-without-building

# ---------- 5. UI 测试 ----------

run_xcodebuild "UI 测试 (BlogDeskUITests)" "${LOGS_DIR}/ui-tests.log" \
  -project "${PROJECT}" \
  -scheme "${SCHEME}" \
  -configuration "${CONFIGURATION}" \
  -destination "platform=iOS Simulator,id=${SIM_UDID}" \
  -derivedDataPath "${DERIVED_DATA}" \
  -resultBundlePath "${RESULTS_DIR}/UITests.xcresult" \
  -only-testing:BlogDeskUITests \
  test-without-building

# ---------- 6. 截图与结果收集 ----------

CURRENT_STEP="采集模拟器截图"
CURRENT_LOG="${LOGS_DIR}/screenshots.log"
log "==> ${CURRENT_STEP}"
APP_PATH="${DERIVED_DATA}/Build/Products/${CONFIGURATION}-iphonesimulator/BlogDesk.app"
[ -d "${APP_PATH}" ] || fail "未找到构建产物: ${APP_PATH}"

BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "${APP_PATH}/Info.plist" 2>/dev/null || true)"
if [ -z "${BUNDLE_ID}" ]; then
  BUNDLE_ID="com.example.blogdesk"
fi

if ! {
  xcrun simctl terminate "${SIM_UDID}" "${BUNDLE_ID}" 2>/dev/null || true
  xcrun simctl install "${SIM_UDID}" "${APP_PATH}"
  xcrun simctl launch "${SIM_UDID}" "${BUNDLE_ID}"
} > "${CURRENT_LOG}" 2>&1; then
  cat "${CURRENT_LOG}" >&2
  print_diagnostics "${CURRENT_LOG}"
  exit 1
fi
sleep 3
if ! xcrun simctl io "${SIM_UDID}" screenshot "${SCREENSHOT_DIR}/simctl-launch.png" >> "${CURRENT_LOG}" 2>&1; then
  cat "${CURRENT_LOG}" >&2
  print_diagnostics "${CURRENT_LOG}"
  exit 1
fi

# UI 测试中的 XCTAttachment 截图保存在 .xcresult；Xcode 16+ 可额外导出到截图目录
XCODE_MAJOR="$(xcodebuild -version 2>/dev/null | awk 'NR==1 {print $2}' | awk -F. '{print $1}')"
case "${XCODE_MAJOR}" in
  ''|*[!0-9]*) XCODE_MAJOR=0 ;;
esac
if [ "${XCODE_MAJOR}" -ge 16 ]; then
  if ! xcrun xcresulttool export attachments \
      --path "${RESULTS_DIR}/UITests.xcresult" \
      --output-path "${SCREENSHOT_DIR}/xcresult" \
      > "${LOGS_DIR}/xcresulttool-export.log" 2>&1; then
    log "提示: xcresult 附件导出失败，截图仍保存在 ${RESULTS_DIR}/UITests.xcresult 内，可用 Xcode 打开查看。"
  fi
fi

# ---------- 汇总 ----------

log ""
log "[完成] macOS VM 验证流程通过"
log "  日志目录: ${LOGS_DIR}"
log "  单元测试结果: ${RESULTS_DIR}/UnitTests.xcresult"
log "  UI 测试结果: ${RESULTS_DIR}/UITests.xcresult"
log "  截图目录: ${SCREENSHOT_DIR}"
log "  查看结果: open \"${RESULTS_DIR}/UITests.xcresult\""
