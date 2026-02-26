#!/bin/sh

# This script is the SUDO_ASKPASS variable, meaning that it will be used as a
# password prompt if needed.

bemenu --prompt "$1" --password indicator --no-exec </dev/null
