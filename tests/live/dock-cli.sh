#!/bin/bash
set -eu
cd "$HOME"
case "$*" in
  'omarchy.dock refresh') [[ $WELCOME_CASE != offline && $(<enabled) == true ]] ;;
  'plugin list --json')
    if [[ $WELCOME_CASE == external ]]; then echo off > visibility; fi
    printf '[{"id":"omarchy.dock","enabled":%s}]\n' "$(<enabled)" ;;
  'dock visibility') echo "$(<visibility)" ;;
  'dock background') echo "$(<background)" ;;
  'dock pinned') echo Fixture ;;
  *)
    echo "$*" >> actions
    case "$*" in
      'dock visibility off')
        if [[ $WELCOME_CASE == cli && ! -f failed ]]; then : > failed; exit 1; fi
        echo off > visibility ;;
      'dock visibility always') echo always > visibility ;;
      'dock background none') echo none > background ;;
      'dock background glassy') echo glassy > background ;;
      'plugin disable omarchy.dock') echo false > enabled ;;
      'plugin enable omarchy.dock') echo true > enabled ;;
      *) exit 1 ;;
    esac
    ;;
esac
