#!/bin/sh

# Grab the current primary selection (highlighted text)
# Use 'wl-paste' without '-p' if you prefer the actual clipboard (Ctrl+C)
WORD=$(wl-paste -p)

# Exit if nothing is selected to avoid empty API calls
if [[ -z "$WORD" ]]; then
    notify-send -a "Dictionary" "Error" "Clipboard Empty.\nPlease select some text first."
    exit 1
fi

# Fetch the definition from the Free Dictionary API
# We use -s to keep curl quiet
RESPONSE=$(curl -s "https://api.dictionaryapi.dev/api/v2/entries/en/${WORD}")

# Extract the first definition found in the JSON response
DEFINITION=$(echo "$RESPONSE" | jq -r '.[0].meanings[0].definitions[0].definition')

# Notify the user with the result
if [[ "$DEFINITION" == "" ]]; then
    notify-send -a "Dictionary" "$WORD" "No definition found."
else
    notify-send -a "Dictionary" "$WORD" "$DEFINITION"
fi
