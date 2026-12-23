#!/bin/zsh
# The raw captures the store frames are made of, in store/raw/, from the debug build that is
# already installed on a simulator or emulator, opened state by state with the demo mode.
#
#   pnpm store:captures iphone "<simulator>"    pnpm store:captures ipad "<simulator>"
#   pnpm store:captures watch "<simulator>"     pnpm store:captures android <serial>
#   pnpm store:captures tablet <serial>          pnpm store:captures duo "<simulator>"
#
# The iPhone Duo has to be open: TEST_RUNNER_KEEP_OPEN=1 with HingeTests leaves it so.
set -eu
cd "${0:a:h}/.."
kind=$1 device=$2
app=app.sanctamaria
# A Thursday, late enough in the month for the journal to have something to show.
now=2026-10-22T18:00:00Z

shots=(
  "pray-dark|pray set=luminous step=d1-hail-mary-2 skin=manuscript appearance=dark"
  "pray-light|pray set=luminous step=d1-hail-mary-1 mode=listen appearance=light"
  "gospel|pray set=luminous step=d1-reading guided=true skin=guadalupana appearance=dark"
  "announce|pray set=luminous step=d1-announce skin=trazo appearance=light"
  "announce-glass|pray set=luminous step=d1-announce skin=glass appearance=dark"
  "learn|learn appearance=light"
  "journal|journal appearance=dark"
)
# On a wide screen the prayer is set in the app's own larger sizes, to be read at a glance.
if [[ $kind == (ipad|tablet) ]]; then
  shots=(${shots/|pray /|pray textSize=larger })
elif [[ $kind == duo ]]; then
  shots=(${shots/|pray /|pray textSize=large })
fi
# The iPhone Duo has two screens: 3 is the inner one.
screen=()
[[ $kind == duo ]] && screen=(--display=3)
typeset -A regions=(es es_MX en en_US) prayers=(es es-MX en en-US)

apple_bar() {
  xcrun simctl status_bar "$device" override --time 9:41 --batteryState discharging --batteryLevel 100 \
    --wifiBars 3 --cellularBars 4 --cellularMode active --operatorName ''
}

apple() {
  local folder=$1 lang shot name state args pair look
  for lang in es en; do
    # The iPad's status bar carries the date, in the language of the system.
    if [[ $kind == ipad ]]; then
      xcrun simctl spawn "$device" defaults write -g AppleLanguages -array $lang
      xcrun simctl spawn "$device" defaults write -g AppleLocale $regions[$lang]
      xcrun simctl shutdown "$device"
      xcrun simctl boot "$device"
      xcrun simctl bootstatus "$device" >/dev/null
    fi
    apple_bar
    mkdir -p "$folder$lang"
    for shot in $shots; do
      name=${shot%%|*} state=(${=shot#*|})
      args=(-demo $state[1])
      for pair in ${state[2,-1]}; do args+=(-${pair%%=*} ${pair#*=}); done
      look=${${shot##*appearance=}%% *}
      xcrun simctl ui "$device" appearance $look
      xcrun simctl launch --terminate-running-process "$device" $app $args -now $now -prayerLocale $prayers[$lang] \
        -AppleLanguages "($lang)" -AppleLocale $regions[$lang] >/dev/null
      sleep 4
      xcrun simctl io "$device" screenshot $screen "$folder$lang/$name.png" 2>/dev/null
      echo "$folder$lang/$name.png"
    done
  done
  xcrun simctl terminate "$device" $app
}

android() {
  local folder=$1 lang shot state extras pair
  local adb=("${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb" -s "$device")
  local demo=(shell am broadcast -a com.android.systemui.demo -e command)
  $adb shell settings put global sysui_demo_allowed 1
  $adb shell settings put secure icon_blacklist no_calling,call_strength,ims
  for lang in es en; do
    mkdir -p "$folder$lang"
    $adb shell cmd locale set-app-locales $app --locales ${regions[$lang]/_/-}
    for shot in $shots; do
      state=(${=shot#*|}) extras=(--es demo $state[1])
      for pair in ${state[2,-1]}; do extras+=(--es ${pair%%=*} ${pair#*=}); done
      $adb shell am start -S -W -n $app/.MainActivity $extras --es now $now --es prayerLocale $prayers[$lang] >/dev/null
      sleep 3
      # Started again for each picture: after a few seconds the bar adds a satellite,
      # which cannot be hidden.
      $adb $demo exit >/dev/null
      $adb $demo enter >/dev/null
      $adb $demo clock -e hhmm 0941 >/dev/null
      $adb $demo battery -e level 100 -e plugged false >/dev/null
      $adb $demo notifications -e visible false >/dev/null
      sleep 1
      $adb exec-out screencap -p > "$folder$lang/${shot%%|*}.png"
      echo "$folder$lang/${shot%%|*}.png"
    done
  done
  $adb shell am force-stop $app
  $adb $demo exit >/dev/null
  $adb shell settings delete secure icon_blacklist >/dev/null
}

case $kind in
  iphone) apple store/raw/ ;;
  ipad) apple store/raw/ipad/ ;;
  duo) apple store/raw/duo/ ;;
  android) android store/raw/android/ ;;
  tablet) android store/raw/tablet/ ;;
  watch)
    # Its phone has to be on, or the watch shows that it is out of reach.
    typeset -A views=(watch-beads '<false/>' watch-text '<true/>')
    for lang in es en; do
      mkdir -p "store/raw/$lang"
      for name in ${(k)views}; do
        xcrun simctl launch --terminate-running-process "$device" $app.watch -openSet luminous -startPraying 13 \
          -settings "{ prayerLocale = \"$prayers[$lang]\"; }" -showsText $views[$name] \
          -AppleLanguages "($lang)" -AppleLocale $regions[$lang] >/dev/null
        sleep 8
        xcrun simctl io "$device" screenshot "store/raw/$lang/$name.png" 2>/dev/null
        echo "store/raw/$lang/$name.png"
      done
    done
    ;;
  *) sed -n '2,10p' "$0"; exit 1 ;;
esac
