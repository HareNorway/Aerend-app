#!/bin/zsh
# burst.sh <name> <count> <interval-s>: screenshots name_01.png … at the interval.
D=${0:a:h}; N=$1; C=$2; I=$3
for k in $(seq -f "%02g" 1 $C); do
  xcrun simctl io 7EEDD394-5A25-4F02-AF55-4183737EAB3E screenshot "$D/${N}_$k.png" > /dev/null 2>&1
  sleep $I
done
