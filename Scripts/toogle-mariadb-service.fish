#!/usr/bin/fish

set service mariadb.service

if systemctl is-active --quiet $service
    sudo systemctl stop $service
    sudo systemctl disable $service
    notify-send "MariaDB Service" "STOPPED"
else
    sudo systemctl enable $service
    sudo systemctl start $service
    notify-send "MariaDB Service" "STARTED"
end