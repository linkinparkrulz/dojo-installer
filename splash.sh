#! /usr/bin/env bash

if [ -n "${GUARD_SPLASH_INCLUDED:-}" ]; then
  return
fi

GUARD_SPLASH_INCLUDED=1

source "settings.sh"

# Display the splash screen with a torii, the gate used as Dojo's logo
function show_splash() {
  local logo="
                     █▀▀▀▄▄▄▄▄               ▄▄▄▄▄▀▀▀█
                     ▀▄▄▄▄▄▄  ▀▀▀▀▀▀▀▀▀▀▀▀▀▀▀  ▄▄▄▄▄▄▀
                        ▄▄▄▄███████████████████▄▄▄▄
                         █████████████████████████
                            ███     ███     ███
                       █████████████████████████████
                       ▀▀▀▀▀███▀▀▀▀▀▀▀▀▀▀▀▀▀███▀▀▀▀▀
                            ███             ███
                            ███             ███
                            ███             ███
                            ███             ███
                            ███             ███
                            ███             ███
                          ▄▄███▄▄         ▄▄███▄▄
                          █     █         █     █
                          █▄▄▄▄▄█         █▄▄▄▄▄█"

  # Use plain characters if the terminal can't display the blocks
  if [ "$(locale charmap 2>/dev/null)" != "UTF-8" ]; then
    logo=${logo//█/#}
    logo=${logo//▀/\"}
    logo=${logo//▄/_}
  fi

  # This has to fit in a terminal with 24 rows
  whiptail --title "DOJO INSTALLER${DOJO_VERSION:+ v$DOJO_VERSION}" --msgbox "$logo" 23 80
}
