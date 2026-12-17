#!/bin/sh
# render every crew body variant (about 1–2 minutes each)
B="${BLENDER:-$HOME/Tools/blender-5.3.1-windows-x64/blender.exe}"   # set BLENDER to your own blender.exe
for v in human_f human_m human_x krellid sylvari vaurak aethel oort pyre; do
  "$B" -b --factory-startup --python "$(dirname "$0")/build_race_sprites.py" -- E:/Games/Starward/assets/crew 96 $v 2>&1 | grep -E "Traceback|Error|DONE" | sed "s/^/$v: /"
  rm -rf "E:/Games/Starward/assets/crew/$v/_tmp"
done
