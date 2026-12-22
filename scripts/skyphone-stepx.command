#!/bin/zsh -f
# StepX Neo launcher for macOS. Keep the binding outside the checkout.
emulate -L zsh
set -eu
umask 077
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
binding="$HOME/.skyphone/stepx-device"
bind_usb=0
check_only=0
wifi_only=0

fail() {
  print -u2 -r -- "$1"
  exit 1
}

for arg in "$@"; do
  case "$arg" in
    --bind) bind_usb=1 ;;
    --check) check_only=1 ;;
    --wifi) wifi_only=1 ;;
    -h|--help)
      echo "用法：$0 --bind | [--check] [--wifi]"
      echo "--bind 绑定一台 USB 手机并退出。--check 只检查连接。--wifi 只走无线。"
      exit 0 ;;
    *) fail "不支持的参数 $arg。请用 --help 查看用法。" ;;
  esac
done
command -v adb >/dev/null || fail "未找到 adb，请安装 Android Platform Tools。"
adb start-server

if (( bind_usb )); then
  (( $# == 1 )) || fail "--bind 需要单独使用。"
  usb="$(adb -d get-serialno 2>/dev/null)" || fail "请只接一台 USB 手机，并在手机上允许调试。"
  serial="$(adb -d shell getprop ro.serialno 2>/dev/null | tr -d '\r')" || fail "手机尚未授权调试。"
  [[ -n "$serial" && "$serial" != unknown && "$serial" == "$usb" ]] ||
    fail "无法核对 USB 手机的序列号，未更改绑定。"
  mkdir -p "$HOME/.skyphone"
  tmp="$(mktemp "$binding.XXXXXX")"
  print -r -- "$serial" > "$tmp"
  mv -f "$tmp" "$binding"
  echo "已在本机绑定 USB 手机。无线调试仍需在 Android 设置中配对。"
  exit 0
fi

[[ -s "$binding" ]] || fail "请先通过 USB 连接手机，在终端运行脚本并加上 --bind。"
target="$(<"$binding")"
[[ -n "$target" && "$target" != unknown ]] || fail "设备记录无效，请用 --bind 重新绑定。"
device=''
link=''

is_target() {
  [[ "$(adb -s "$1" shell getprop ro.serialno 2>/dev/null | tr -d '\r')" == "$target" ]]
}

find_phone() {
  local online id
  online="$(adb devices | awk '$2=="device" {print $1}')"
  if (( ! wifi_only )) && print -r -- "$online" | grep -Fxq -- "$target" && is_target "$target"; then
    device="$target"
    link=USB
    return 0
  fi
  while IFS= read -r id; do
    [[ "$id" == *:* || "$id" == *._adb-tls-connect._tcp ]] || continue
    if is_target "$id"; then
      device="$id"
      link=Wi-Fi
      return 0
    fi
  done <<< "$online"
  return 1
}

# Android may assign a new connection port each time wireless debugging starts.
if ! find_phone; then
  echo "正在查找同一 Wi-Fi 下的手机…"
  for attempt in 1 2 3; do
    sleep 1
    if find_phone; then break; fi
    while IFS= read -r endpoint; do
      [[ -n "$endpoint" ]] || continue
      adb connect "$endpoint" >/dev/null 2>&1 || continue
      if find_phone; then break 2; fi
    done < <(adb mdns services 2>/dev/null | awk -v prefix="adb-$target-" '
      NF >= 3 && index($1,prefix)==1 && $(NF-1)=="_adb-tls-connect._tcp" {print $NF}')
  done
fi
if [[ -z "$device" ]]; then
  echo "没找到已绑定的手机。请检查 Wi-Fi 和手机的无线调试开关。"
  if (( check_only )); then exit 1; fi
  echo "输入「无线调试」主页上的 IP 地址和连接端口，或按回车重试。"
  read -r endpoint
  if [[ -n "$endpoint" ]]; then
    print -r -- "$endpoint" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}:[0-9]{1,5}$' ||
      fail "请输入 IPv4 地址和连接端口。"
    adb connect "$endpoint" || true
    sleep 1
  fi
  find_phone || fail "没有连上指定手机，未启动共享。"
fi

echo "已通过 $link 连接到绑定的手机。"
if (( check_only )); then exit 0; fi
command -v skyphone >/dev/null || fail "找不到 skyphone，请先安装 CLI。"
if ! skyphone login --status >/dev/null 2>&1; then
  echo "请在浏览器中完成 ChatGPT 登录。"
  skyphone login
  skyphone login --status >/dev/null
fi
echo "即将向 Skydive 共享手机屏幕和手机麦克风。请退出私人应用。"
echo "请保持 $link 连接。按回车开始，按 Control+C 取消或结束。"
read -r answer
is_target "$device" || fail "设备连接已变化，请重新启动。"
args=(run --device "$device" --voice --mic phone --speed default --reconnect-policy never)
# Keep the wireless defaults even with the upstream v0.3.0 binary and an mDNS ID.
if [[ "$link" == Wi-Fi ]]; then args+=(--fps 15 --bitrate 2000000); fi
exec skyphone "${args[@]}" < /dev/null
