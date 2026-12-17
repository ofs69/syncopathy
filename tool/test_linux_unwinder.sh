#!/usr/bin/env bash
# Check the actual release link order without starting Flutter or requiring a
# display. The build host's mpv may use Lua even when a user's mpv uses LuaJIT.
set -eu
runner=${1:-build/linux/x64/release/bundle/syncopathy}
needed=$(LC_ALL=C readelf -d "$runner")
awk '
  /\(NEEDED\).*\[libgcc_s\.so\.1\]/ { gcc = NR }
  /\(NEEDED\).*\[libflutter_linux_gtk\.so\]/ { flutter = NR }
  END {
    if (!gcc || !flutter || gcc > flutter) {
      print "Expected libgcc_s.so.1 before libflutter_linux_gtk.so in DT_NEEDED" > "/dev/stderr"
      exit 1
    }
  }
' <<< "$needed"
