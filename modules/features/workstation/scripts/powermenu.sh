#!/usr/bin/env bash

lock=" Lock"
display_off="󰍹 Turn off displays"
sleep=" Sleep"
logout="󰍃 Logout"
restart=" Restart"
windows=" Reboot to Windows"
shutdown="⏻ Shutdown"
cancel="󰕌 Cancel"

options="$lock\n$display_off\n$sleep\n$logout\n$restart\n$windows\n$shutdown\n$cancel"

confirm() {
	confirmation="$(echo -e "Yes\nNo" | fuzzel --dmenu --prompt "Are you sure? ")"

	if [[ "$confirmation" != "Yes" ]]; then
		exit 0
	fi
}

answer="$(echo -e "$options" | fuzzel --dmenu --prompt "Action: ")"

case $answer in
"$lock")
	playerctl pause
	noctalia msg session lock
	;;
"$display_off")
	confirm
	sleep 1 && umbriel msg dpms-off
	;;
"$sleep")
	confirm
	noctalia msg session lock-and-suspend
	;;
"$logout")
	confirm
	umbriel msg session-quit
	;;
"$restart")
	confirm
	systemctl reboot
	;;
"$windows")
	confirm
	systemctl reboot --boot-loader-entry=auto-windows
	;;
"$shutdown")
	confirm
	systemctl poweroff
	;;
"$cancel")
	exit 0
	;;
esac
