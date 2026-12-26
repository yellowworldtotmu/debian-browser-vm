#!/bin/sh
case "$1" in
  is-active) echo active; exit 0 ;;
  is-enabled) echo enabled; exit 0 ;;
  show) echo "MainPID=0"; exit 0 ;;
  *) exit 0 ;;
esac
