#!/usr/bin/env bash
if [[ -z "${DISPLAY:-}" && "$(tty 2>/dev/null || true)" == "/dev/tty1" ]]; then
  exec startx
fi
