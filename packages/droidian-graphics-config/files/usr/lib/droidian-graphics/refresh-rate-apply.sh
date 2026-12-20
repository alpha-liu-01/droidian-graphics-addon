#!/bin/sh
# Put the panel in the saved refresh rate before phoc starts
# (droidian-graphics-addon; from spacewar-droidian).
#
# Qualcomm's composer starts in its config #0, and phoc reads the refresh
# period once, when it starts, and paces its frames by it; a later switch
# leaves phoc pacing at the old rate. droidian-graphics-refresh-rate.service
# runs this after the composer service and before phosh, at every boot and
# every restart of the session (the composer restarts with it). With no saved
# choice, the panel's highest rate. Without Qualcomm's display config
# interface, nothing.
H=/usr/lib/droidian-graphics/display-mode.py
F=/var/lib/droidian-graphics/refresh-rate
list=""
i=0
while [ $i -lt 20 ]; do
    list=$("$H" list 2>/dev/null) && [ -n "$list" ] && break
    i=$((i + 1)); sleep 0.5
done
if [ -z "$list" ]; then
    echo "refresh-rate: no display config interface; nothing to do"
    exit 0
fi
rates=$(echo "$list" | sed -n 's/^[ *]*#[0-9]* *\([0-9.]*\) Hz.*/\1/p' | awk '{printf "%d\n", $1 + 0.5}' | sort -nu)
hz=$(echo "$rates" | tail -n 1)
if [ -r "$F" ]; then
    v=$(tr -dc 0-9 < "$F")
    echo "$rates" | grep -qx "$v" && hz=$v
fi
if "$H" set "$hz" >/dev/null 2>&1; then
    echo "refresh-rate: $("$H" get) (offered: $(echo $rates))"
else
    echo "refresh-rate: could not set $hz Hz"
fi
exit 0
