#!/usr/bin/env bash
# Замер холодного старта на физическом устройстве.
#
# §3.4 ТЗ: «на физическом тестовом устройстве приложение запускается до главного
# или стартового экрана не более чем за 5 секунд». Порог Android vitals для
# холодного старта — ровно 5 секунд («excessive»), то есть требование ТЗ совпадает
# с границей «медленно» по Google. Поэтому целимся в 2 секунды, а не в 4,9.
#
# 🔴 Одно красивое число эксперт не засчитает. Скрипт делает серию прогонов,
# отбрасывает прогревочный и выдаёт min / median / mean / max вместе с моделью
# устройства, версией Android, ABI и версией Flutter — это и есть отчёт для §5 п.10.
#
# Использование:
#   ./tool/measure_startup.sh            10 прогонов
#   ./tool/measure_startup.sh 20         20 прогонов

set -euo pipefail

PKG="ru.lct2026.finlit"
ACT=".MainActivity"
RUNS="${1:-10}"

command -v adb >/dev/null || { echo "adb не найден в PATH"; exit 1; }

DEVICES=$(adb devices | awk 'NR>1 && $2=="device" {print $1}' | wc -l | tr -d ' ')
if [ "$DEVICES" -eq 0 ]; then
  echo "🔴 Устройство не подключено. adb devices пуст."
  echo "   Включите «Отладка по USB» и подтвердите отпечаток на телефоне."
  exit 1
fi

echo "УСТРОЙСТВО"
echo "  модель:   $(adb shell getprop ro.product.brand | tr -d '\r') $(adb shell getprop ro.product.model | tr -d '\r')"
echo "  Android:  $(adb shell getprop ro.build.version.release | tr -d '\r') (API $(adb shell getprop ro.build.version.sdk | tr -d '\r'))"
echo "  ABI:      $(adb shell getprop ro.product.cpu.abi | tr -d '\r')"
echo "  память:   $(adb shell cat /proc/meminfo | awk '/MemTotal/ {printf "%.1f ГБ", $2/1024/1024}')"
echo "  батарея:  $(adb shell dumpsys battery | awk '/level/ {print $2"%"}')"
echo
echo "СБОРКА"
flutter --version | head -1
echo

# Системные анимации искажают замер — гасим на время и возвращаем в конце.
restore_animations() {
  adb shell settings put global window_animation_scale 1 || true
  adb shell settings put global transition_animation_scale 1 || true
  adb shell settings put global animator_duration_scale 1 || true
}
trap restore_animations EXIT
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0

echo "ПРОГОНЫ (первый — прогревочный, в статистику не идёт)"
TIMES=()
for i in $(seq 0 "$RUNS"); do
  # -S = force-stop перед запуском, то есть именно холодный старт.
  OUT=$(adb shell am start -S -W -n "$PKG/$ACT" \
        -c android.intent.category.LAUNCHER \
        -a android.intent.action.MAIN 2>/dev/null)
  T=$(echo "$OUT" | awk -F': ' '/TotalTime/ {print $2}' | tr -d '\r')
  if [ -z "$T" ]; then echo "  прогон $i: не удалось прочитать TotalTime"; continue; fi
  if [ "$i" -eq 0 ]; then
    echo "  прогрев: ${T} мс (отброшен)"
  else
    echo "  прогон $i: ${T} мс"
    TIMES+=("$T")
  fi
  sleep 1
done

printf '%s\n' "${TIMES[@]}" | sort -n | awk '
  { a[NR]=$1; s+=$1 }
  END {
    n=NR
    med = (n%2) ? a[(n+1)/2] : (a[n/2]+a[n/2+1])/2
    printf "\nИТОГ по %d прогонам\n", n
    printf "  min     %d мс\n", a[1]
    printf "  медиана %d мс   ← это число идёт в документацию\n", med
    printf "  среднее %.0f мс\n", s/n
    printf "  max     %d мс\n", a[n]
    printf "\n  порог ТЗ §3.4: 5000 мс. %s\n", (med <= 2000 ? "🟢 с запасом" : (med <= 5000 ? "🟡 проходит, но близко" : "🔴 НЕ ПРОХОДИТ"))
  }'

echo
echo "ВТОРАЯ, НЕЗАВИСИМАЯ МЕТРИКА — Displayed из logcat"
echo "  (документированная Google метрика TTID; TotalTime описан только примером вывода)"
adb logcat -d | grep "Displayed $PKG" | tail -3 || echo "  записей нет — очистите logcat и повторите"
